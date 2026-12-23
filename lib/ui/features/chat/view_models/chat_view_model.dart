import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/repositories/lesson_persistence_repository.dart';
import '../../../../domain/models/chat_message.dart';

/// Manages Mnemo Chat conversation history and live streaming message state.
class ChatViewModel extends ChangeNotifier {
  ChatViewModel({required LessonPersistenceRepository persistence})
      : _persistence = persistence;

  final LessonPersistenceRepository _persistence;
  final Uuid _uuid = const Uuid();

  final List<ChatMessage> _messages = [];
  bool _isGenerating = false;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isGenerating => _isGenerating;

  Future<void> load() async {
    final loaded = await _persistence.loadMessages();
    _messages
      ..clear()
      ..addAll(loaded);
    notifyListeners();
  }

  void setGenerating(bool value) {
    _isGenerating = value;
    notifyListeners();
  }

  String appendUserMessage(String text) {
    final id = _uuid.v4();
    _messages.add(
      ChatMessage(
        id: id,
        role: ChatRole.user,
        text: text.trim(),
        timestamp: DateTime.now(),
      ),
    );
    notifyListeners();
    _persistence.saveMessages(_messages);
    return id;
  }

  String startAssistantStreamingMessage() {
    final id = _uuid.v4();
    _messages.add(
      ChatMessage(
        id: id,
        role: ChatRole.assistant,
        text: '',
        timestamp: DateTime.now(),
        isStreaming: true,
      ),
    );
    notifyListeners();
    return id;
  }

  void appendStreamDelta(String messageId, String delta) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    final current = _messages[idx];
    _messages[idx] = current.copyWith(text: '${current.text}$delta');
    notifyListeners();
  }

  void addToolActionBadge(String messageId, String label) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    final current = _messages[idx];
    _messages[idx] = current.copyWith(
      toolActions: [...current.toolActions, label],
    );
    notifyListeners();
  }

  void finalizeAssistantMessage(
    String messageId, {
    int tokensUsed = 0,
    bool fromCache = false,
    bool isError = false,
    String? overrideText,
  }) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    final current = _messages[idx];
    final nextText = overrideText ??
        (current.text.trim().isEmpty
            ? 'Lesson updates added to your workspace.'
            : current.text);
    _messages[idx] = current.copyWith(
      text: nextText,
      isStreaming: false,
      tokensUsed: tokensUsed,
      fromCache: fromCache,
      isError: isError,
    );
    notifyListeners();
    _persistence.saveMessages(_messages);
  }

  Future<void> clearHistory() async {
    _messages.clear();
    notifyListeners();
    await _persistence.saveMessages(_messages);
  }
}
