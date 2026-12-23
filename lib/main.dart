import 'package:flutter/material.dart';

import 'data/repositories/api_key_pool_repository.dart';
import 'data/repositories/lesson_persistence_repository.dart';
import 'data/services/agent_orchestrator.dart';
import 'data/services/gemini_client.dart';
import 'data/services/key_vault_storage.dart';
import 'data/services/response_cache_service.dart';
import 'data/services/voice_input_service.dart';
import 'data/services/voice_output_service.dart';
import 'domain/models/agent_event.dart';
import 'ui/core/theme/mnemo_theme.dart';
import 'ui/features/chat/view_models/chat_view_model.dart';
import 'ui/features/flashcards/view_models/flashcards_view_model.dart';
import 'ui/features/notes/view_models/notes_view_model.dart';
import 'ui/features/whiteboard/view_models/whiteboard_view_model.dart';
import 'ui/workspace/mnemo_shell.dart';
import 'ui/workspace/workspace_coordinator.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final vaultStorage = SecureKeyVaultStorage();
  final keyPool = ApiKeyPoolRepository(vaultStorage: vaultStorage);
  final persistence = LessonPersistenceRepository();
  final geminiClient = GeminiClient();
  final eventBus = AgentEventBus();
  final cacheService = ResponseCacheService();
  final voiceInput = VoiceInputService();
  final voiceOutput = VoiceOutputService();

  final orchestrator = AgentOrchestrator(
    keyPool: keyPool,
    geminiClient: geminiClient,
    eventBus: eventBus,
    cacheService: cacheService,
  );

  final coordinator = WorkspaceCoordinator(
    keyPool: keyPool,
    persistence: persistence,
    eventBus: eventBus,
    orchestrator: orchestrator,
    voiceInput: voiceInput,
    voiceOutput: voiceOutput,
    chatVm: ChatViewModel(persistence: persistence),
    whiteboardVm: WhiteboardViewModel(persistence: persistence),
    notesVm: NotesViewModel(persistence: persistence),
    flashcardsVm: FlashcardsViewModel(persistence: persistence),
  )..initialize();

  runApp(
    MnemoAiApp(
      coordinator: coordinator,
      geminiClient: geminiClient,
    ),
  );
}

class MnemoAiApp extends StatelessWidget {
  const MnemoAiApp({
    super.key,
    required this.coordinator,
    required this.geminiClient,
  });

  final WorkspaceCoordinator coordinator;
  final GeminiClient geminiClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mnemo AI',
      debugShowCheckedModeBanner: false,
      theme: MnemoTheme.dark(),
      home: MnemoShell(
        coordinator: coordinator,
        geminiClient: geminiClient,
      ),
    );
  }
}
