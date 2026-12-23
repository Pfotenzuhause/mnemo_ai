import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_ai/data/repositories/api_key_pool_repository.dart';
import 'package:mnemo_ai/data/repositories/lesson_persistence_repository.dart';
import 'package:mnemo_ai/data/services/agent_orchestrator.dart';
import 'package:mnemo_ai/data/services/gemini_client.dart';
import 'package:mnemo_ai/data/services/key_vault_storage.dart';
import 'package:mnemo_ai/data/services/voice_input_service.dart';
import 'package:mnemo_ai/data/services/voice_output_service.dart';
import 'package:mnemo_ai/domain/models/agent_event.dart';
import 'package:mnemo_ai/main.dart';
import 'package:mnemo_ai/ui/core/widgets/mnemo_logo.dart';
import 'package:mnemo_ai/ui/features/chat/view_models/chat_view_model.dart';
import 'package:mnemo_ai/ui/features/flashcards/view_models/flashcards_view_model.dart';
import 'package:mnemo_ai/ui/features/notes/view_models/notes_view_model.dart';
import 'package:mnemo_ai/ui/features/whiteboard/view_models/whiteboard_view_model.dart';
import 'package:mnemo_ai/ui/workspace/workspace_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<WorkspaceCoordinator> buildCoordinator() async {
    SharedPreferences.setMockInitialValues({});
    final keyPool = ApiKeyPoolRepository(vaultStorage: InMemoryKeyVaultStorage());
    final persistence = LessonPersistenceRepository();
    final eventBus = AgentEventBus();
    final geminiClient = GeminiClient();

    final coordinator = WorkspaceCoordinator(
      keyPool: keyPool,
      persistence: persistence,
      eventBus: eventBus,
      orchestrator: AgentOrchestrator(
        keyPool: keyPool,
        geminiClient: geminiClient,
        eventBus: eventBus,
      ),
      voiceInput: VoiceInputService(),
      voiceOutput: VoiceOutputService(enableTtsEngine: false),
      chatVm: ChatViewModel(persistence: persistence),
      whiteboardVm: WhiteboardViewModel(persistence: persistence),
      notesVm: NotesViewModel(persistence: persistence),
      flashcardsVm: FlashcardsViewModel(persistence: persistence),
    );
    await coordinator.initialize();
    return coordinator;
  }

  testWidgets('Renders desktop floating panels on wide viewport',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final coordinator = await buildCoordinator();
    await tester.pumpWidget(
      MnemoAiApp(
        coordinator: coordinator,
        geminiClient: GeminiClient(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(MnemoLogo), findsOneWidget);
    expect(find.text('Mnemo Chat'), findsOneWidget);
    expect(find.text('Live Whiteboard'), findsOneWidget);
    expect(find.text('Automatic Notes'), findsOneWidget);
    expect(find.text('Flashcards'), findsOneWidget);
    expect(find.text('Token Saver ON'), findsOneWidget);

    // Top bar panel buttons + voice toggle work cleanly
    await tester.tap(find.text('Whiteboard'));
    await tester.pump();
    await tester.tap(find.text('Stimme AN'));
    await tester.pump();
    expect(find.text('Stimme AUS'), findsOneWidget);
  });

  testWidgets('Renders mobile bottom navigation on narrow viewport',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final coordinator = await buildCoordinator();
    await tester.pumpWidget(
      MnemoAiApp(
        coordinator: coordinator,
        geminiClient: GeminiClient(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Board'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Cards'), findsOneWidget);

    await tester.tap(find.text('Board'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Infinite Live Whiteboard'), findsOneWidget);
  });
}
