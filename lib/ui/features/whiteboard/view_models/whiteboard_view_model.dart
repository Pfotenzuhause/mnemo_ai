import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/repositories/lesson_persistence_repository.dart';
import '../../../../domain/models/whiteboard_element.dart';

enum WhiteboardTool {
  panSelect('Pan & Zoom'),
  pen('Freehand Pen'),
  rect('Box Node'),
  arrow('Arrow'),
  text('Text Label');

  const WhiteboardTool(this.label);

  final String label;
}

/// Manages infinite whiteboard elements, pan/zoom transform, manual drawing,
/// and real-time AI stroke reveal animations.
class WhiteboardViewModel extends ChangeNotifier {
  WhiteboardViewModel({required LessonPersistenceRepository persistence})
      : _persistence = persistence;

  final LessonPersistenceRepository _persistence;
  final Uuid _uuid = const Uuid();
  final TransformationController transformController = TransformationController();

  final List<WhiteboardElement> _elements = [];
  final Map<String, double> _revealProgress = {};
  final List<Offset> _activeStroke = [];

  WhiteboardTool _activeTool = WhiteboardTool.panSelect;
  Color _activeColor = const Color(0xFF22D3EE);
  String? _highlightedElementId;
  Timer? _highlightTimer;

  Offset? _dragStart;
  Offset? _dragCurrent;

  List<WhiteboardElement> get elements => List.unmodifiable(_elements);
  WhiteboardTool get activeTool => _activeTool;
  Color get activeColor => _activeColor;
  String? get highlightedElementId => _highlightedElementId;
  List<Offset> get activeStroke => List.unmodifiable(_activeStroke);
  Offset? get dragStart => _dragStart;
  Offset? get dragCurrent => _dragCurrent;

  double revealFor(String id) => _revealProgress[id] ?? 1.0;

  double get currentZoom => transformController.value.getMaxScaleOnAxis();

  Future<void> load() async {
    final loaded = await _persistence.loadWhiteboard();
    _elements
      ..clear()
      ..addAll(loaded);
    for (final e in _elements) {
      _revealProgress[e.id] = 1.0;
    }
    notifyListeners();
  }

  void setTool(WhiteboardTool tool) {
    _activeTool = tool;
    notifyListeners();
  }

  void setColor(Color color) {
    _activeColor = color;
    notifyListeners();
  }

  void highlightElement(String id) {
    _highlightedElementId = id;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1600), () {
      _highlightedElementId = null;
      notifyListeners();
    });
    notifyListeners();
  }

  String addAiElement(WhiteboardElement element) {
    _elements.add(element);
    _revealProgress[element.id] = 0.0;
    highlightElement(element.id);
    _animateReveal(element.id);
    _persistence.saveWhiteboard(_elements);
    notifyListeners();
    return element.id;
  }

  void _animateReveal(String id) {
    const steps = 14;
    var tick = 0;
    Timer.periodic(const Duration(milliseconds: 20), (timer) {
      tick++;
      final progress = (tick / steps).clamp(0.0, 1.0);
      _revealProgress[id] = progress;
      notifyListeners();
      if (tick >= steps) {
        timer.cancel();
      }
    });
  }

  void startManualDraw(Offset canvasPoint) {
    if (_activeTool == WhiteboardTool.panSelect) return;
    if (_activeTool == WhiteboardTool.pen) {
      _activeStroke
        ..clear()
        ..add(canvasPoint);
    } else {
      _dragStart = canvasPoint;
      _dragCurrent = canvasPoint;
    }
    notifyListeners();
  }

  void updateManualDraw(Offset canvasPoint) {
    if (_activeTool == WhiteboardTool.panSelect) return;
    if (_activeTool == WhiteboardTool.pen) {
      _activeStroke.add(canvasPoint);
    } else {
      _dragCurrent = canvasPoint;
    }
    notifyListeners();
  }

  void endManualDraw({String? textLabel}) {
    if (_activeTool == WhiteboardTool.panSelect) return;
    final now = DateTime.now();

    if (_activeTool == WhiteboardTool.pen && _activeStroke.length >= 2) {
      final element = WhiteboardElement(
        id: _uuid.v4(),
        type: WhiteboardElementType.freehand,
        x: _activeStroke.first.dx,
        y: _activeStroke.first.dy,
        points: List<Offset>.from(_activeStroke),
        // ignore: deprecated_member_use
      colorValue: _activeColor.value,
        createdByAi: false,
        createdAt: now,
      );
      _elements.add(element);
      _revealProgress[element.id] = 1.0;
    } else if (_activeTool == WhiteboardTool.rect &&
        _dragStart != null &&
        _dragCurrent != null) {
      final rect = Rect.fromPoints(_dragStart!, _dragCurrent!);
      if (rect.width > 14 && rect.height > 14) {
        final element = WhiteboardElement(
          id: _uuid.v4(),
          type: WhiteboardElementType.roundedRect,
          x: rect.left,
          y: rect.top,
          width: rect.width,
          height: rect.height,
          label: textLabel ?? 'Note',
          // ignore: deprecated_member_use
      colorValue: _activeColor.value,
          createdByAi: false,
          createdAt: now,
        );
        _elements.add(element);
        _revealProgress[element.id] = 1.0;
      }
    } else if (_activeTool == WhiteboardTool.arrow &&
        _dragStart != null &&
        _dragCurrent != null) {
      if ((_dragCurrent! - _dragStart!).distance > 14) {
        final element = WhiteboardElement(
          id: _uuid.v4(),
          type: WhiteboardElementType.arrow,
          x: _dragStart!.dx,
          y: _dragStart!.dy,
          endX: _dragCurrent!.dx,
          endY: _dragCurrent!.dy,
          // ignore: deprecated_member_use
      colorValue: _activeColor.value,
          createdByAi: false,
          createdAt: now,
        );
        _elements.add(element);
        _revealProgress[element.id] = 1.0;
      }
    }

    _activeStroke.clear();
    _dragStart = null;
    _dragCurrent = null;
    _persistence.saveWhiteboard(_elements);
    notifyListeners();
  }

  void addManualText(Offset canvasPoint, String text) {
    if (text.trim().isEmpty) return;
    final element = WhiteboardElement(
      id: _uuid.v4(),
      type: WhiteboardElementType.text,
      x: canvasPoint.dx,
      y: canvasPoint.dy,
      label: text.trim(),
      // ignore: deprecated_member_use
      colorValue: _activeColor.value,
      createdByAi: false,
      createdAt: DateTime.now(),
    );
    _elements.add(element);
    _revealProgress[element.id] = 1.0;
    _persistence.saveWhiteboard(_elements);
    notifyListeners();
  }

  void undo() {
    if (_elements.isEmpty) return;
    final removed = _elements.removeLast();
    _revealProgress.remove(removed.id);
    _persistence.saveWhiteboard(_elements);
    notifyListeners();
  }

  Future<void> clear() async {
    _elements.clear();
    _revealProgress.clear();
    notifyListeners();
    await _persistence.saveWhiteboard(_elements);
  }

  void zoomBy(double factor) {
    final currentScale = transformController.value.getMaxScaleOnAxis();
    final nextScale = (currentScale * factor).clamp(0.35, 3.0);
    final ratio = nextScale / currentScale;
    final next = transformController.value.clone()
      ..multiply(Matrix4.diagonal3Values(ratio, ratio, 1.0));
    transformController.value = next;
    notifyListeners();
  }

  void resetView() {
    transformController.value = Matrix4.identity();
    notifyListeners();
  }

  /// Projects a whiteboard canvas coordinate to local viewport coordinates.
  Offset canvasToViewport(Offset canvasPoint) {
    return MatrixUtils.transformPoint(transformController.value, canvasPoint);
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    transformController.dispose();
    super.dispose();
  }
}
