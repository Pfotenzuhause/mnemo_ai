import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models/panel_id.dart';
import '../core/theme/mnemo_theme.dart';
import '../core/widgets/agent_pointer_overlay.dart';
import '../core/widgets/ai_activity_banner.dart';
import '../core/widgets/mnemo_logo.dart';
import '../features/chat/views/chat_panel_view.dart';
import '../features/flashcards/views/flashcards_panel_view.dart';
import '../features/notes/views/notes_panel_view.dart';
import '../features/whiteboard/views/whiteboard_panel_view.dart';
import 'floating_window_frame.dart';
import 'workspace_coordinator.dart';

/// Clean desktop workspace with top panel-switcher buttons, floating windows,
/// voice toggle, keyboard shortcuts, and live Mnemo pointer.
class DesktopWorkspaceView extends StatefulWidget {
  const DesktopWorkspaceView({
    super.key,
    required this.coordinator,
    required this.onOpenSettings,
  });

  final WorkspaceCoordinator coordinator;
  final VoidCallback onOpenSettings;

  @override
  State<DesktopWorkspaceView> createState() => _DesktopWorkspaceViewState();
}

class _DesktopWorkspaceViewState extends State<DesktopWorkspaceView> {
  final FocusNode _chatInputFocus = FocusNode();
  Size _lastWorkspaceSize = const Size(1280, 720);

  @override
  void dispose() {
    _chatInputFocus.dispose();
    super.dispose();
  }

  Widget _buildPanelContent(PanelId id) {
    final c = widget.coordinator;
    return switch (id) {
      PanelId.chat => ChatPanelView(
          chatVm: c.chatVm,
          keyPool: c.keyPool,
          voiceInput: c.voiceInput,
          voiceOutput: c.voiceOutput,
          onSend: c.askMnemo,
          onStop: c.stopGeneration,
          onOpenSettings: widget.onOpenSettings,
          inputFocusNode: _chatInputFocus,
        ),
      PanelId.whiteboard => WhiteboardPanelView(
          viewModel: c.whiteboardVm,
          canvasKey: c.whiteboardCanvasKey,
        ),
      PanelId.notes => NotesPanelView(viewModel: c.notesVm),
      PanelId.flashcards => FlashcardsPanelView(viewModel: c.flashcardsVm),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.coordinator;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            c.bringToFront(PanelId.chat),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            c.bringToFront(PanelId.whiteboard),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            c.bringToFront(PanelId.notes),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            c.bringToFront(PanelId.flashcards),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          c.bringToFront(PanelId.chat);
          _chatInputFocus.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): () =>
            c.resetDefaultLayout(_lastWorkspaceSize),
        const SingleActivator(LogicalKeyboardKey.comma, control: true):
            widget.onOpenSettings,
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([c, c.keyPool, c.voiceOutput]),
        builder: (context, _) {
          final readyKeys = c.keyPool.readyKeyCount;
          final totalKeys = c.keyPool.keys.length;

          return Column(
            children: [
              _buildTopCommandBar(readyKeys, totalKeys),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final area =
                        Size(constraints.maxWidth, constraints.maxHeight);
                    _lastWorkspaceSize = area;

                    return Stack(
                      key: c.workspaceStackKey,
                      children: [
                        for (final win in c.sortedVisibleWindows)
                          FloatingWindowFrame(
                            key: ValueKey(win.panelId),
                            windowState: win,
                            bounds: area,
                            isAiActive: c.activity.isBusy &&
                                c.activity.activePanel == win.panelId,
                            panelKey: c.panelKeys[win.panelId]!,
                            onFocus: () => c.bringToFront(win.panelId),
                            onDragDelta: (d) =>
                                c.moveWindow(win.panelId, d, area),
                            onResizeDelta: (d) =>
                                c.resizeWindow(win.panelId, d, area),
                            onInteractionEnd: c.commitWindowLayout,
                            onMinimize: () => c.toggleMinimize(win.panelId),
                            onMaximize: () => c.toggleMaximize(win.panelId),
                            child: _buildPanelContent(win.panelId),
                          ),
                        if (c.minimizedWindows.isNotEmpty)
                          Positioned(
                            left: 16,
                            bottom: 14,
                            child: _buildMinimizedDock(),
                          ),
                        AgentPointerOverlay(
                          visible: c.activity.isPointerVisible,
                          targetOffset: c.activity.isPointerVisible
                              ? c.pointerScreenOffset
                              : Offset(area.width * 0.58, area.height * 0.66),
                          label: c.activity.isPointerVisible
                              ? c.activity.pointerLabel ?? 'Mnemo'
                              : 'Mnemo',
                          accentColor: c.pointerAccentColor,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTopCommandBar(int readyKeys, int totalKeys) {
    final c = widget.coordinator;
    final autoSpeak = c.voiceOutput.autoSpeak;

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: MnemoColors.windowHeaderBg,
        border: Border(
          bottom: BorderSide(color: MnemoColors.glassBorder),
        ),
      ),
      child: Row(
        children: [
          const MnemoLogo(fontSize: 18),
          const SizedBox(width: 16),
          // Working 1-click panel switcher / opener buttons
          _panelNavButton(PanelId.chat, Icons.chat_bubble_outline_rounded, 'Chat'),
          const SizedBox(width: 4),
          _panelNavButton(PanelId.whiteboard, Icons.gesture_rounded, 'Whiteboard'),
          const SizedBox(width: 4),
          _panelNavButton(PanelId.notes, Icons.description_outlined, 'Notizen'),
          const SizedBox(width: 4),
          _panelNavButton(PanelId.flashcards, Icons.style_outlined, 'Karten'),
          const SizedBox(width: 12),
          Expanded(
            child: c.activity.isBusy
                ? Center(child: AiActivityBanner(activity: c.activity))
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: autoSpeak ? 'Sprachausgabe AN' : 'Sprachausgabe AUS',
            child: TextButton.icon(
              onPressed: c.voiceOutput.toggleAutoSpeak,
              style: TextButton.styleFrom(
                foregroundColor: autoSpeak
                    ? MnemoColors.turquoise
                    : MnemoColors.textSecondary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              icon: Icon(
                autoSpeak ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                size: 16,
              ),
              label: Text(
                autoSpeak ? 'Stimme AN' : 'Stimme AUS',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          Tooltip(
            message: 'Alle 4 Fenster anordnen (Ctrl+R)',
            child: IconButton(
              onPressed: () => c.resetDefaultLayout(_lastWorkspaceSize),
              icon: const Icon(Icons.grid_view_rounded, size: 18),
            ),
          ),
          const SizedBox(width: 4),
          OutlinedButton.icon(
            onPressed: widget.onOpenSettings,
            style: OutlinedButton.styleFrom(
              foregroundColor: MnemoColors.textPrimary,
              side: BorderSide(
                color: readyKeys > 0
                    ? MnemoColors.glassBorder
                    : MnemoColors.amber.withValues(alpha: 0.7),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              minimumSize: Size.zero,
            ),
            icon: Icon(
              Icons.vpn_key_rounded,
              size: 14,
              color: readyKeys > 0 ? MnemoColors.emerald : MnemoColors.amber,
            ),
            label: Text(
              '$readyKeys/$totalKeys Keys',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panelNavButton(PanelId id, IconData icon, String label) {
    final c = widget.coordinator;
    final win = c.windows[id];
    final isVisible = win != null && !win.isMinimized;
    final isTop = c.topVisiblePanelId == id;

    return TextButton.icon(
      onPressed: () {
        c.bringToFront(id);
        if (id == PanelId.chat) {
          _chatInputFocus.requestFocus();
        }
      },
      style: TextButton.styleFrom(
        backgroundColor: isTop
            ? MnemoColors.electricBlue.withValues(alpha: 0.16)
            : (isVisible ? Colors.white.withValues(alpha: 0.04) : Colors.transparent),
        foregroundColor: isTop
            ? MnemoColors.textPrimary
            : (isVisible ? MnemoColors.textSecondary : MnemoColors.textMuted),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: Icon(icon, size: 15),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildMinimizedDock() {
    final c = widget.coordinator;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: MnemoColors.windowHeaderBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MnemoColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final win in c.minimizedWindows)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ActionChip(
                avatar: const Icon(Icons.open_in_new_rounded, size: 14),
                label: Text(
                  win.panelId.title,
                  style: const TextStyle(fontSize: 11.5),
                ),
                onPressed: () => c.bringToFront(win.panelId),
              ),
            ),
        ],
      ),
    );
  }
}
