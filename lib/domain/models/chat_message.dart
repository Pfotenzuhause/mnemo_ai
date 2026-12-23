/// Role of a message inside Mnemo Chat.
enum ChatRole {
  user,
  assistant,
  system,
}

/// A single chat entry in a lesson conversation.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.timestamp,
    this.isStreaming = false,
    this.toolActions = const [],
    this.tokensUsed = 0,
    this.fromCache = false,
    this.isError = false,
  });

  final String id;
  final ChatRole role;
  final String text;
  final DateTime timestamp;
  final bool isStreaming;
  final List<String> toolActions;
  final int tokensUsed;
  final bool fromCache;
  final bool isError;

  ChatMessage copyWith({
    String? id,
    ChatRole? role,
    String? text,
    DateTime? timestamp,
    bool? isStreaming,
    List<String>? toolActions,
    int? tokensUsed,
    bool? fromCache,
    bool? isError,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      isStreaming: isStreaming ?? this.isStreaming,
      toolActions: toolActions ?? this.toolActions,
      tokensUsed: tokensUsed ?? this.tokensUsed,
      fromCache: fromCache ?? this.fromCache,
      isError: isError ?? this.isError,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String? ?? '',
      role: ChatRole.values.firstWhere(
        (r) => r.name == json['role'],
        orElse: () => ChatRole.assistant,
      ),
      text: json['text'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      toolActions: (json['toolActions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      tokensUsed: (json['tokensUsed'] as num?)?.toInt() ?? 0,
      fromCache: json['fromCache'] as bool? ?? false,
      isError: json['isError'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'role': role.name,
      'text': text,
      'timestamp': timestamp.toIso8601String(),
      'toolActions': toolActions,
      'tokensUsed': tokensUsed,
      'fromCache': fromCache,
      'isError': isError,
    };
  }
}
