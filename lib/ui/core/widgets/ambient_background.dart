import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../theme/mnemo_theme.dart';

/// Night-sky backdrop: a particle ring behind a giant MNEMO wordmark.
class AmbientBackground extends StatefulWidget {
  const AmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AmbientBackground> createState() => _AmbientBackgroundState();
}

class _AmbientBackgroundState extends State<AmbientBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 150),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: MnemoColors.deepNavy,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: _ParticleRingPainter(_spin)),
          ),
          const RepaintBoundary(
            child: CustomPaint(painter: _GiantWordmarkPainter()),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _ParticleRingPainter extends CustomPainter {
  _ParticleRingPainter(this.spin) : super(repaint: spin);

  final Animation<double> spin;

  static const _colors = [
    MnemoColors.turquoise,
    MnemoColors.electricBlue,
    MnemoColors.purple,
  ];

  /// (angle, radius factor) per colour, seeded so the ring never jumps.
  static final List<List<Offset>> _dots = () {
    final random = math.Random(7);
    return List.generate(
      3,
      (_) => List.generate(1100, (_) {
        final spread = (random.nextDouble() + random.nextDouble() - 1) * 0.24;
        return Offset(random.nextDouble() * math.pi * 2, 1 + spread);
      }),
    );
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.66);
    final radius = math.min(size.width * 0.34, size.height * 0.52);
    final turn = spin.value * math.pi * 2;

    for (var i = 0; i < _colors.length; i++) {
      canvas.drawPoints(
        PointMode.points,
        [
          for (final d in _dots[i])
            center +
                Offset(math.cos(d.dx + turn), math.sin(d.dx + turn)) *
                    (radius * d.dy),
        ],
        Paint()
          ..color = _colors[i].withValues(alpha: 0.6)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ParticleRingPainter old) => false;
}

/// MNEMO drawn as vector shapes, so it looks identical on every platform
/// without depending on an installed font.
class _GiantWordmarkPainter extends CustomPainter {
  const _GiantWordmarkPainter();

  static const double _gap = 7;
  static const double _totalWidth = 108 + 88 + 65 + 108 + 96 + _gap * 4;

  static Path _polygon(List<double> xy) => Path()
    ..addPolygon(
      [for (var i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1])],
      true,
    );

  static final Path _wordmark = () {
    final m = _polygon([
      0, 100, 0, 0, 36, 0, 54, 60, 72, 0, 108, 0, 108, 100, 87, 100, //
      87, 25, 64, 100, 44, 100, 21, 25, 21, 100,
    ]);
    final n = _polygon([
      0, 100, 0, 0, 33, 0, 67, 66, 67, 0, 88, 0, 88, 100, 55, 100, //
      21, 34, 21, 100,
    ]);
    final e = _polygon([
      0, 0, 65, 0, 65, 21, 24, 21, 24, 40, 64, 40, 64, 59, 24, 59, //
      24, 79, 65, 79, 65, 100, 0, 100,
    ]);
    final o = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(const Rect.fromLTRB(0, -2, 96, 102))
      ..addOval(const Rect.fromLTRB(25, 19, 71, 81));

    final word = Path()..fillType = PathFillType.evenOdd;
    var x = 0.0;
    for (final (letter, width) in [
      (m, 108.0),
      (n, 88.0),
      (e, 65.0),
      (m, 108.0),
      (o, 96.0),
    ]) {
      word.addPath(letter, Offset(x, 0));
      x += width + _gap;
    }
    return word;
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width * 0.94 / _totalWidth;
    canvas
      ..save()
      ..translate(size.width * 0.03, size.height * 0.95 - 100 * scale)
      ..scale(scale);

    canvas.drawPath(
      _wordmark,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            MnemoColors.electricBlue,
            MnemoColors.turquoise,
            MnemoColors.purple,
            MnemoColors.electricBlue,
          ],
          stops: [0.0, 0.3, 0.68, 1.0],
        ).createShader(const Rect.fromLTWH(0, 0, _totalWidth, 100))
        ..color = const Color(0xD9000000),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GiantWordmarkPainter old) => false;
}
