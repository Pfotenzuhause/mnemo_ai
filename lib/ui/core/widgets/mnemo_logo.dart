import 'package:flutter/material.dart';

import '../theme/mnemo_theme.dart';

/// Clean, crisp MNEMo wordmark without particle clutter.
class MnemoLogo extends StatelessWidget {
  const MnemoLogo({
    super.key,
    this.fontSize = 19,
    this.showParticleRing = false,
  });

  final double fontSize;
  final bool showParticleRing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: fontSize * 1.25,
          height: fontSize * 1.25,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            gradient: MnemoColors.brandGradient,
          ),
          alignment: Alignment.center,
          child: Text(
            'M',
            style: TextStyle(
              fontSize: fontSize * 0.72,
              fontWeight: FontWeight.w900,
              color: MnemoColors.deepNavy,
              height: 1.0,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Mnemo',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: MnemoColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
