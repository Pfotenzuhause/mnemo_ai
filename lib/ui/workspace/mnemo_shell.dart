import 'package:flutter/material.dart';

import '../../data/services/gemini_client.dart';
import '../core/widgets/ambient_background.dart';
import '../features/settings/views/settings_dialog.dart';
import 'desktop_workspace_view.dart';
import 'mobile_workspace_view.dart';
import 'workspace_coordinator.dart';

/// Adaptive root workspace switching between Windows desktop floating panels
/// and Android mobile-first navigation based on available window width.
class MnemoShell extends StatelessWidget {
  const MnemoShell({
    super.key,
    required this.coordinator,
    required this.geminiClient,
  });

  static const double desktopBreakpoint = 900.0;

  final WorkspaceCoordinator coordinator;
  final GeminiClient geminiClient;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AmbientBackground(
        child: ListenableBuilder(
          listenable: coordinator,
          builder: (context, _) {
            if (!coordinator.initialized) {
              return const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Initializing Mnemo AI Workspace...'),
                  ],
                ),
              );
            }

            void openSettings() {
              SettingsDialog.show(
                context,
                keyPool: coordinator.keyPool,
                geminiClient: geminiClient,
              );
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= desktopBreakpoint) {
                  return DesktopWorkspaceView(
                    coordinator: coordinator,
                    onOpenSettings: openSettings,
                  );
                }
                return MobileWorkspaceView(
                  coordinator: coordinator,
                  onOpenSettings: openSettings,
                );
              },
            );
          },
        ),
      ),
    );
  }
}
