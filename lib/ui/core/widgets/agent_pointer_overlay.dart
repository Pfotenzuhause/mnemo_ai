import 'package:flutter/material.dart';

import '../theme/mnemo_theme.dart';

/// Live animated Mnemo AI cursor with a large gradient arrow and name pill.
class AgentPointerOverlay extends StatefulWidget {
  const AgentPointerOverlay({
    super.key,
    required this.visible,
    required this.targetOffset,
    required this.label,
    required this.accentColor,
  });

  /// True while Mnemo is working; when false the cursor rests without ripple.
  final bool visible;
  final Offset targetOffset;
  final String label;
  final Color accentColor;

  @override
  State<AgentPointerOverlay> createState() => _AgentPointerOverlayState();
}

class _AgentPointerOverlayState extends State<AgentPointerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rippleCtrl;

  @override
  void initState() {
    super.initState();
    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _rippleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // AnimatedPositioned must be the direct child of the workspace Stack,
    // otherwise the cursor position is ignored.
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      left: widget.targetOffset.dx,
      top: widget.targetOffset.dy,
      child: IgnorePointer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
              SizedBox(
                width: 34,
                height: 34,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedBuilder(
                      animation: _rippleCtrl,
                      builder: (context, _) {
                        if (!widget.visible) return const SizedBox.shrink();
                        final t = _rippleCtrl.value;
                        final d = 14 + 34 * t;
                        return Positioned(
                          left: -d / 2,
                          top: -d / 2,
                          child: Container(
                          width: d,
                          height: d,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: MnemoColors.turquoise
                                  .withValues(alpha: (1 - t) * 0.65),
                              width: 2,
                            ),
                          ),
                          ),
                        );
                      },
                    ),
                    const CustomPaint(
                      size: Size(34, 34),
                      painter: _CursorArrowPainter(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: MnemoColors.brandGradient,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: widget.accentColor.withValues(alpha: 0.7),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: Text(
                    widget.label.isEmpty ? 'Mnemo' : widget.label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CursorArrowPainter extends CustomPainter {
  const _CursorArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Tip sits at (0, 0), exactly on the target point.
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(8, 31)
      ..lineTo(16, 21)
      ..lineTo(29, 18)
      ..close();

    canvas.drawShadow(path, Colors.black, 6, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = MnemoColors.brandGradient.createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
