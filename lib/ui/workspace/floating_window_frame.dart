import 'package:flutter/material.dart';

import '../../domain/models/floating_window_state.dart';
import '../../domain/models/panel_id.dart';
import '../core/theme/mnemo_theme.dart';
import '../core/widgets/glass_panel.dart';

/// Draggable, resizable floating window frame matching the reference OS-window look.
/// Uses passive [Listener] for focus-on-pointer-down so child buttons never lose taps.
class FloatingWindowFrame extends StatelessWidget {
  const FloatingWindowFrame({
    super.key,
    required this.windowState,
    required this.bounds,
    required this.isAiActive,
    required this.panelKey,
    required this.onFocus,
    required this.onDragDelta,
    required this.onResizeDelta,
    required this.onInteractionEnd,
    required this.onMinimize,
    required this.onMaximize,
    required this.child,
  });

  final FloatingWindowState windowState;
  final Size bounds;
  final bool isAiActive;
  final GlobalKey panelKey;
  final VoidCallback onFocus;
  final ValueChanged<Offset> onDragDelta;
  final ValueChanged<Offset> onResizeDelta;
  final VoidCallback onInteractionEnd;
  final VoidCallback onMinimize;
  final VoidCallback onMaximize;
  final Widget child;

  Color _accentFor(PanelId id) => switch (id) {
        PanelId.chat => MnemoColors.electricBlue,
        PanelId.whiteboard => MnemoColors.amber,
        PanelId.notes => MnemoColors.purple,
        PanelId.flashcards => MnemoColors.turquoise,
      };

  @override
  Widget build(BuildContext context) {
    final maxW = (bounds.width - 24).clamp(300.0, 4000.0);
    final maxH = (bounds.height - 24).clamp(220.0, 4000.0);

    final left = windowState.isMaximized
        ? 12.0
        : windowState.x.clamp(8.0, (bounds.width - 140).clamp(8.0, 4000.0));
    final top = windowState.isMaximized
        ? 12.0
        : windowState.y.clamp(8.0, (bounds.height - 90).clamp(8.0, 4000.0));
    final width = windowState.isMaximized
        ? maxW
        : windowState.width.clamp(280.0, maxW);
    final height = windowState.isMaximized
        ? maxH
        : windowState.height.clamp(220.0, maxH);

    final accent = _accentFor(windowState.panelId);

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => onFocus(),
        child: Container(
          key: panelKey,
          child: GlassPanel(
            isAiActive: isAiActive,
            accentColor: accent,
            child: Stack(
              children: [
                Column(
                  children: [
                    _buildTitleBar(accent),
                    Expanded(child: child),
                  ],
                ),
                if (!windowState.isMaximized)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeDownRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (_) => onFocus(),
                        onPanUpdate: (details) => onResizeDelta(details.delta),
                        onPanEnd: (_) => onInteractionEnd(),
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: Icon(
                            Icons.south_east_rounded,
                            size: 13,
                            color: MnemoColors.textMuted.withValues(alpha: 0.75),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleBar(Color accent) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => onFocus(),
      onPanUpdate: (details) => onDragDelta(details.delta),
      onPanEnd: (_) => onInteractionEnd(),
      onDoubleTap: onMaximize,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: MnemoColors.windowHeaderBg,
          border: Border(
            bottom: BorderSide(
              color: isAiActive
                  ? accent.withValues(alpha: 0.65)
                  : MnemoColors.glassBorder,
            ),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                windowState.panelId.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: MnemoColors.textPrimary,
                ),
              ),
            ),
            if (isAiActive)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'AI Active',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Minimize',
              onPressed: onMinimize,
              icon: const Icon(Icons.remove_rounded, size: 14),
              color: MnemoColors.textSecondary,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
            ),
            IconButton(
              tooltip: windowState.isMaximized ? 'Restore' : 'Maximize',
              onPressed: onMaximize,
              icon: Icon(
                windowState.isMaximized
                    ? Icons.filter_none_rounded
                    : Icons.crop_square_rounded,
                size: 13,
              ),
              color: MnemoColors.textSecondary,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
            ),
          ],
        ),
      ),
    );
  }
}
