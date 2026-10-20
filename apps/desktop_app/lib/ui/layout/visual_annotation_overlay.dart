import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

/// Escopo herdado que propaga o modo de anotação visual e o [VisualInspectorService]
/// através de toda a hierarquia de nós JSON-to-Widget.
class VisualAnnotationScope extends InheritedWidget {
  final bool showAnnotations;
  final VisualInspectorService? inspector;

  const VisualAnnotationScope({
    super.key,
    required this.showAnnotations,
    this.inspector,
    required super.child,
  });

  static VisualAnnotationScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<VisualAnnotationScope>();
  }

  static bool isAnnotating(BuildContext context) {
    return maybeOf(context)?.showAnnotations ?? false;
  }

  static VisualInspectorService? inspectorOf(BuildContext context) {
    return maybeOf(context)?.inspector;
  }

  @override
  bool updateShouldNotify(VisualAnnotationScope oldWidget) {
    return showAnnotations != oldWidget.showAnnotations ||
        inspector != oldWidget.inspector;
  }
}

/// Widget que envolve nós folha de layout em um [RepaintBoundary],
/// mede dimensões e posições reais via [RenderBox] para alimentar a telemetria
/// do [VisualInspectorService], e projeta caixas delimitadoras e badges visuais
/// `[#view_id | LxA]` quando as anotações visuais estão ativas.
class InspectablePanelBoundary extends StatefulWidget {
  final LayoutNode node;
  final Widget child;
  final VisualInspectorService? inspector;
  final bool showAnnotations;

  const InspectablePanelBoundary({
    super.key,
    required this.node,
    required this.child,
    this.inspector,
    this.showAnnotations = false,
  });

  @override
  State<InspectablePanelBoundary> createState() =>
      _InspectablePanelBoundaryState();
}

class _InspectablePanelBoundaryState extends State<InspectablePanelBoundary> {
  final GlobalKey _boundaryKey = GlobalKey();
  Size? _currentSize;

  @override
  void initState() {
    super.initState();
    _measureAndReportTelemetry();
  }

  @override
  void didUpdateWidget(covariant InspectablePanelBoundary oldWidget) {
    super.didUpdateWidget(oldWidget);
    _measureAndReportTelemetry();
  }

  @override
  void dispose() {
    widget.inspector?.unregisterPanel(widget.node.id);
    super.dispose();
  }

  void _measureAndReportTelemetry() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final renderBox =
          _boundaryKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox != null && renderBox.hasSize) {
        final size = renderBox.size;
        final position = renderBox.localToGlobal(Offset.zero);

        final hasTextOverflow = size.width < 180.0 ||
            size.height < 120.0 ||
            widget.node.props['text_overflow'] == true ||
            widget.node.props['has_text_overflow'] == true;

        final telemetry = PanelTelemetry(
          viewId: widget.node.id,
          primitiveType: widget.node.type,
          x: position.dx,
          y: position.dy,
          width: size.width,
          height: size.height,
          hasTextOverflow: hasTextOverflow,
        );

        widget.inspector?.registerPanel(telemetry);

        if (_currentSize != size) {
          setState(() {
            _currentSize = size;
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final panelContent = RepaintBoundary(
      key: Key('repaint_boundary_${widget.node.id}'),
      child: widget.child,
    );

    if (!widget.showAnnotations) {
      return Container(
        key: _boundaryKey,
        child: panelContent,
      );
    }

    final width = _currentSize?.width ?? 0.0;
    final height = _currentSize?.height ?? 0.0;

    final isSqueezed = width < 180.0 || height < 180.0;
    final hasOverflow = widget.node.props['text_overflow'] == true ||
        widget.node.props['has_text_overflow'] == true ||
        width < 180.0 ||
        height < 120.0;

    final isWarning = isSqueezed || hasOverflow;
    final highlightColor =
        isWarning ? const Color(0xFFFF5252) : const Color(0xFF00E5FF);
    final badgeLabel =
        '[#${widget.node.id} | ${width.round()}x${height.round()}]';

    return Container(
      key: _boundaryKey,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          panelContent,
          // Borda de anotação
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: highlightColor,
                    width: 2.0,
                  ),
                ),
              ),
            ),
          ),
          // Badge visual [#view_id | LxA]
          Positioned(
            top: 4.0,
            left: 4.0,
            child: IgnorePointer(
              child: Container(
                key: Key('annotation_badge_${widget.node.id}'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 6.0,
                  vertical: 3.0,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xEE121316),
                  borderRadius: BorderRadius.circular(4.0),
                  border: Border.all(
                    color: highlightColor,
                    width: 1.0,
                  ),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    color: highlightColor,
                    fontSize: 10.0,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
