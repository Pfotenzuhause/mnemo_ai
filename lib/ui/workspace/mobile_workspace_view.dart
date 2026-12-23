import 'package:flutter/material.dart';

import '../../domain/models/panel_id.dart';
import '../core/theme/mnemo_theme.dart';
import '../core/widgets/agent_pointer_overlay.dart';
import '../core/widgets/ai_activity_banner.dart';
import '../core/widgets/glass_panel.dart';
import '../core/widgets/mnemo_logo.dart';
import '../features/chat/views/chat_panel_view.dart';
import '../features/flashcards/views/flashcards_panel_view.dart';
import '../features/notes/views/notes_panel_view.dart';
import '../features/whiteboard/views/whiteboard_panel_view.dart';
import 'workspace_coordinator.dart';

/// Android / narrow-screen mobile-first responsive interface with touch gestures,
/// full-screen whiteboard, voice TTS toggle, and bottom navigation.
class MobileWorkspaceView extends StatelessWidget {
  const MobileWorkspaceView({
    super.key,
    required this.coordinator,
    required this.onOpenSettings,
  });

  final WorkspaceCoordinator coordinator;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        coordinator,
        coordinator.keyPool,
        coordinator.voiceOutput,
      ]),
      builder: (context, _) {
        final activeTab = coordinator.mobileTab;
        final readyKeys = coordinator.keyPool.readyKeyCount;
        final totalKeys = coordinator.keyPool.keys.length;
        final autoSpeak = coordinator.voiceOutput.autoSpeak;

        final working = coordinator.activity.isPointerVisible &&
            coordinator.activity.activePanel == activeTab;

        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(
                  color: MnemoColors.windowHeaderBg,
                  border: Border(
                    bottom: BorderSide(
                      color: MnemoColors.glassBorder.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    const MnemoLogo(fontSize: 16, showParticleRing: false),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AiActivityBanner(
                        activity: coordinator.activity,
                        compact: true,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: autoSpeak ? 'Voice ON' : 'Voice OFF',
                      onPressed: coordinator.voiceOutput.toggleAutoSpeak,
                      icon: Icon(
                        autoSpeak
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        size: 19,
                        color: autoSpeak
                            ? MnemoColors.turquoise
                            : MnemoColors.textSecondary,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: onOpenSettings,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: MnemoColors.glassBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.vpn_key_rounded,
                              size: 13,
                              color: readyKeys > 0
                                  ? MnemoColors.emerald
                                  : MnemoColors.amber,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$readyKeys/$totalKeys',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                child: Stack(
                  key: coordinator.workspaceStackKey,
                  children: [
                    Container(
                      key: coordinator.panelKeys[activeTab],
                      child: GlassPanel(
                        isAiActive: coordinator.activity.isBusy &&
                            coordinator.activity.activePanel == activeTab,
                        borderRadius: 16,
                        child: _buildActivePage(activeTab),
                      ),
                    ),
                    AgentPointerOverlay(
                      visible: working,
                      targetOffset: working
                          ? coordinator.pointerScreenOffset
                          : Offset(
                              MediaQuery.sizeOf(context).width * 0.68,
                              MediaQuery.sizeOf(context).height * 0.52,
                            ),
                      label: working
                          ? coordinator.activity.pointerLabel ?? 'Mnemo'
                          : 'Mnemo',
                      accentColor: coordinator.pointerAccentColor,
                    ),
                  ],
                ),
              ),
            ),
            _buildBottomNav(context, activeTab),
          ],
        );
      },
    );
  }

  Widget _buildActivePage(PanelId tab) {
    return switch (tab) {
      PanelId.chat => ChatPanelView(
          chatVm: coordinator.chatVm,
          keyPool: coordinator.keyPool,
          voiceInput: coordinator.voiceInput,
          voiceOutput: coordinator.voiceOutput,
          onSend: coordinator.askMnemo,
          onStop: coordinator.stopGeneration,
          onOpenSettings: onOpenSettings,
        ),
      PanelId.whiteboard => WhiteboardPanelView(
          viewModel: coordinator.whiteboardVm,
          canvasKey: coordinator.whiteboardCanvasKey,
        ),
      PanelId.notes => NotesPanelView(viewModel: coordinator.notesVm),
      PanelId.flashcards =>
        FlashcardsPanelView(viewModel: coordinator.flashcardsVm),
    };
  }

  Widget _buildBottomNav(BuildContext context, PanelId activeTab) {
    final badges = coordinator.mobileUnreadBadges;
    return NavigationBarTheme(
      data: NavigationBarThemeData(
        backgroundColor: MnemoColors.windowHeaderBg,
        indicatorColor: MnemoColors.turquoise.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? MnemoColors.turquoise : MnemoColors.textSecondary,
          );
        }),
      ),
      child: NavigationBar(
        height: 64,
        selectedIndex: activeTab.index,
        onDestinationSelected: (idx) =>
            coordinator.setMobileTab(PanelId.values[idx]),
        destinations: [
          _dest(Icons.chat_bubble_outline_rounded, 'Chat',
              badges.contains(PanelId.chat)),
          _dest(Icons.gesture_rounded, 'Board',
              badges.contains(PanelId.whiteboard)),
          _dest(Icons.description_outlined, 'Notes',
              badges.contains(PanelId.notes)),
          _dest(Icons.style_outlined, 'Cards',
              badges.contains(PanelId.flashcards)),
        ],
      ),
    );
  }

  NavigationDestination _dest(IconData icon, String label, bool hasBadge) {
    return NavigationDestination(
      icon: Badge(
        isLabelVisible: hasBadge,
        backgroundColor: MnemoColors.turquoise,
        child: Icon(icon),
      ),
      label: label,
    );
  }
}
