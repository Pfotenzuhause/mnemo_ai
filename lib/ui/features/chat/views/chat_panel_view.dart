import 'package:flutter/material.dart';

import '../../../../data/repositories/api_key_pool_repository.dart';
import '../../../../data/services/voice_input_service.dart';
import '../../../../data/services/voice_output_service.dart';
import '../../../../domain/models/chat_message.dart';
import '../../../core/theme/mnemo_theme.dart';
import '../view_models/chat_view_model.dart';

class ChatPanelView extends StatefulWidget {
  const ChatPanelView({
    super.key,
    required this.chatVm,
    required this.keyPool,
    required this.voiceInput,
    required this.voiceOutput,
    required this.onSend,
    required this.onStop,
    required this.onOpenSettings,
    this.inputFocusNode,
  });

  final ChatViewModel chatVm;
  final ApiKeyPoolRepository keyPool;
  final VoiceInputService voiceInput;
  final VoiceOutputService voiceOutput;
  final ValueChanged<String> onSend;
  final VoidCallback onStop;
  final VoidCallback onOpenSettings;
  final FocusNode? inputFocusNode;

  @override
  State<ChatPanelView> createState() => _ChatPanelViewState();
}

class _ChatPanelViewState extends State<ChatPanelView> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int _lastMsgCount = 0;

  static const _starterPrompts = [
    'Erklär mir Photosynthese und zeichne es mir auf!',
    'Wie funktioniert Backpropagation bei KI-Netzen?',
    'Erkläre Newtons Gesetze mit Skizze & Karteikarten',
    'How does DNA replication work step by step?',
  ];

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _textController.text.trim();
    if (text.isEmpty || widget.chatVm.isGenerating) return;
    _textController.clear();
    _sendOrPromptKey(text);
  }

  void _sendOrPromptKey(String text) {
    if (!widget.keyPool.hasUsableKey) {
      widget.onOpenSettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Bitte zuerst mindestens 1 Gemini API Key eintragen (bis zu 10 möglich).',
            ),
          ),
        );
      }
      return;
    }
    widget.onSend(text);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.chatVm,
        widget.keyPool,
        widget.voiceInput,
        widget.voiceOutput,
      ]),
      builder: (context, _) {
        final messages = widget.chatVm.messages;
        if (messages.length != _lastMsgCount) {
          _lastMsgCount = messages.length;
          _scrollToBottom();
        }

        return Column(
          children: [
            if (!widget.keyPool.hasUsableKey) _buildNoKeyBanner(),
            Expanded(
              child: messages.isEmpty
                  ? _buildEmptyState()
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final isThisSpeaking = widget.voiceOutput.isSpeaking &&
                            widget.voiceOutput.speakingMessageId == msg.id;
                        return _MessageBubble(
                          message: msg,
                          isSpeaking: isThisSpeaking,
                          onToggleSpeak: () {
                            if (isThisSpeaking) {
                              widget.voiceOutput.stop();
                            } else {
                              widget.voiceOutput.speak(
                                msg.text,
                                messageId: msg.id,
                              );
                            }
                          },
                        );
                      },
                    ),
            ),
            _buildComposer(),
          ],
        );
      },
    );
  }

  Widget _buildNoKeyBanner() {
    final hasAny = widget.keyPool.keys.isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: MnemoColors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MnemoColors.amber.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.key_rounded, size: 17, color: MnemoColors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hasAny
                  ? 'Alle Keys sind im Cooldown oder deaktiviert.'
                  : 'Trage 1–10 Gemini API Keys ein, um loszulegen.',
              style: const TextStyle(
                fontSize: 12,
                color: MnemoColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: widget.onOpenSettings,
            style: FilledButton.styleFrom(
              backgroundColor: MnemoColors.amber.withValues(alpha: 0.22),
              foregroundColor: MnemoColors.amber,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Keys', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: const Color(0xFF171E2E),
              border: Border.all(color: MnemoColors.glassBorder),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Neue Lern-Session',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: MnemoColors.textPrimary,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Stell eine Frage per Text oder Mikrofon. Mnemo erklärt dir das Thema, zeichnet aufs Whiteboard und erstellt Notizen & Karteikarten.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: MnemoColors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'BEISPIEL-LEKTIONEN',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: MnemoColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          for (final prompt in _starterPrompts)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => _sendOrPromptKey(prompt),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131B36),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: MnemoColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        size: 16,
                        color: MnemoColors.turquoise,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          prompt,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: MnemoColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    final isGenerating = widget.chatVm.isGenerating;
    final isListening = widget.voiceInput.isListening;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 11),
      decoration: const BoxDecoration(
        color: Color(0xFF0A0F22),
        border: Border(
          top: BorderSide(color: MnemoColors.glassBorder),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => widget.keyPool.setTokenSaverEnabled(
                  !widget.keyPool.tokenSaverEnabled,
                ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: widget.keyPool.tokenSaverEnabled
                        ? MnemoColors.emerald.withValues(alpha: 0.16)
                        : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: widget.keyPool.tokenSaverEnabled
                          ? MnemoColors.emerald.withValues(alpha: 0.6)
                          : MnemoColors.glassBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.eco_rounded,
                        size: 13,
                        color: widget.keyPool.tokenSaverEnabled
                            ? MnemoColors.emerald
                            : MnemoColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.keyPool.tokenSaverEnabled
                            ? 'Token Saver ON'
                            : 'Full Detail',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: widget.keyPool.tokenSaverEnabled
                              ? MnemoColors.emerald
                              : MnemoColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (widget.chatVm.messages.isNotEmpty && !isGenerating)
                TextButton.icon(
                  onPressed: widget.chatVm.clearHistory,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 15),
                  label: const Text('Clear', style: TextStyle(fontSize: 11.5)),
                  style: TextButton.styleFrom(
                    foregroundColor: MnemoColors.textSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: isListening ? 'Aufnahme stoppen' : 'Spracheingabe (Speech-to-Text)',
                onPressed: () async {
                  await widget.voiceInput.toggleListening(
                    onTranscript: (words) {
                      _textController.text = words;
                      _textController.selection = TextSelection.fromPosition(
                        TextPosition(offset: _textController.text.length),
                      );
                    },
                  );
                  if (mounted && widget.voiceInput.error != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(widget.voiceInput.error!)),
                    );
                  }
                },
                style: IconButton.styleFrom(
                  backgroundColor: isListening
                      ? MnemoColors.rose.withValues(alpha: 0.24)
                      : const Color(0xFF151E3C),
                  foregroundColor:
                      isListening ? MnemoColors.rose : MnemoColors.turquoise,
                ),
                icon: Icon(
                  isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _textController,
                  focusNode: widget.inputFocusNode,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submit(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: MnemoColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: isListening
                        ? 'Höre zu... sprich jetzt'
                        : 'Frag Mnemo etwas...',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: isGenerating ? 'Stoppen' : 'Senden',
                onPressed: isGenerating ? widget.onStop : _submit,
                style: IconButton.styleFrom(
                  backgroundColor: isGenerating
                      ? MnemoColors.rose.withValues(alpha: 0.24)
                      : MnemoColors.turquoise,
                  foregroundColor:
                      isGenerating ? MnemoColors.rose : MnemoColors.deepNavy,
                ),
                icon: Icon(
                  isGenerating ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                  size: 20,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isSpeaking,
    required this.onToggleSpeak,
  });

  final ChatMessage message;
  final bool isSpeaking;
  final VoidCallback onToggleSpeak;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == ChatRole.user;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: const BoxConstraints(maxWidth: 460),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(isUser ? 14 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 14),
          ),
          color: isUser
              ? MnemoColors.electricBlue.withValues(alpha: 0.20)
              : (message.isError
                  ? MnemoColors.rose.withValues(alpha: 0.14)
                  : const Color(0xFF171E2E)),
          border: Border.all(
            color: message.isError
                ? MnemoColors.rose.withValues(alpha: 0.5)
                : (isUser
                    ? MnemoColors.electricBlue.withValues(alpha: 0.45)
                    : MnemoColors.glassBorder),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.text.isNotEmpty)
              SelectableText(
                message.text,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: message.isError
                      ? MnemoColors.rose
                      : MnemoColors.textPrimary,
                ),
              )
            else if (message.isStreaming)
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Mnemo denkt nach & bereitet vor...',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            if (message.toolActions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: message.toolActions
                    .map(
                      (action) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: MnemoColors.turquoise.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          action,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: MnemoColors.turquoise,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            if (!isUser && !message.isStreaming && message.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: onToggleSpeak,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSpeaking
                                ? Icons.stop_circle_outlined
                                : Icons.volume_up_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isSpeaking ? 'Stop' : 'Vorlesen',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (message.tokensUsed > 0 || message.fromCache) ...[
                    const SizedBox(width: 8),
                    Text(
                      message.fromCache
                          ? 'Cache • 0 tok'
                          : '${message.tokensUsed} tok',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
