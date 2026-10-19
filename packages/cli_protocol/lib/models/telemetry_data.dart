class PanelTelemetry {
  final String viewId;
  final String primitiveType;
  final double x;
  final double y;
  final double width;
  final double height;
  final bool hasTextOverflow;

  const PanelTelemetry({
    required this.viewId,
    required this.primitiveType,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.hasTextOverflow = false,
  });

  bool get isSqueezed => width < 180.0 || height < 180.0;

  String get badgeLabel => '[#$viewId | ${width.round()}x${height.round()}]';

  Map<String, dynamic> toJson() => {
        'view_id': viewId,
        'primitive_type': primitiveType,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'is_squeezed': isSqueezed,
        'has_text_overflow': hasTextOverflow,
        'badge_label': badgeLabel,
      };

  factory PanelTelemetry.fromJson(Map<String, dynamic> json) {
    return PanelTelemetry(
      viewId: (json['view_id'] ?? json['viewId'] ?? '') as String,
      primitiveType:
          (json['primitive_type'] ?? json['primitiveType'] ?? '') as String,
      x: ((json['x'] ?? 0) as num).toDouble(),
      y: ((json['y'] ?? 0) as num).toDouble(),
      width: ((json['width'] ?? 0) as num).toDouble(),
      height: ((json['height'] ?? 0) as num).toDouble(),
      hasTextOverflow: (json['has_text_overflow'] ??
          json['hasTextOverflow'] ??
          false) as bool,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PanelTelemetry &&
          runtimeType == other.runtimeType &&
          viewId == other.viewId &&
          primitiveType == other.primitiveType &&
          x == other.x &&
          y == other.y &&
          width == other.width &&
          height == other.height &&
          hasTextOverflow == other.hasTextOverflow;

  @override
  int get hashCode => Object.hash(
        viewId,
        primitiveType,
        x,
        y,
        width,
        height,
        hasTextOverflow,
      );
}

class TelemetryReport {
  final double viewportWidth;
  final double viewportHeight;
  final bool annotated;
  final String? screenshotPath;
  final List<PanelTelemetry> panels;
  final List<String> squeezedPanels;
  final List<String> textOverflows;
  final List<String> uiWarnings;

  const TelemetryReport({
    required this.viewportWidth,
    required this.viewportHeight,
    this.annotated = false,
    this.screenshotPath,
    this.panels = const [],
    this.squeezedPanels = const [],
    this.textOverflows = const [],
    this.uiWarnings = const [],
  });

  Map<String, dynamic> toJson() => {
        'viewport_width': viewportWidth,
        'viewport_height': viewportHeight,
        'annotated': annotated,
        if (screenshotPath != null) 'screenshot_path': screenshotPath,
        'panels': panels.map((p) => p.toJson()).toList(),
        'squeezed_panels': squeezedPanels,
        'text_overflows': textOverflows,
        'ui_warnings': uiWarnings,
      };

  factory TelemetryReport.fromJson(Map<String, dynamic> json) {
    final panelsRaw = json['panels'];
    final List<PanelTelemetry> panelsList = panelsRaw is List
        ? panelsRaw
            .whereType<Map<String, dynamic>>()
            .map((p) => PanelTelemetry.fromJson(p))
            .toList()
        : const [];

    final squeezedRaw = json['squeezed_panels'] ?? json['squeezedPanels'];
    final List<String> squeezedList = squeezedRaw is List
        ? squeezedRaw.map((e) => e.toString()).toList()
        : const [];

    final overflowsRaw = json['text_overflows'] ?? json['textOverflows'];
    final List<String> overflowsList = overflowsRaw is List
        ? overflowsRaw.map((e) => e.toString()).toList()
        : const [];

    final warningsRaw = json['ui_warnings'] ?? json['uiWarnings'];
    final List<String> warningsList = warningsRaw is List
        ? warningsRaw.map((e) => e.toString()).toList()
        : const [];

    return TelemetryReport(
      viewportWidth:
          ((json['viewport_width'] ?? json['viewportWidth'] ?? 0) as num)
              .toDouble(),
      viewportHeight:
          ((json['viewport_height'] ?? json['viewportHeight'] ?? 0) as num)
              .toDouble(),
      annotated: (json['annotated'] ?? false) as bool,
      screenshotPath:
          (json['screenshot_path'] ?? json['screenshotPath']) as String?,
      panels: panelsList,
      squeezedPanels: squeezedList,
      textOverflows: overflowsList,
      uiWarnings: warningsList,
    );
  }
}
