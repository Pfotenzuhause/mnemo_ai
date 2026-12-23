import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../domain/models/whiteboard_element.dart';
import '../../../core/theme/mnemo_theme.dart';
import '../view_models/whiteboard_view_model.dart';

class WhiteboardPanelView extends StatelessWidget {
  const WhiteboardPanelView({
    super.key,
    required this.viewModel,
    required this.canvasKey,
  });

  final WhiteboardViewModel viewModel;
  final GlobalKey canvasKey;

  static const _palette = [
    MnemoColors.cyan,
    MnemoColors.turquoise,
    MnemoColors.purple,
    MnemoColors.amber,
    MnemoColors.emerald,
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final isPanMode = viewModel.activeTool == WhiteboardTool.panSelect;

        return Column(
          children: [
            _buildToolbar(context),
            Expanded(
              child: ClipRect(
                child: Container(
                  key: canvasKey,
                  color: const Color(0x66070914),
                  child: Stack(
                    children: [
                      InteractiveViewer(
                        transformationController: viewModel.transformController,
                        panEnabled: isPanMode,
                        scaleEnabled: isPanMode,
                        minScale: 0.35,
                        maxScale: 3.0,
                        boundaryMargin: const EdgeInsets.all(1400),
                        constrained: false,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: viewModel.activeTool == WhiteboardTool.text
                              ? (details) => _promptAddText(
                                    context,
                                    details.localPosition,
                                  )
                              : null,
                          onPanStart: isPanMode
                              ? null
                              : (details) => viewModel.startManualDraw(
                                    details.localPosition,
                                  ),
                          onPanUpdate: isPanMode
                              ? null
                              : (details) => viewModel.updateManualDraw(
                                    details.localPosition,
                                  ),
                          onPanEnd: isPanMode
                              ? null
                              : (_) => viewModel.endManualDraw(),
                          child: SizedBox(
                            width: 1800,
                            height: 1200,
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _WhiteboardPainter(
                                  elements: viewModel.elements,
                                  revealFor: viewModel.revealFor,
                                  highlightedId: viewModel.highlightedElementId,
                                  activeTool: viewModel.activeTool,
                                  activeColor: viewModel.activeColor,
                                  activeStroke: viewModel.activeStroke,
                                  dragStart: viewModel.dragStart,
                                  dragCurrent: viewModel.dragCurrent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (viewModel.elements.isEmpty)
                        const IgnorePointer(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.draw_outlined,
                                  size: 38,
                                  color: MnemoColors.textMuted,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Infinite Live Whiteboard',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: MnemoColors.textSecondary,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Mnemo draws diagrams here in real time. Pan, zoom, or sketch anytime.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: MnemoColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: _buildZoomControls(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildToolbar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0x55070D28),
        border: Border(
          bottom: BorderSide(color: MnemoColors.glassBorder.withValues(alpha: 0.5)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _toolBtn(WhiteboardTool.panSelect, Icons.pan_tool_alt_rounded),
            _toolBtn(WhiteboardTool.pen, Icons.brush_rounded),
            _toolBtn(WhiteboardTool.rect, Icons.crop_square_rounded),
            _toolBtn(WhiteboardTool.arrow, Icons.arrow_right_alt_rounded),
            _toolBtn(WhiteboardTool.text, Icons.title_rounded),
            const SizedBox(width: 8),
            Container(width: 1, height: 20, color: MnemoColors.glassBorder),
            const SizedBox(width: 8),
            for (final color in _palette)
              Padding(
                padding: const EdgeInsets.only(right: 5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => viewModel.setColor(color),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        // ignore: deprecated_member_use
                        color: viewModel.activeColor.value == color.value
                            ? Colors.white
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Undo',
              onPressed: viewModel.elements.isEmpty ? null : viewModel.undo,
              icon: const Icon(Icons.undo_rounded, size: 18),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              tooltip: 'Clear canvas',
              onPressed: viewModel.elements.isEmpty ? null : viewModel.clear,
              icon: const Icon(Icons.layers_clear_outlined, size: 18),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolBtn(WhiteboardTool tool, IconData icon) {
    final selected = viewModel.activeTool == tool;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Tooltip(
        message: tool.label,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => viewModel.setTool(tool),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: selected
                  ? MnemoColors.cyan.withValues(alpha: 0.2)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? MnemoColors.cyan.withValues(alpha: 0.7)
                    : Colors.transparent,
              ),
            ),
            child: Icon(
              icon,
              size: 17,
              color: selected ? MnemoColors.cyan : MnemoColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildZoomControls() {
    final pct = (viewModel.currentZoom * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xCC0D1638),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MnemoColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Zoom out',
            onPressed: () => viewModel.zoomBy(0.85),
            icon: const Icon(Icons.remove, size: 16),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
          Text(
            '$pct%',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: MnemoColors.textPrimary,
            ),
          ),
          IconButton(
            tooltip: 'Zoom in',
            onPressed: () => viewModel.zoomBy(1.18),
            icon: const Icon(Icons.add, size: 16),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
          IconButton(
            tooltip: 'Reset view',
            onPressed: viewModel.resetView,
            icon: const Icon(Icons.center_focus_strong_rounded, size: 15),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        ],
      ),
    );
  }

  Future<void> _promptAddText(BuildContext context, Offset point) async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MnemoColors.midnightBlue,
        title: const Text('Add Whiteboard Label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Formula or annotation...'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Place'),
          ),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      viewModel.addManualText(point, result);
    }
  }
}

class _WhiteboardPainter extends CustomPainter {
  _WhiteboardPainter({
    required this.elements,
    required this.revealFor,
    required this.highlightedId,
    required this.activeTool,
    required this.activeColor,
    required this.activeStroke,
    required this.dragStart,
    required this.dragCurrent,
  });

  final List<WhiteboardElement> elements;
  final double Function(String id) revealFor;
  final String? highlightedId;
  final WhiteboardTool activeTool;
  final Color activeColor;
  final List<Offset> activeStroke;
  final Offset? dragStart;
  final Offset? dragCurrent;

  @override
  void paint(Canvas canvas, Size size) {
    _paintDotGrid(canvas, size);

    for (final element in elements) {
      final reveal = revealFor(element.id).clamp(0.0, 1.0);
      final isHighlighted = element.id == highlightedId;
      _paintElement(canvas, element, reveal, isHighlighted);
    }

    // In-progress manual stroke preview
    if (activeTool == WhiteboardTool.pen && activeStroke.length >= 2) {
      final path = Path()..moveTo(activeStroke.first.dx, activeStroke.first.dy);
      for (var i = 1; i < activeStroke.length; i++) {
        path.lineTo(activeStroke[i].dx, activeStroke[i].dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = activeColor
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    } else if (dragStart != null && dragCurrent != null) {
      if (activeTool == WhiteboardTool.rect) {
        final rect = Rect.fromPoints(dragStart!, dragCurrent!);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(12)),
          Paint()
            ..color = activeColor.withValues(alpha: 0.7)
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke,
        );
      } else if (activeTool == WhiteboardTool.arrow) {
        _drawArrow(canvas, dragStart!, dragCurrent!, activeColor, '', 1.0);
      }
    }
  }

  void _paintDotGrid(Canvas canvas, Size size) {
    const spacing = 32.0;
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1.5;

    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
  }

  void _paintElement(
    Canvas canvas,
    WhiteboardElement e,
    double reveal,
    bool isHighlighted,
  ) {
    final color = e.color;
    if (isHighlighted) {
      final glowRect = e.bounds.inflate(8);
      canvas.drawRRect(
        RRect.fromRectAndRadius(glowRect, const Radius.circular(18)),
        Paint()
          ..color = color.withValues(alpha: 0.24)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }

    switch (e.type) {
      case WhiteboardElementType.roundedRect:
      case WhiteboardElementType.formulaBox:
      case WhiteboardElementType.callout:
        final rect = Rect.fromLTWH(e.x, e.y, e.width, e.height);
        final scaled = Rect.lerp(
          Rect.fromCenter(center: rect.center, width: 12, height: 12),
          rect,
          reveal,
        )!;
        final rrect = RRect.fromRectAndRadius(
          scaled,
          Radius.circular(e.type == WhiteboardElementType.formulaBox ? 8 : 14),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = color.withValues(
              alpha: e.type == WhiteboardElementType.formulaBox ? 0.18 : 0.12,
            ),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = color.withValues(alpha: 0.9 * reveal)
            ..style = PaintingStyle.stroke
            ..strokeWidth = e.type == WhiteboardElementType.formulaBox ? 2.0 : 1.6,
        );
        if (reveal > 0.35 && e.label.isNotEmpty) {
          _drawCenteredText(
            canvas,
            e.label,
            rect.deflate(10),
            color: MnemoColors.textPrimary,
            isMono: e.type == WhiteboardElementType.formulaBox,
          );
        }
      case WhiteboardElementType.sun:
        final center = Offset(e.x + e.width / 2, e.y + e.height / 2);
        final r = (math.min(e.width, e.height) * 0.28) * reveal;
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
        for (var i = 0; i < 8; i++) {
          final angle = i * math.pi / 4;
          final inner = Offset(
            center.dx + math.cos(angle) * (r + 5),
            center.dy + math.sin(angle) * (r + 5),
          );
          final outer = Offset(
            center.dx + math.cos(angle) * (r + 14 * reveal),
            center.dy + math.sin(angle) * (r + 14 * reveal),
          );
          canvas.drawLine(
            inner,
            outer,
            Paint()
              ..color = color
              ..strokeWidth = 2.2
              ..strokeCap = StrokeCap.round,
          );
        }
        if (reveal > 0.5 && e.label.isNotEmpty) {
          _drawCenteredText(
            canvas,
            e.label,
            Rect.fromLTWH(e.x, e.y + e.height * 0.72, e.width, 28),
            color: MnemoColors.textPrimary,
          );
        }
      case WhiteboardElementType.circle:
        final center = Offset(e.x + e.width / 2, e.y + e.height / 2);
        final rx = (e.width / 2) * reveal;
        final ry = (e.height / 2) * reveal;
        final oval = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);
        canvas.drawOval(oval, Paint()..color = color.withValues(alpha: 0.13));
        canvas.drawOval(
          oval,
          Paint()
            ..color = color.withValues(alpha: 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.7,
        );
        if (reveal > 0.4 && e.label.isNotEmpty) {
          _drawCenteredText(
            canvas,
            e.label,
            Rect.fromLTWH(e.x, e.y, e.width, e.height).deflate(12),
            color: MnemoColors.textPrimary,
          );
        }
      case WhiteboardElementType.diamond:
        final cx = e.x + e.width / 2;
        final cy = e.y + e.height / 2;
        final hw = (e.width / 2) * reveal;
        final hh = (e.height / 2) * reveal;
        final path = Path()
          ..moveTo(cx, cy - hh)
          ..lineTo(cx + hw, cy)
          ..lineTo(cx, cy + hh)
          ..lineTo(cx - hw, cy)
          ..close();
        canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.13));
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.7,
        );
        if (reveal > 0.4 && e.label.isNotEmpty) {
          _drawCenteredText(
            canvas,
            e.label,
            Rect.fromLTWH(e.x, e.y, e.width, e.height).deflate(18),
            color: MnemoColors.textPrimary,
          );
        }
      case WhiteboardElementType.arrow:
        final start = Offset(e.x, e.y);
        final end = Offset.lerp(start, Offset(e.endX, e.endY), reveal)!;
        _drawArrow(canvas, start, end, color, e.label, reveal);
      case WhiteboardElementType.line:
        final start = Offset(e.x, e.y);
        final end = Offset.lerp(start, Offset(e.endX, e.endY), reveal)!;
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = color
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
        if (reveal > 0.65 && e.label.trim().isNotEmpty) {
          final mid = Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2 - 14);
          final tp = TextPainter(
            text: TextSpan(
              text: e.label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: MnemoColors.textPrimary,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 160);
          tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
        }
      case WhiteboardElementType.text:
        if (e.label.isNotEmpty) {
          final painter = TextPainter(
            text: TextSpan(
              text: e.label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color.withValues(alpha: reveal),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 320);
          painter.paint(canvas, Offset(e.x, e.y));
        }
      case WhiteboardElementType.freehand:
        if (e.points.length >= 2) {
          final path = Path()..moveTo(e.points.first.dx, e.points.first.dy);
          for (var i = 1; i < e.points.length; i++) {
            path.lineTo(e.points[i].dx, e.points[i].dy);
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..strokeWidth = 2.5
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..style = PaintingStyle.stroke,
          );
        }
    }
  }

  void _drawArrow(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color,
    String label,
    double reveal,
  ) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.92)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(start, end, paint);

    final angle = math.atan2(end.dy - start.dy, end.dx - start.dx);
    const headLen = 11.0;
    final p1 = Offset(
      end.dx - headLen * math.cos(angle - math.pi / 6),
      end.dy - headLen * math.sin(angle - math.pi / 6),
    );
    final p2 = Offset(
      end.dx - headLen * math.cos(angle + math.pi / 6),
      end.dy - headLen * math.sin(angle + math.pi / 6),
    );
    final head = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(head, Paint()..color = color);

    if (reveal > 0.65 && label.trim().isNotEmpty) {
      final mid = Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2 - 14);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: MnemoColors.textPrimary,
            backgroundColor: Color(0xCC091029),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 160);
      tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
    }
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Rect bounds, {
    required Color color,
    bool isMono = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          fontFamily: isMono ? 'Consolas' : null,
          color: color,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 4,
      ellipsis: '…',
    )..layout(maxWidth: bounds.width.clamp(40.0, 340.0));

    final offset = Offset(
      bounds.center.dx - tp.width / 2,
      bounds.center.dy - tp.height / 2,
    );
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _WhiteboardPainter oldDelegate) => true;
}
