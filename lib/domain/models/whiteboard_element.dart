import 'dart:ui';

/// Supported vector primitives on Mnemo AI's infinite whiteboard.
enum WhiteboardElementType {
  roundedRect,
  circle,
  sun,
  diamond,
  formulaBox,
  callout,
  arrow,
  line,
  text,
  freehand;

  static WhiteboardElementType fromWire(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'circle' || 'ellipse' || 'node' => WhiteboardElementType.circle,
      'sun' || 'star' => WhiteboardElementType.sun,
      'diamond' || 'decision' => WhiteboardElementType.diamond,
      'formula' || 'formula_box' || 'equation' => WhiteboardElementType.formulaBox,
      'callout' || 'note' => WhiteboardElementType.callout,
      'arrow' || 'connector' => WhiteboardElementType.arrow,
      'line' || 'ray' || 'stem' => WhiteboardElementType.line,
      'text' || 'label' => WhiteboardElementType.text,
      'freehand' || 'pen' => WhiteboardElementType.freehand,
      _ => WhiteboardElementType.roundedRect,
    };
  }
}

/// Immutable vector element drawn on the interactive whiteboard canvas.
class WhiteboardElement {
  const WhiteboardElement({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    this.width = 160,
    this.height = 76,
    this.endX = 0,
    this.endY = 0,
    this.points = const [],
    this.label = '',
    this.colorValue = 0xFF22D3EE,
    this.fontSize = 14,
    this.createdByAi = true,
    required this.createdAt,
  });

  final String id;
  final WhiteboardElementType type;
  final double x;
  final double y;
  final double width;
  final double height;
  final double endX;
  final double endY;
  final List<Offset> points;
  final String label;
  final int colorValue;
  final double fontSize;
  final bool createdByAi;
  final DateTime createdAt;

  Color get color => Color(colorValue);

  Offset get center {
    if (type == WhiteboardElementType.arrow ||
        type == WhiteboardElementType.line) {
      return Offset((x + endX) / 2, (y + endY) / 2);
    }
    if (type == WhiteboardElementType.freehand && points.isNotEmpty) {
      return points[points.length ~/ 2];
    }
    if (type == WhiteboardElementType.text) {
      return Offset(x + 60, y + 14);
    }
    return Offset(x + width / 2, y + height / 2);
  }

  Rect get bounds {
    if (type == WhiteboardElementType.arrow ||
        type == WhiteboardElementType.line) {
      return Rect.fromPoints(Offset(x, y), Offset(endX, endY)).inflate(18);
    }
    if (type == WhiteboardElementType.freehand && points.isNotEmpty) {
      var minX = points.first.dx;
      var maxX = points.first.dx;
      var minY = points.first.dy;
      var maxY = points.first.dy;
      for (final p in points) {
        if (p.dx < minX) minX = p.dx;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dy > maxY) maxY = p.dy;
      }
      return Rect.fromLTRB(minX, minY, maxX, maxY).inflate(12);
    }
    if (type == WhiteboardElementType.text) {
      return Rect.fromLTWH(x, y, width > 0 ? width : 200, 36);
    }
    return Rect.fromLTWH(x, y, width, height);
  }

  WhiteboardElement copyWith({
    String? id,
    WhiteboardElementType? type,
    double? x,
    double? y,
    double? width,
    double? height,
    double? endX,
    double? endY,
    List<Offset>? points,
    String? label,
    int? colorValue,
    double? fontSize,
    bool? createdByAi,
    DateTime? createdAt,
  }) {
    return WhiteboardElement(
      id: id ?? this.id,
      type: type ?? this.type,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      endX: endX ?? this.endX,
      endY: endY ?? this.endY,
      points: points ?? this.points,
      label: label ?? this.label,
      colorValue: colorValue ?? this.colorValue,
      fontSize: fontSize ?? this.fontSize,
      createdByAi: createdByAi ?? this.createdByAi,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  static int parseColorHex(String? raw, {int fallback = 0xFF22D3EE}) {
    if (raw == null || raw.trim().isEmpty) return fallback;
    final clean = raw.trim().toLowerCase();
    switch (clean) {
      case 'cyan':
        return 0xFF22D3EE;
      case 'turquoise' || 'teal':
        return 0xFF2DD4BF;
      case 'purple' || 'violet':
        return 0xFFA855F7;
      case 'blue':
        return 0xFF60A5FA;
      case 'amber' || 'gold':
        return 0xFFFBBF24;
      case 'pink' || 'magenta':
        return 0xFFF472B6;
      case 'green' || 'emerald':
        return 0xFF34D399;
    }
    final hex = clean.replaceFirst('#', '');
    if (hex.length == 6) {
      final parsed = int.tryParse('FF$hex', radix: 16);
      if (parsed != null) return parsed;
    } else if (hex.length == 8) {
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) return parsed;
    }
    return fallback;
  }

  factory WhiteboardElement.fromJson(Map<String, dynamic> json) {
    final rawPoints = (json['points'] as List<dynamic>?) ?? const [];
    return WhiteboardElement(
      id: json['id'] as String? ?? '',
      type: WhiteboardElementType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => WhiteboardElementType.roundedRect,
      ),
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      width: (json['width'] as num?)?.toDouble() ?? 160,
      height: (json['height'] as num?)?.toDouble() ?? 76,
      endX: (json['endX'] as num?)?.toDouble() ?? 0,
      endY: (json['endY'] as num?)?.toDouble() ?? 0,
      points: rawPoints
          .whereType<Map<String, dynamic>>()
          .map(
            (p) => Offset(
              (p['dx'] as num?)?.toDouble() ?? 0,
              (p['dy'] as num?)?.toDouble() ?? 0,
            ),
          )
          .toList(),
      label: json['label'] as String? ?? '',
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF22D3EE,
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 14,
      createdByAi: json['createdByAi'] as bool? ?? true,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'endX': endX,
      'endY': endY,
      'points': points.map((p) => {'dx': p.dx, 'dy': p.dy}).toList(),
      'label': label,
      'colorValue': colorValue,
      'fontSize': fontSize,
      'createdByAi': createdByAi,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
