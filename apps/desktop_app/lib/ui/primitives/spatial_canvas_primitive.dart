import 'dart:async';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../layout/workspace_selection_scope.dart';
import 'svg_path_preview.dart';

/// Primitiva visual para renderização de mapas 2D interativos fractais.
///
/// Suporta camadas vetoriais SVG procedurais, pan/zoom via [InteractiveViewer],
/// pinos posicionados por coordenadas normalizadas (`meta.x`, `meta.y` de `0.0` a `1.0`),
/// drill-down fractal em sub-mapas (`drill_down_node`) com histórico de breadcrumbs
/// e sincronização reativa de seleção via [WorkspaceSelectionScope].
class SpatialCanvasPrimitive extends StatefulWidget {
  final String nodeId;
  final GraphRepository? repository;
  final String? relationFilter;
  final ValueChanged<String>? onNodeSelected;
  final TransformationController? transformationController;
  final Size canvasSize;

  const SpatialCanvasPrimitive({
    super.key,
    required this.nodeId,
    this.repository,
    this.relationFilter,
    this.onNodeSelected,
    this.transformationController,
    this.canvasSize = const Size(800, 600),
  });

  @override
  State<SpatialCanvasPrimitive> createState() => _SpatialCanvasPrimitiveState();
}

class _SpatialCanvasPrimitiveState extends State<SpatialCanvasPrimitive> {
  static const String _defaultProceduralMapPath =
      'M 80 120 L 260 70 L 520 95 L 710 180 L 680 440 L 460 520 L 190 480 L 70 310 Z';

  late List<String> _breadcrumbIds;
  String? _selectedPinTargetId;

  NodeEntity? _currentMapNode;
  Map<String, NodeEntity> _nodesById = const {};
  List<EdgeEntity> _mapEdges = const [];

  StreamSubscription<List<NodeEntity>>? _nodesSubscription;
  TransformationController? _internalTransformController;

  TransformationController get _effectiveTransformController =>
      widget.transformationController ??
      (_internalTransformController ??= TransformationController());

  String get _currentMapNodeId => _breadcrumbIds.last;

  @override
  void initState() {
    super.initState();
    _breadcrumbIds = [widget.nodeId];
    _loadMapData();
    _listenToRepository();
  }

  @override
  void didUpdateWidget(covariant SpatialCanvasPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.nodeId != oldWidget.nodeId ||
        widget.repository != oldWidget.repository ||
        widget.relationFilter != oldWidget.relationFilter) {
      if (widget.nodeId != oldWidget.nodeId) {
        _breadcrumbIds = [widget.nodeId];
        _selectedPinTargetId = null;
        _effectiveTransformController.value = Matrix4.identity();
      }
      _nodesSubscription?.cancel();
      _loadMapData();
      _listenToRepository();
    }
  }

  @override
  void dispose() {
    _nodesSubscription?.cancel();
    _internalTransformController?.dispose();
    super.dispose();
  }

  void _listenToRepository() {
    final repo = widget.repository;
    if (repo == null) return;

    _nodesSubscription = repo.watchNodes().listen((_) {
      _loadMapData();
    });
  }

  Future<void> _loadMapData() async {
    final repo = widget.repository;
    if (repo == null) return;

    final allNodes = await repo.queryNodes();
    final nodesMap = <String, NodeEntity>{
      for (final node in allNodes) node.id: node,
    };

    final activeMapId = _currentMapNodeId;
    final mapNode = nodesMap[activeMapId] ?? await repo.getNode(activeMapId);
    final edges = await repo.queryEdges(
      sourceId: activeMapId,
      relation: widget.relationFilter,
    );

    if (!mounted) return;
    setState(() {
      _nodesById = nodesMap;
      _currentMapNode = mapNode;
      _mapEdges = edges;
    });
  }

  void _handlePinTap(
    EdgeEntity edge,
    NodeEntity? targetNode,
    String? subMapId,
  ) {
    if (subMapId != null && subMapId.isNotEmpty) {
      if (_currentMapNodeId != subMapId) {
        setState(() {
          _breadcrumbIds = [..._breadcrumbIds, subMapId];
          _selectedPinTargetId = null;
          _effectiveTransformController.value = Matrix4.identity();
        });
        _loadMapData();
      }
      return;
    }

    setState(() {
      _selectedPinTargetId = edge.targetId;
    });

    WorkspaceSelectionScope.readOf(context)?.selectNode(edge.targetId);
    widget.onNodeSelected?.call(edge.targetId);
  }

  void _navigateBack() {
    if (_breadcrumbIds.length <= 1) return;
    setState(() {
      _breadcrumbIds = _breadcrumbIds.sublist(0, _breadcrumbIds.length - 1);
      _selectedPinTargetId = null;
      _effectiveTransformController.value = Matrix4.identity();
    });
    _loadMapData();
  }

  void _navigateToBreadcrumbIndex(int index) {
    if (index < 0 || index >= _breadcrumbIds.length - 1) return;
    setState(() {
      _breadcrumbIds = _breadcrumbIds.sublist(0, index + 1);
      _selectedPinTargetId = null;
      _effectiveTransformController.value = Matrix4.identity();
    });
    _loadMapData();
  }

  String _resolveMapSvgPath(NodeEntity? mapNode) {
    if (mapNode == null) return _defaultProceduralMapPath;
    final raw = mapNode.data['svg_path'] ??
        mapNode.data['map_svg'] ??
        mapNode.data['content_svg'];
    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return _defaultProceduralMapPath;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF10141C) : const Color(0xFFF3F5F8);
    final borderColor =
        isDark ? const Color(0xFF282D37) : const Color(0xFFE2E8F0);
    final headerBgColor =
        isDark ? const Color(0xFF161B24) : const Color(0xFFFFFFFF);
    final textColor =
        isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1E293B);

    final activeMapId = _currentMapNodeId;
    final svgPath = _resolveMapSvgPath(_currentMapNode);
    final pinEdges =
        _mapEdges.where((e) => e.x != null && e.y != null).toList();

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_breadcrumbIds.length > 1)
            Container(
              key: const Key('spatial_breadcrumbs_bar'),
              padding:
                  const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
              decoration: BoxDecoration(
                color: headerBgColor,
                border: Border(
                  bottom: BorderSide(color: borderColor, width: 1.0),
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    InkWell(
                      key: const Key('spatial_breadcrumb_back'),
                      borderRadius: BorderRadius.circular(4.0),
                      onTap: _navigateBack,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.0,
                          vertical: 4.0,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.arrow_back_rounded,
                              size: 14.0,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 4.0),
                            Text(
                              'Voltar',
                              style: TextStyle(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    for (var i = 0; i < _breadcrumbIds.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4.0),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 14.0,
                            color: textColor.withValues(alpha: 0.5),
                          ),
                        ),
                      _buildBreadcrumbChip(
                        mapId: _breadcrumbIds[i],
                        index: i,
                        isCurrent: i == _breadcrumbIds.length - 1,
                        textColor: textColor,
                        primaryColor: theme.colorScheme.primary,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          Expanded(
            child: InteractiveViewer(
              key: Key('spatial_interactive_viewer_$activeMapId'),
              transformationController: _effectiveTransformController,
              minScale: 0.5,
              maxScale: 4.0,
              constrained: false,
              boundaryMargin: const EdgeInsets.all(double.infinity),
              child: SizedBox(
                width: widget.canvasSize.width,
                height: widget.canvasSize.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Camada vetorial SVG do mapa
                    Positioned.fill(
                      child: SvgPathPreview(
                        key: Key('spatial_map_svg_$activeMapId'),
                        svgPath: svgPath,
                        size: widget.canvasSize,
                        fillColor: isDark
                            ? const Color(0xFF1E293B).withValues(alpha: 0.55)
                            : const Color(0xFFDBEAFE).withValues(alpha: 0.65),
                        strokeColor: isDark
                            ? const Color(0xFF60A5FA)
                            : const Color(0xFF2563EB),
                        strokeWidth: 2.0,
                      ),
                    ),

                    // Grade cartográfica sutil
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _CartographicGridPainter(
                            lineColor: isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.black.withValues(alpha: 0.04),
                          ),
                        ),
                      ),
                    ),

                    // Pinos coordenados X/Y
                    for (final edge in pinEdges)
                      _buildPinWidget(edge, isDark, textColor),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBreadcrumbChip({
    required String mapId,
    required int index,
    required bool isCurrent,
    required Color textColor,
    required Color primaryColor,
  }) {
    final label = _nodesById[mapId]?.label ?? mapId;
    return InkWell(
      key: Key('spatial_breadcrumb_$mapId'),
      borderRadius: BorderRadius.circular(4.0),
      onTap: isCurrent ? null : () => _navigateToBreadcrumbIndex(index),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 3.0),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.0,
            fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
            color: isCurrent ? textColor : primaryColor,
          ),
        ),
      ),
    );
  }

  Widget _buildPinWidget(EdgeEntity edge, bool isDark, Color textColor) {
    final normX = edge.x!.clamp(0.0, 1.0);
    final normY = edge.y!.clamp(0.0, 1.0);
    final left = (normX * widget.canvasSize.width) - 18.0;
    final top = (normY * widget.canvasSize.height) - 18.0;

    final targetNode = _nodesById[edge.targetId];
    final subMapId = edge.drillDownNode ??
        (targetNode?.data['drill_down_node'] as String?) ??
        (targetNode?.data['drillDownNode'] as String?) ??
        (targetNode?.data['is_submap'] == true ? edge.targetId : null);
    final hasSubMap = subMapId != null && subMapId.isNotEmpty;
    final isSelected = _selectedPinTargetId == edge.targetId;
    final pinLabel = targetNode?.label ?? edge.targetId;

    final pinColor = hasSubMap
        ? const Color(0xFFF59E0B)
        : (isSelected ? const Color(0xFF10B981) : const Color(0xFF2E5BFF));

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        key: Key('spatial_pin_${edge.targetId}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _handlePinTap(edge, targetNode, subMapId),
        child: SizedBox(
          width: 36.0,
          height: 36.0,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 32.0,
                height: 32.0,
                decoration: BoxDecoration(
                  color: pinColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white,
                    width: isSelected ? 2.5 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 6.0,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  hasSubMap ? Icons.layers_rounded : Icons.place_rounded,
                  size: 18.0,
                  color: Colors.white,
                ),
              ),
              Positioned(
                top: 36.0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6.0,
                    vertical: 2.0,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xDD14171D)
                        : const Color(0xEEFFFFFF),
                    borderRadius: BorderRadius.circular(4.0),
                    border: Border.all(
                      color: pinColor.withValues(alpha: 0.6),
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    pinLabel,
                    style: TextStyle(
                      fontSize: 10.0,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartographicGridPainter extends CustomPainter {
  final Color lineColor;

  const _CartographicGridPainter({required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    const step = 50.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CartographicGridPainter oldDelegate) {
    return oldDelegate.lineColor != lineColor;
  }
}
