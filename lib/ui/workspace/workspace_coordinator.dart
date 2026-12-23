import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../data/repositories/api_key_pool_repository.dart';
import '../../../data/repositories/lesson_persistence_repository.dart';
import '../../../data/services/agent_orchestrator.dart';
import '../../../data/services/gemini_client.dart';
import '../../../data/services/voice_input_service.dart';
import '../../../data/services/voice_output_service.dart';
import '../../../domain/models/agent_event.dart';
import '../../../domain/models/chat_message.dart';
import '../../../domain/models/flashcard.dart';
import '../../../domain/models/floating_window_state.dart';
import '../../../domain/models/panel_id.dart';
import '../../../domain/models/study_note.dart';
import '../../../domain/models/whiteboard_element.dart';
import '../core/theme/mnemo_theme.dart';
import '../features/chat/view_models/chat_view_model.dart';
import '../features/flashcards/view_models/flashcards_view_model.dart';
import '../features/notes/view_models/notes_view_model.dart';
import '../features/whiteboard/view_models/whiteboard_view_model.dart';

/// Top-level coordinator binding all panels, AI tool execution, floating windows,
/// voice input/output, study streak, and real-time pointer tracking.
class WorkspaceCoordinator extends ChangeNotifier
    implements WorkspaceToolTarget {
  WorkspaceCoordinator({
    required this.keyPool,
    required this.persistence,
    required this.eventBus,
    required this.orchestrator,
    required this.voiceInput,
    required this.voiceOutput,
    required this.chatVm,
    required this.whiteboardVm,
    required this.notesVm,
    required this.flashcardsVm,
  }) {
    _eventSub = eventBus.stream.listen(_handleAgentEvent);
  }

  final ApiKeyPoolRepository keyPool;
  final LessonPersistenceRepository persistence;
  final AgentEventBus eventBus;
  final AgentOrchestrator orchestrator;
  final VoiceInputService voiceInput;
  final VoiceOutputService voiceOutput;

  final ChatViewModel chatVm;
  final WhiteboardViewModel whiteboardVm;
  final NotesViewModel notesVm;
  final FlashcardsViewModel flashcardsVm;

  final Uuid _uuid = const Uuid();
  late final StreamSubscription<AgentEvent> _eventSub;

  final GlobalKey workspaceStackKey = GlobalKey();
  final GlobalKey whiteboardCanvasKey = GlobalKey();
  final Map<PanelId, GlobalKey> panelKeys = {
    for (final id in PanelId.values) id: GlobalKey(),
  };

  final Map<PanelId, FloatingWindowState> _windows = {};
  final Set<PanelId> _mobileUnreadBadges = {};
  PanelId _mobileTab = PanelId.chat;
  int _topZIndex = 10;
  int _studyStreak = 1;

  AgentActivityState _activity = const AgentActivityState();
  Offset _pointerScreenOffset = const Offset(220, 180);
  bool _initialized = false;

  bool get initialized => _initialized;
  AgentActivityState get activity => _activity;
  Offset get pointerScreenOffset => _pointerScreenOffset;
  PanelId get mobileTab => _mobileTab;
  Set<PanelId> get mobileUnreadBadges => Set.unmodifiable(_mobileUnreadBadges);
  int get studyStreak => _studyStreak;

  /// Dynamic exam readiness percentage computed from flashcard mastery & lessons.
  int get examReadinessPercent {
    final cards = flashcardsVm.allCards;
    if (cards.isEmpty) {
      return chatVm.messages.isEmpty ? 15 : 42;
    }
    final masteryRatio = flashcardsVm.masteryProgress;
    return (35 + (masteryRatio * 65)).round().clamp(15, 100);
  }

  Map<PanelId, FloatingWindowState> get windows => Map.unmodifiable(_windows);

  List<FloatingWindowState> get sortedVisibleWindows {
    final list = _windows.values.where((w) => !w.isMinimized).toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    return list;
  }

  List<FloatingWindowState> get minimizedWindows =>
      _windows.values.where((w) => w.isMinimized).toList();

  PanelId? get topVisiblePanelId {
    final visible = sortedVisibleWindows;
    return visible.isEmpty ? null : visible.last.panelId;
  }

  Color get pointerAccentColor {
    return switch (_activity.stage) {
      AgentStage.drawing => MnemoColors.amber,
      AgentStage.takingNotes => MnemoColors.purple,
      AgentStage.creatingFlashcards => MnemoColors.turquoise,
      AgentStage.completed => MnemoColors.emerald,
      AgentStage.error => MnemoColors.rose,
      _ => MnemoColors.turquoise,
    };
  }

  Future<void> initialize() async {
    await Future.wait([
      keyPool.load(),
      voiceOutput.initialize(),
      chatVm.load(),
      whiteboardVm.load(),
      notesVm.load(),
      flashcardsVm.load(),
    ]);
    _studyStreak = await persistence.loadStudyStreak();

    final savedWindows = await persistence.loadWindowStates();
    if (savedWindows.length == PanelId.values.length) {
      _windows.addAll(savedWindows);
      _topZIndex = savedWindows.values
              .map((w) => w.zIndex)
              .fold<int>(10, (a, b) => a > b ? a : b) +
          1;
    } else {
      resetDefaultLayout(const Size(1360, 820), save: false);
    }

    _initialized = true;
    notifyListeners();
  }

  void setMobileTab(PanelId tab) {
    _mobileTab = tab;
    _mobileUnreadBadges.remove(tab);
    notifyListeners();
  }

  void bringToFront(PanelId id) {
    final current = _windows[id];
    if (current == null) return;
    if (!current.isMinimized && topVisiblePanelId == id) {
      return;
    }
    _topZIndex++;
    _windows[id] = current.copyWith(zIndex: _topZIndex, isMinimized: false);
    notifyListeners();
  }

  void moveWindow(PanelId id, Offset delta, Size bounds) {
    final current = _windows[id];
    if (current == null || current.isMaximized) return;
    final nextX = (current.x + delta.dx)
        .clamp(8.0, (bounds.width - 140).clamp(8.0, 4000.0));
    final nextY = (current.y + delta.dy)
        .clamp(8.0, (bounds.height - 90).clamp(8.0, 4000.0));
    _windows[id] = current.copyWith(x: nextX, y: nextY);
    notifyListeners();
  }

  void resizeWindow(PanelId id, Offset delta, Size bounds) {
    final current = _windows[id];
    if (current == null || current.isMaximized) return;
    final nextW = (current.width + delta.dx)
        .clamp(280.0, (bounds.width - current.x - 12).clamp(300.0, 4000.0));
    final nextH = (current.height + delta.dy)
        .clamp(220.0, (bounds.height - current.y - 12).clamp(240.0, 4000.0));
    _windows[id] = current.copyWith(width: nextW, height: nextH);
    notifyListeners();
  }

  void commitWindowLayout() {
    persistence.saveWindowStates(_windows);
  }

  void toggleMinimize(PanelId id) {
    final current = _windows[id];
    if (current == null) return;
    _topZIndex++;
    _windows[id] = current.copyWith(
      isMinimized: !current.isMinimized,
      isMaximized: false,
      zIndex: _topZIndex,
    );
    notifyListeners();
    persistence.saveWindowStates(_windows);
  }

  void toggleMaximize(PanelId id) {
    final current = _windows[id];
    if (current == null) return;
    _topZIndex++;
    _windows[id] = current.copyWith(
      isMaximized: !current.isMaximized,
      isMinimized: false,
      zIndex: _topZIndex,
    );
    notifyListeners();
    persistence.saveWindowStates(_windows);
  }

  void resetDefaultLayout(Size area, {bool save = true}) {
    final w = area.width < 900 ? 1280.0 : area.width;
    final h = area.height < 540 ? 760.0 : area.height;
    const gap = 14.0;

    final leftW = (w * 0.30).clamp(310.0, 440.0);
    final centerW = (w * 0.42).clamp(400.0, 740.0);
    final rightW = (w - leftW - centerW - gap * 4).clamp(280.0, 440.0);
    final fullH = (h - gap * 2).clamp(360.0, 1200.0);
    final chatH = (fullH * 0.56).clamp(240.0, 560.0);
    final cardsH = (fullH - chatH - gap).clamp(200.0, 420.0);
    final notesH = (fullH * 0.72).clamp(280.0, 700.0);

    _windows[PanelId.chat] = FloatingWindowState(
      panelId: PanelId.chat,
      x: gap,
      y: gap,
      width: leftW,
      height: chatH,
      zIndex: 1,
    );
    _windows[PanelId.flashcards] = FloatingWindowState(
      panelId: PanelId.flashcards,
      x: gap,
      y: gap * 2 + chatH,
      width: leftW,
      height: cardsH,
      zIndex: 2,
    );
    _windows[PanelId.whiteboard] = FloatingWindowState(
      panelId: PanelId.whiteboard,
      x: gap * 2 + leftW,
      y: gap,
      width: centerW,
      height: fullH,
      zIndex: 3,
    );
    _windows[PanelId.notes] = FloatingWindowState(
      panelId: PanelId.notes,
      x: gap * 3 + leftW + centerW,
      y: gap,
      width: rightW,
      height: notesH,
      zIndex: 4,
    );
    _topZIndex = 10;
    notifyListeners();
    if (save) {
      persistence.saveWindowStates(_windows);
    }
  }

  void focusWhiteboardLayout(Size area) {
    final w = area.width < 900 ? 1280.0 : area.width;
    final h = area.height < 540 ? 760.0 : area.height;
    const gap = 14.0;
    final chatW = (w * 0.27).clamp(300.0, 390.0);
    final boardW = (w - chatW - gap * 3).clamp(420.0, 1400.0);
    final fullH = h - gap * 2;

    _windows[PanelId.chat] = FloatingWindowState(
      panelId: PanelId.chat,
      x: gap,
      y: gap,
      width: chatW,
      height: fullH,
      zIndex: 2,
    );
    _windows[PanelId.whiteboard] = FloatingWindowState(
      panelId: PanelId.whiteboard,
      x: gap * 2 + chatW,
      y: gap,
      width: boardW,
      height: fullH,
      zIndex: 3,
    );
    _windows[PanelId.notes] = (_windows[PanelId.notes] ??
            const FloatingWindowState(
              panelId: PanelId.notes,
              x: gap,
              y: gap,
              width: 340,
              height: 320,
              zIndex: 1,
            ))
        .copyWith(isMinimized: true, isMaximized: false);
    _windows[PanelId.flashcards] = (_windows[PanelId.flashcards] ??
            const FloatingWindowState(
              panelId: PanelId.flashcards,
              x: gap,
              y: gap,
              width: 340,
              height: 320,
              zIndex: 1,
            ))
        .copyWith(isMinimized: true, isMaximized: false);

    notifyListeners();
    persistence.saveWindowStates(_windows);
  }

  Future<void> askMnemo(String prompt) async {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty || chatVm.isGenerating) return;

    await voiceOutput.stop();
    final historySnapshot = List<ChatMessage>.from(chatVm.messages);
    chatVm.appendUserMessage(trimmed);
    chatVm.setGenerating(true);
    final assistantMsgId = chatVm.startAssistantStreamingMessage();

    try {
      final result = await orchestrator.runLesson(
        userPrompt: trimmed,
        history: historySnapshot,
        target: this,
        callbacks: OrchestratorCallbacks(
          onTextDelta: (delta) =>
              chatVm.appendStreamDelta(assistantMsgId, delta),
          onToolActionLabel: (label) =>
              chatVm.addToolActionBadge(assistantMsgId, label),
          onActivityUpdate: (nextActivity) {
            _activity = nextActivity;
            notifyListeners();
          },
        ),
      );

      chatVm.finalizeAssistantMessage(
        assistantMsgId,
        tokensUsed: result.tokensUsed,
        fromCache: result.fromCache,
      );
      _studyStreak = await persistence.recordStudyActivity();

      if (voiceOutput.autoSpeak && result.fullText.trim().isNotEmpty) {
        unawaited(
          voiceOutput.speak(result.fullText, messageId: assistantMsgId),
        );
      }
    } on GeminiApiException catch (e) {
      _activity = AgentActivityState(
        stage: AgentStage.error,
        actionTitle: 'API Key Attention',
        description: e.message,
        progress: 0.0,
        activePanel: PanelId.chat,
        isPointerVisible: false,
      );
      chatVm.finalizeAssistantMessage(
        assistantMsgId,
        isError: true,
        overrideText: 'Gemini-Hinweis: ${e.message}',
      );
    } catch (e) {
      _activity = AgentActivityState(
        stage: AgentStage.error,
        actionTitle: 'Lesson Interrupted',
        description: '$e',
        progress: 0.0,
        activePanel: PanelId.chat,
        isPointerVisible: false,
      );
      chatVm.finalizeAssistantMessage(
        assistantMsgId,
        isError: true,
        overrideText: 'Fehler bei der Lektion: $e',
      );
    } finally {
      chatVm.setGenerating(false);
      notifyListeners();
    }
  }

  void stopGeneration() {
    orchestrator.cancelActiveRun();
    voiceOutput.stop();
  }

  @override
  List<WhiteboardElement> get currentWhiteboardElements => whiteboardVm.elements;

  @override
  List<StudyNote> get currentNotes => notesVm.allNotes;

  @override
  List<Flashcard> get currentFlashcards => flashcardsVm.allCards;

  @override
  String addAiShape({
    required String shape,
    required double x,
    required double y,
    required double width,
    required double height,
    required String label,
    String? color,
  }) {
    _ensurePanelVisible(PanelId.whiteboard);
    final element = WhiteboardElement(
      id: _uuid.v4(),
      type: WhiteboardElementType.fromWire(shape),
      x: x,
      y: y,
      width: width,
      height: height,
      label: label,
      colorValue: WhiteboardElement.parseColorHex(color),
      createdByAi: true,
      createdAt: DateTime.now(),
    );
    return whiteboardVm.addAiElement(element);
  }

  @override
  String addAiArrow({
    required double fromX,
    required double fromY,
    required double toX,
    required double toY,
    String? label,
    String? color,
    bool lineOnly = false,
  }) {
    _ensurePanelVisible(PanelId.whiteboard);
    final element = WhiteboardElement(
      id: _uuid.v4(),
      type: lineOnly ? WhiteboardElementType.line : WhiteboardElementType.arrow,
      x: fromX,
      y: fromY,
      endX: toX,
      endY: toY,
      label: label ?? '',
      colorValue: WhiteboardElement.parseColorHex(color, fallback: 0xFFA855F7),
      createdByAi: true,
      createdAt: DateTime.now(),
    );
    return whiteboardVm.addAiElement(element);
  }

  @override
  String addAiText({
    required double x,
    required double y,
    required String text,
    String? color,
  }) {
    _ensurePanelVisible(PanelId.whiteboard);
    final element = WhiteboardElement(
      id: _uuid.v4(),
      type: WhiteboardElementType.text,
      x: x,
      y: y,
      label: text,
      colorValue: WhiteboardElement.parseColorHex(color, fallback: 0xFF2DD4BF),
      createdByAi: true,
      createdAt: DateTime.now(),
    );
    return whiteboardVm.addAiElement(element);
  }

  @override
  String upsertAiNote({
    required String title,
    required String summary,
    required List<String> bulletPoints,
    required List<String> keyTerms,
  }) {
    _ensurePanelVisible(PanelId.notes);
    return notesVm.upsertNote(
      title: title,
      summary: summary,
      bulletPoints: bulletPoints,
      keyTerms: keyTerms,
      createdByAi: true,
    );
  }

  @override
  String addAiFlashcard({
    required String front,
    required String back,
    required String topic,
  }) {
    _ensurePanelVisible(PanelId.flashcards);
    return flashcardsVm.addCard(
      front: front,
      back: back,
      topic: topic,
      createdByAi: true,
    );
  }

  void _ensurePanelVisible(PanelId id) {
    final win = _windows[id];
    if (win != null && win.isMinimized) {
      _windows[id] = win.copyWith(isMinimized: false);
    }
    if (_mobileTab != id) {
      _mobileUnreadBadges.add(id);
    }
  }

  void _handleAgentEvent(AgentEvent event) {
    if (event is AgentPointerMovedEvent) {
      final resolved = _resolvePointerOffset(
        panel: event.panel,
        canvasPoint: event.canvasPoint,
      );
      if (resolved != null) {
        _pointerScreenOffset = resolved;
        notifyListeners();
      }
    }
  }

  Offset? _resolvePointerOffset({
    required PanelId panel,
    Offset? canvasPoint,
  }) {
    final stackBox =
        workspaceStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || !stackBox.hasSize) return null;

    if (panel == PanelId.whiteboard && canvasPoint != null) {
      final canvasBox = whiteboardCanvasKey.currentContext?.findRenderObject()
          as RenderBox?;
      if (canvasBox != null && canvasBox.hasSize) {
        final viewportLocal = whiteboardVm.canvasToViewport(canvasPoint);
        final clampedLocal = Offset(
          viewportLocal.dx.clamp(24.0, canvasBox.size.width - 40),
          viewportLocal.dy.clamp(24.0, canvasBox.size.height - 40),
        );
        final global = canvasBox.localToGlobal(clampedLocal);
        return stackBox.globalToLocal(global);
      }
    }

    final panelBox =
        panelKeys[panel]?.currentContext?.findRenderObject() as RenderBox?;
    if (panelBox != null && panelBox.hasSize) {
      final localCenter = Offset(
        (panelBox.size.width * 0.45).clamp(24.0, panelBox.size.width - 40),
        (panelBox.size.height * 0.35).clamp(42.0, panelBox.size.height - 40),
      );
      final global = panelBox.localToGlobal(localCenter);
      return stackBox.globalToLocal(global);
    }
    return null;
  }

  @override
  void dispose() {
    _eventSub.cancel();
    super.dispose();
  }
}
