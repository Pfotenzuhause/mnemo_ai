import 'dart:async';
import 'dart:ui';

import '../../domain/models/agent_event.dart';
import '../../domain/models/api_key_entry.dart';
import '../../domain/models/chat_message.dart';
import '../../domain/models/flashcard.dart';
import '../../domain/models/panel_id.dart';
import '../../domain/models/study_note.dart';
import '../../domain/models/whiteboard_element.dart';
import '../repositories/api_key_pool_repository.dart';
import 'gemini_client.dart';
import 'response_cache_service.dart';
import 'token_optimizer.dart';

/// Contract implemented by workspace ViewModels so the AI orchestrator executes
/// real application mutations without coupling to UI widgets.
abstract class WorkspaceToolTarget {
  List<WhiteboardElement> get currentWhiteboardElements;
  List<StudyNote> get currentNotes;
  List<Flashcard> get currentFlashcards;

  String addAiShape({
    required String shape,
    required double x,
    required double y,
    required double width,
    required double height,
    required String label,
    String? color,
  });

  String addAiArrow({
    required double fromX,
    required double fromY,
    required double toX,
    required double toY,
    String? label,
    String? color,
    bool lineOnly = false,
  });

  String addAiText({
    required double x,
    required double y,
    required String text,
    String? color,
  });

  String upsertAiNote({
    required String title,
    required String summary,
    required List<String> bulletPoints,
    required List<String> keyTerms,
  });

  String addAiFlashcard({
    required String front,
    required String back,
    required String topic,
  });
}

/// Callback hooks for streaming chat text back to the ChatViewModel.
class OrchestratorCallbacks {
  const OrchestratorCallbacks({
    required this.onTextDelta,
    required this.onToolActionLabel,
    required this.onActivityUpdate,
  });

  final void Function(String delta) onTextDelta;
  final void Function(String actionLabel) onToolActionLabel;
  final void Function(AgentActivityState activity) onActivityUpdate;
}

class LessonRunResult {
  const LessonRunResult({
    required this.fullText,
    required this.toolActions,
    required this.tokensUsed,
    required this.fromCache,
  });

  final String fullText;
  final List<String> toolActions;
  final int tokensUsed;
  final bool fromCache;
}

/// Orchestrates Gemini streaming, multi-turn tool calling, 10-key rotation,
/// token budgeting, and real-time pointer/event synchronization.
class AgentOrchestrator {
  AgentOrchestrator({
    required ApiKeyPoolRepository keyPool,
    required GeminiClient geminiClient,
    required AgentEventBus eventBus,
    ResponseCacheService? cacheService,
    TokenOptimizer? tokenOptimizer,
  })  : _keyPool = keyPool,
        _gemini = geminiClient,
        _eventBus = eventBus,
        _cache = cacheService ?? ResponseCacheService(),
        _optimizer = tokenOptimizer ?? const TokenOptimizer();

  static const int _maxToolRounds = 6;

  final ApiKeyPoolRepository _keyPool;
  final GeminiClient _gemini;
  final AgentEventBus _eventBus;
  final ResponseCacheService _cache;
  final TokenOptimizer _optimizer;

  bool _cancelled = false;

  void cancelActiveRun() {
    _cancelled = true;
  }

  Future<LessonRunResult> runLesson({
    required String userPrompt,
    required List<ChatMessage> history,
    required WorkspaceToolTarget target,
    required OrchestratorCallbacks callbacks,
  }) async {
    _cancelled = false;

    if (_keyPool.keys.isEmpty) {
      throw const GeminiApiException(
        kind: GeminiErrorKind.invalidKey,
        message:
            'No Gemini API key configured. Open Settings to add 1 to 10 Gemini keys.',
      );
    }

    final tier = _keyPool.modelTier;
    final tokenSaver = _keyPool.tokenSaverEnabled;

    // 1. Check response cache first (0 tokens on exact repeated definition).
    final cacheKey = _cache.buildKey(
      prompt: userPrompt,
      tier: tier,
      tokenSaver: tokenSaver,
    );
    final cached = _cache.get(cacheKey);
    if (cached != null) {
      _emitActivity(
        callbacks: callbacks,
        stage: AgentStage.analyzing,
        title: 'Recalling Cached Lesson',
        description: 'Serving instant zero-token response from local memory.',
        panel: PanelId.chat,
        progress: 0.45,
        showPointer: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      callbacks.onTextDelta(cached.text);
      for (final action in cached.toolActions) {
        callbacks.onToolActionLabel(action);
      }
      await _keyPool.recordCacheHit(estimatedSaved: cached.savedTokensEstimate);
      _emitActivity(
        callbacks: callbacks,
        stage: AgentStage.completed,
        title: 'Lesson Ready (0 Tokens)',
        description: 'Retrieved from local cache to save API quota.',
        panel: PanelId.chat,
        progress: 1.0,
        showPointer: false,
      );
      return LessonRunResult(
        fullText: cached.text,
        toolActions: cached.toolActions,
        tokensUsed: 0,
        fromCache: true,
      );
    }

    // 2. Build compact prompt context.
    _emitActivity(
      callbacks: callbacks,
      stage: AgentStage.analyzing,
      title: 'Analyzing Request',
      description: 'Preparing compact context and selecting healthy API key...',
      panel: PanelId.chat,
      progress: 0.14,
      showPointer: true,
    );

    final digest = _optimizer.buildWorkspaceDigest(
      elements: target.currentWhiteboardElements,
      notes: target.currentNotes,
      flashcards: target.currentFlashcards,
    );
    final systemInstruction = _optimizer.buildSystemInstruction(
      tokenSaver: tokenSaver,
      workspaceDigest: digest,
    );
    final contents = _optimizer.buildCompactContents(
      history: history,
      currentUserPrompt: userPrompt,
      tokenSaver: tokenSaver,
    );
    final tools = _optimizer.buildToolDeclarations();

    final textBuffer = StringBuffer();
    final toolActions = <String>[];
    var totalPromptTokens = 0;
    var totalOutputTokens = 0;
    var hasDrawn = false;

    for (var round = 0; round < _maxToolRounds; round++) {
      if (_cancelled) break;

      final roundResult = await _executeStreamWithKeyRotation(
        tier: tier,
        systemInstruction: systemInstruction,
        contents: contents,
        tools: tools,
        onTextDelta: (delta) {
          if (textBuffer.isEmpty && !hasDrawn) {
            _emitActivity(
              callbacks: callbacks,
              stage: AgentStage.explaining,
              title: 'Explaining Concept',
              description: 'Streaming explanation into Mnemo Chat...',
              panel: PanelId.chat,
              progress: 0.35,
              showPointer: true,
            );
          }
          textBuffer.write(delta);
          callbacks.onTextDelta(delta);
        },
      );

      totalPromptTokens += roundResult.promptTokens;
      totalOutputTokens += roundResult.outputTokens;

      if (_cancelled || roundResult.functionCalls.isEmpty) {
        break;
      }

      // Preserve the model's full functionCall part (including thoughtSignature).
      contents.add({
        'role': 'model',
        'parts': roundResult.functionCalls
            .map((fc) =>
                fc.rawPart ??
                {
                  'functionCall': {
                    'name': fc.name,
                    'args': fc.args,
                  }
                })
            .toList(),
      });

      final responseParts = <Map<String, dynamic>>[];

      for (final call in roundResult.functionCalls) {
        if (_cancelled) break;
        final result = await _dispatchToolCall(
          call: call,
          target: target,
          callbacks: callbacks,
        );
        if (call.name.startsWith('draw_') || call.name == 'add_text') {
          hasDrawn = true;
        }
        if (result.actionSummary != null) {
          toolActions.add(result.actionSummary!);
          callbacks.onToolActionLabel(result.actionSummary!);
        }
        responseParts.add({
          'functionResponse': {
            'name': call.name,
            'response': {'result': result.payload},
          },
        });
      }

      contents.add({
        'role': 'user',
        'parts': responseParts,
      });
    }

    final totalTokens = totalPromptTokens + totalOutputTokens;
    final savedEstimate = _optimizer.estimateSavedTokens(
      totalMessages: history.length,
      elementsCount: target.currentWhiteboardElements.length,
      notesCount: target.currentNotes.length,
    );

    if (!_cancelled) {
      if (savedEstimate > 0) {
        await _keyPool.recordTokenSavings(savedEstimate);
      }
      final finalText = textBuffer.toString().trim();
      if (finalText.isNotEmpty) {
        _cache.put(
          cacheKey,
          CachedLessonReply(
            text: finalText,
            toolActions: List.unmodifiable(toolActions),
            savedTokensEstimate: totalTokens > 0 ? totalTokens : 450,
            createdAt: DateTime.now(),
          ),
        );
      }

      _emitActivity(
        callbacks: callbacks,
        stage: AgentStage.completed,
        title: 'Lesson Complete',
        description:
            'Finished explanation${toolActions.isNotEmpty ? " & ${toolActions.length} workspace updates" : ""}.',
        panel: PanelId.chat,
        progress: 1.0,
        showPointer: false,
      );
    } else {
      _emitActivity(
        callbacks: callbacks,
        stage: AgentStage.idle,
        title: 'Stopped',
        description: 'Generation paused by user.',
        panel: PanelId.chat,
        progress: 0.0,
        showPointer: false,
      );
    }

    return LessonRunResult(
      fullText: textBuffer.toString(),
      toolActions: toolActions,
      tokensUsed: totalTokens,
      fromCache: false,
    );
  }

  /// Attempts the streaming call, automatically rotating across up to 10 keys
  /// whenever a key hits rate limits (429), daily quota, or invalid auth.
  Future<_StreamRoundResult> _executeStreamWithKeyRotation({
    required GeminiModelTier tier,
    required String systemInstruction,
    required List<Map<String, dynamic>> contents,
    required List<Map<String, dynamic>> tools,
    required void Function(String delta) onTextDelta,
  }) async {
    final triedKeyIds = <String>{};
    GeminiApiException? lastError;

    while (!_cancelled) {
      final entry = _keyPool.acquireNextKey(excludeIds: triedKeyIds);
      if (entry == null) {
        throw lastError ??
            const GeminiApiException(
              kind: GeminiErrorKind.quotaExhausted,
              message:
                  'All configured Gemini API keys are currently rate-limited or exhausted. Add another key or wait for cooldown.',
            );
      }
      triedKeyIds.add(entry.id);

      var roundPromptTokens = 0;
      var roundOutputTokens = 0;
      final calls = <GeminiFunctionCall>[];
      var emittedTextThisAttempt = false;

      try {
        final stream = _gemini.streamGenerateContent(
          apiKey: entry.apiKey,
          modelId: tier.id,
          systemInstruction: systemInstruction,
          contents: contents,
          tools: tools,
          maxOutputTokens: tier.maxOutputTokens,
          thinkingBudget: tier.thinkingBudget,
        );

        await for (final delta in stream) {
          if (_cancelled) break;
          if (delta.textDelta.isNotEmpty) {
            emittedTextThisAttempt = true;
            onTextDelta(delta.textDelta);
          }
          if (delta.functionCalls.isNotEmpty) {
            calls.addAll(delta.functionCalls);
          }
          if (delta.promptTokens > 0) {
            roundPromptTokens = delta.promptTokens;
          }
          if (delta.outputTokens > 0) {
            roundOutputTokens = delta.outputTokens;
          }
        }

        await _keyPool.recordSuccess(
          keyId: entry.id,
          promptTokens: roundPromptTokens,
          outputTokens: roundOutputTokens,
        );

        return _StreamRoundResult(
          functionCalls: calls,
          promptTokens: roundPromptTokens,
          outputTokens: roundOutputTokens,
        );
      } on GeminiApiException catch (e) {
        lastError = e;
        if (e.kind == GeminiErrorKind.rateLimited ||
            e.kind == GeminiErrorKind.quotaExhausted ||
            e.kind == GeminiErrorKind.invalidKey) {
          await _keyPool.recordFailure(
            keyId: entry.id,
            status: e.toKeyStatus(),
            errorMessage: e.message,
            cooldown: e.kind == GeminiErrorKind.quotaExhausted
                ? const Duration(minutes: 30)
                : const Duration(seconds: 65),
          );
          // Retry on next healthy key in the pool if nothing was streamed yet.
          if (!emittedTextThisAttempt) {
            continue;
          }
        }
        rethrow;
      }
    }

    return const _StreamRoundResult(
      functionCalls: [],
      promptTokens: 0,
      outputTokens: 0,
    );
  }

  Future<_ToolExecutionResult> _dispatchToolCall({
    required GeminiFunctionCall call,
    required WorkspaceToolTarget target,
    required OrchestratorCallbacks callbacks,
  }) async {
    final args = call.args;

    switch (call.name) {
      case 'update_activity':
        final stage = AgentStage.fromWire(args['stage']?.toString());
        final message = args['message']?.toString() ?? stage.defaultTitle;
        final panel = args['target_panel'] != null
            ? PanelId.fromWireName(args['target_panel'].toString())
            : PanelId.chat;
        _emitActivity(
          callbacks: callbacks,
          stage: stage,
          title: stage.defaultTitle,
          description: message,
          panel: panel,
          progress: stage.defaultProgress,
          showPointer: stage != AgentStage.completed,
        );
        return const _ToolExecutionResult(payload: {'ok': true});

      case 'draw_shape':
        final shape = args['shape']?.toString() ?? 'rounded_rect';
        final x = (args['x'] as num?)?.toDouble() ?? 120;
        final y = (args['y'] as num?)?.toDouble() ?? 120;
        final width = (args['width'] as num?)?.toDouble() ?? 170;
        final height = (args['height'] as num?)?.toDouble() ?? 78;
        final label = args['label']?.toString() ?? 'Concept';
        final color = args['color']?.toString();

        final center = Offset(x + width / 2, y + height / 2);
        final elementId = target.addAiShape(
          shape: shape,
          x: x,
          y: y,
          width: width,
          height: height,
          label: label,
          color: color,
        );

        _emitActivity(
          callbacks: callbacks,
          stage: AgentStage.drawing,
          title: 'Drawing Diagram',
          description: 'Drawing "$label" on Live Whiteboard',
          panel: PanelId.whiteboard,
          elementId: elementId,
          canvasTarget: center,
          pointerLabel: 'Drawing: $label',
          progress: 0.58,
          showPointer: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 260));
        return _ToolExecutionResult(
          payload: {'ok': true, 'element_id': elementId},
          actionSummary: 'Drew "$label"',
        );

      case 'draw_arrow':
        final fromX = (args['from_x'] as num?)?.toDouble() ?? 180;
        final fromY = (args['from_y'] as num?)?.toDouble() ?? 160;
        final toX = (args['to_x'] as num?)?.toDouble() ?? 340;
        final toY = (args['to_y'] as num?)?.toDouble() ?? 160;
        final label = args['label']?.toString();
        final color = args['color']?.toString();
        final lineOnly = args['line_only'] as bool? ?? false;

        final mid = Offset((fromX + toX) / 2, (fromY + toY) / 2);
        final elementId = target.addAiArrow(
          fromX: fromX,
          fromY: fromY,
          toX: toX,
          toY: toY,
          label: label,
          color: color,
          lineOnly: lineOnly,
        );

        _emitActivity(
          callbacks: callbacks,
          stage: AgentStage.drawing,
          title: 'Connecting Nodes',
          description: label != null && label.isNotEmpty
              ? 'Connecting arrow "$label"'
              : 'Connecting diagram relationship',
          panel: PanelId.whiteboard,
          elementId: elementId,
          canvasTarget: mid,
          pointerLabel: 'Connecting flow',
          progress: 0.64,
          showPointer: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 220));
        return _ToolExecutionResult(
          payload: {'ok': true, 'element_id': elementId},
          actionSummary:
              label != null && label.isNotEmpty ? 'Linked "$label"' : 'Added arrow',
        );

      case 'add_text':
        final x = (args['x'] as num?)?.toDouble() ?? 100;
        final y = (args['y'] as num?)?.toDouble() ?? 60;
        final text = args['text']?.toString() ?? '';
        final color = args['color']?.toString();

        final elementId = target.addAiText(
          x: x,
          y: y,
          text: text,
          color: color,
        );

        _emitActivity(
          callbacks: callbacks,
          stage: AgentStage.drawing,
          title: 'Annotating Canvas',
          description: 'Adding label "$text"',
          panel: PanelId.whiteboard,
          elementId: elementId,
          canvasTarget: Offset(x + 40, y + 12),
          pointerLabel: 'Writing label',
          progress: 0.68,
          showPointer: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 180));
        return _ToolExecutionResult(
          payload: {'ok': true, 'element_id': elementId},
          actionSummary: 'Labeled "$text"',
        );

      case 'create_note':
        final title = args['title']?.toString() ?? 'Lesson Summary';
        final summary = args['summary']?.toString() ?? '';
        final bullets = (args['bullet_points'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const <String>[];
        final terms = (args['key_terms'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const <String>[];

        final noteId = target.upsertAiNote(
          title: title,
          summary: summary,
          bulletPoints: bullets,
          keyTerms: terms,
        );

        _emitActivity(
          callbacks: callbacks,
          stage: AgentStage.takingNotes,
          title: 'Structuring Notes',
          description: 'Updating Automatic Notes: "$title"',
          panel: PanelId.notes,
          elementId: noteId,
          pointerLabel: 'Writing note: $title',
          progress: 0.80,
          showPointer: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 280));
        return _ToolExecutionResult(
          payload: {'ok': true, 'note_id': noteId},
          actionSummary: 'Note "$title"',
        );

      case 'create_flashcard':
        final front = args['front']?.toString() ?? 'Question';
        final back = args['back']?.toString() ?? 'Answer';
        final topic = args['topic']?.toString() ?? 'Lesson';

        final cardId = target.addAiFlashcard(
          front: front,
          back: back,
          topic: topic,
        );

        _emitActivity(
          callbacks: callbacks,
          stage: AgentStage.creatingFlashcards,
          title: 'Generating Flashcard',
          description: 'Creating recall card for "$topic"',
          panel: PanelId.flashcards,
          elementId: cardId,
          pointerLabel: 'New flashcard',
          progress: 0.92,
          showPointer: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 240));
        return _ToolExecutionResult(
          payload: {'ok': true, 'flashcard_id': cardId},
          actionSummary: 'Flashcard ($topic)',
        );

      default:
        return _ToolExecutionResult(
          payload: {'ok': false, 'error': 'Unknown tool ${call.name}'},
        );
    }
  }

  void _emitActivity({
    required OrchestratorCallbacks callbacks,
    required AgentStage stage,
    required String title,
    required String description,
    required PanelId panel,
    required double progress,
    required bool showPointer,
    String? elementId,
    Offset? canvasTarget,
    String? pointerLabel,
  }) {
    final activity = AgentActivityState(
      stage: stage,
      actionTitle: title,
      description: description,
      progress: progress,
      activePanel: panel,
      highlightedElementId: elementId,
      canvasTarget: canvasTarget,
      pointerLabel: pointerLabel ?? title,
      isPointerVisible: showPointer,
    );
    callbacks.onActivityUpdate(activity);

    final now = DateTime.now();
    _eventBus.emit(
      AgentActivityChangedEvent(
        timestamp: now,
        stage: stage,
        description: description,
        panel: panel,
        progress: progress,
      ),
    );
    if (showPointer) {
      _eventBus.emit(
        AgentPointerMovedEvent(
          timestamp: now,
          panel: panel,
          label: pointerLabel ?? title,
          canvasPoint: canvasTarget,
          elementId: elementId,
        ),
      );
    }
    if (elementId != null) {
      _eventBus.emit(
        AgentElementHighlightedEvent(
          timestamp: now,
          panel: panel,
          elementId: elementId,
        ),
      );
    }
  }
}

class _StreamRoundResult {
  const _StreamRoundResult({
    required this.functionCalls,
    required this.promptTokens,
    required this.outputTokens,
  });

  final List<GeminiFunctionCall> functionCalls;
  final int promptTokens;
  final int outputTokens;
}

class _ToolExecutionResult {
  const _ToolExecutionResult({
    required this.payload,
    this.actionSummary,
  });

  final Map<String, dynamic> payload;
  final String? actionSummary;
}
