import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_ai/data/repositories/api_key_pool_repository.dart';
import 'package:mnemo_ai/data/services/agent_orchestrator.dart';
import 'package:mnemo_ai/data/services/gemini_client.dart';
import 'package:mnemo_ai/data/services/key_vault_storage.dart';
import 'package:mnemo_ai/data/services/response_cache_service.dart';
import 'package:mnemo_ai/domain/models/agent_event.dart';
import 'package:mnemo_ai/domain/models/flashcard.dart';
import 'package:mnemo_ai/domain/models/panel_id.dart';
import 'package:mnemo_ai/domain/models/study_note.dart';
import 'package:mnemo_ai/domain/models/whiteboard_element.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGeminiClient extends GeminiClient {
  int callCount = 0;

  @override
  Stream<GeminiStreamDelta> streamGenerateContent({
    required String apiKey,
    required String modelId,
    required String systemInstruction,
    required List<Map<String, dynamic>> contents,
    required List<Map<String, dynamic>> tools,
    required int maxOutputTokens,
    required int thinkingBudget,
  }) async* {
    callCount++;
    // First key fails with quota exhausted -> orchestrator must rotate to key 2!
    if (apiKey == 'exhausted-key') {
      throw const GeminiApiException(
        kind: GeminiErrorKind.quotaExhausted,
        message: 'Quota exceeded',
        statusCode: 429,
      );
    }

    // Round 1: emit tool calls; Round 2: emit explanation text.
    final lastRole = contents.last['role'];
    final parts = contents.last['parts'] as List<dynamic>;
    final hasToolResponse =
        lastRole == 'user' && parts.first.toString().contains('functionResponse');

    if (!hasToolResponse) {
      yield const GeminiStreamDelta(
        functionCalls: [
          GeminiFunctionCall(
            name: 'draw_shape',
            args: {
              'shape': 'rounded_rect',
              'x': 120,
              'y': 100,
              'width': 180,
              'height': 80,
              'label': 'Chloroplast',
              'color': 'cyan',
            },
          ),
          GeminiFunctionCall(
            name: 'create_note',
            args: {
              'title': 'Photosynthesis',
              'summary': 'Light energy converts CO2 and H2O into glucose.',
              'bullet_points': ['Light reactions in thylakoid'],
              'key_terms': ['ATP', 'Chlorophyll'],
            },
          ),
          GeminiFunctionCall(
            name: 'create_flashcard',
            args: {
              'front': 'Where do light reactions occur?',
              'back': 'In the thylakoid membranes.',
              'topic': 'Biology',
            },
          ),
        ],
        promptTokens: 120,
        outputTokens: 60,
      );
    } else {
      yield const GeminiStreamDelta(
        textDelta: 'Photosynthesis converts sunlight into chemical energy.',
        promptTokens: 150,
        outputTokens: 25,
      );
    }
  }
}

class _FakeToolTarget implements WorkspaceToolTarget {
  final List<WhiteboardElement> shapes = [];
  final List<StudyNote> notes = [];
  final List<Flashcard> cards = [];

  @override
  List<WhiteboardElement> get currentWhiteboardElements => shapes;
  @override
  List<StudyNote> get currentNotes => notes;
  @override
  List<Flashcard> get currentFlashcards => cards;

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
    final id = 'shape-${shapes.length + 1}';
    shapes.add(
      WhiteboardElement(
        id: id,
        type: WhiteboardElementType.fromWire(shape),
        x: x,
        y: y,
        width: width,
        height: height,
        label: label,
        createdAt: DateTime.now(),
      ),
    );
    return id;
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
  }) =>
      'arrow-1';

  @override
  String addAiText({
    required double x,
    required double y,
    required String text,
    String? color,
  }) =>
      'text-1';

  @override
  String upsertAiNote({
    required String title,
    required String summary,
    required List<String> bulletPoints,
    required List<String> keyTerms,
  }) {
    final id = 'note-${notes.length + 1}';
    notes.add(
      StudyNote(
        id: id,
        title: title,
        summary: summary,
        bulletPoints: bulletPoints,
        keyTerms: keyTerms,
        updatedAt: DateTime.now(),
      ),
    );
    return id;
  }

  @override
  String addAiFlashcard({
    required String front,
    required String back,
    required String topic,
  }) {
    final id = 'card-${cards.length + 1}';
    cards.add(Flashcard(id: id, front: front, back: back, topic: topic));
    return id;
  }
}

void main() {
  test(
      'AgentOrchestrator rotates off exhausted key, executes real tools, emits pointer events, and caches repeat queries',
      () async {
    SharedPreferences.setMockInitialValues({});
    final keyPool = ApiKeyPoolRepository(vaultStorage: InMemoryKeyVaultStorage());
    await keyPool.load();
    await keyPool.addKey('exhausted-key', label: 'Primary');
    await keyPool.addKey('healthy-backup-key', label: 'Backup');

    final fakeClient = _FakeGeminiClient();
    final eventBus = AgentEventBus();
    final events = <AgentEvent>[];
    final sub = eventBus.stream.listen(events.add);

    final orchestrator = AgentOrchestrator(
      keyPool: keyPool,
      geminiClient: fakeClient,
      eventBus: eventBus,
      cacheService: ResponseCacheService(),
    );

    final target = _FakeToolTarget();
    final text = StringBuffer();

    final firstRun = await orchestrator.runLesson(
      userPrompt: 'Explain photosynthesis',
      history: const [],
      target: target,
      callbacks: OrchestratorCallbacks(
        onTextDelta: text.write,
        onToolActionLabel: (_) {},
        onActivityUpdate: (_) {},
      ),
    );

    expect(firstRun.fromCache, isFalse);
    expect(text.toString(), contains('Photosynthesis'));
    expect(target.shapes.length, equals(1));
    expect(target.notes.length, equals(1));
    expect(target.cards.length, equals(1));
    expect(
      events.whereType<AgentPointerMovedEvent>().any(
            (e) => e.panel == PanelId.whiteboard && e.canvasPoint != null,
          ),
      isTrue,
    );

    // Identical prompt hits local cache and consumes 0 tokens / 0 API calls.
    final callsBeforeCache = fakeClient.callCount;
    final cachedRun = await orchestrator.runLesson(
      userPrompt: '  explain photosynthesis ',
      history: const [],
      target: target,
      callbacks: OrchestratorCallbacks(
        onTextDelta: (_) {},
        onToolActionLabel: (_) {},
        onActivityUpdate: (_) {},
      ),
    );

    expect(cachedRun.fromCache, isTrue);
    expect(cachedRun.tokensUsed, equals(0));
    expect(fakeClient.callCount, equals(callsBeforeCache));

    await sub.cancel();
    eventBus.dispose();
  });
}
