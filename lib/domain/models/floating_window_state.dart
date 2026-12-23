import 'panel_id.dart';

/// Geometry & z-order state for one floating desktop window panel.
class FloatingWindowState {
  const FloatingWindowState({
    required this.panelId,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.zIndex,
    this.isMinimized = false,
    this.isMaximized = false,
  });

  final PanelId panelId;
  final double x;
  final double y;
  final double width;
  final double height;
  final int zIndex;
  final bool isMinimized;
  final bool isMaximized;

  FloatingWindowState copyWith({
    PanelId? panelId,
    double? x,
    double? y,
    double? width,
    double? height,
    int? zIndex,
    bool? isMinimized,
    bool? isMaximized,
  }) {
    return FloatingWindowState(
      panelId: panelId ?? this.panelId,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      zIndex: zIndex ?? this.zIndex,
      isMinimized: isMinimized ?? this.isMinimized,
      isMaximized: isMaximized ?? this.isMaximized,
    );
  }

  factory FloatingWindowState.fromJson(Map<String, dynamic> json) {
    return FloatingWindowState(
      panelId: PanelId.values.firstWhere(
        (p) => p.name == json['panelId'],
        orElse: () => PanelId.chat,
      ),
      x: (json['x'] as num?)?.toDouble() ?? 20,
      y: (json['y'] as num?)?.toDouble() ?? 20,
      width: (json['width'] as num?)?.toDouble() ?? 420,
      height: (json['height'] as num?)?.toDouble() ?? 420,
      zIndex: (json['zIndex'] as num?)?.toInt() ?? 1,
      isMinimized: json['isMinimized'] as bool? ?? false,
      isMaximized: json['isMaximized'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'panelId': panelId.name,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'zIndex': zIndex,
      'isMinimized': isMinimized,
      'isMaximized': isMaximized,
    };
  }
}
