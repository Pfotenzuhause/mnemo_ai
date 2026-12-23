import 'package:flutter/material.dart';

import '../theme/mnemo_theme.dart';

/// Clean, sharp dark window container with 1px hairline border.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.isAiActive = false,
    this.borderRadius = 16,
    this.accentColor = MnemoColors.electricBlue,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final bool isAiActive;
  final double borderRadius;
  final Color accentColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: padding,
      decoration: BoxDecoration(
        color: MnemoColors.windowBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: isAiActive
              ? accentColor.withValues(alpha: 0.75)
              : MnemoColors.glassBorder,
          width: isAiActive ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.38),
            blurRadius: 28,
            blurStyle: BlurStyle.outer,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        child: child,
      ),
    );
  }
}
