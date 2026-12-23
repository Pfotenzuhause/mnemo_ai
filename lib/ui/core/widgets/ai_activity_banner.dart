import 'package:flutter/material.dart';

import '../../../domain/models/agent_event.dart';
import '../theme/mnemo_theme.dart';

/// Live HUD pill showing Mnemo AI's real-time stage, description, and progress.
class AiActivityBanner extends StatelessWidget {
  const AiActivityBanner({
    super.key,
    required this.activity,
    this.compact = false,
  });

  final AgentActivityState activity;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = switch (activity.stage) {
      AgentStage.idle => MnemoColors.textSecondary,
      AgentStage.analyzing => MnemoColors.purple,
      AgentStage.explaining => MnemoColors.cyan,
      AgentStage.drawing => MnemoColors.turquoise,
      AgentStage.takingNotes => MnemoColors.amber,
      AgentStage.creatingFlashcards => MnemoColors.purple,
      AgentStage.completed => MnemoColors.emerald,
      AgentStage.error => MnemoColors.rose,
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: const Color(0x990D1638),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: activity.isBusy
              ? accent.withValues(alpha: 0.72)
              : MnemoColors.glassBorder,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _StatusDot(color: accent, pulse: activity.isBusy),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  activity.actionTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '• ${activity.description}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: MnemoColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (activity.isBusy || activity.stage == AgentStage.completed) ...[
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                width: compact ? 140 : 240,
                height: 3,
                child: LinearProgressIndicator(
                  value: activity.progress.clamp(0.05, 1.0),
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusDot extends StatefulWidget {
  const _StatusDot({required this.color, required this.pulse});

  final Color color;
  final bool pulse;

  @override
  State<_StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<_StatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    if (widget.pulse) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulse && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.pulse && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final scale = widget.pulse ? 0.85 + 0.35 * _ctrl.value : 1.0;
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
              boxShadow: widget.pulse
                  ? [
                      BoxShadow(
                        color: widget.color.withValues(alpha: 0.7),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
          ),
        );
      },
    );
  }
}
