import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../layout/workspace_selection_scope.dart';
import 'svg_path_preview.dart';

/// Primitiva visual para renderização de grafos direcionados de relações e linhagens.
///
/// Suporta filtragem por `relation` ou `schema`, layout determinístico hierárquico (BFS)
/// ou radial em $O(V + E)$ para 100+ nós, arestas em lote via [CustomPaint],
/// e renderização embutida de glifos vetoriais `svg_path` nos cards dos nós.
class GraphCanvasPrimitive extends StatefulWidget {
  final String? rootNodeId;
  final String? relationFilter;
  final String? schemaFilter;
  final String layoutMode;
  final GraphRepository? repository;
  final ValueChanged<String>? onNodeSelected;

  const GraphCanvasPrimitive({
    super.key,
    this.rootNodeId,
    this.relationFilter,
    this.schemaFilter,
    this.layoutMode = 'hierarchical',
    this.repository,
    this.onNodeSelected,
  });

  @override
  State<GraphCanvasPrimitive> createState() => _GraphCanvasPrimitiveState();
}

class _GraphCanvasPrimitiveState extends State<GraphCanvasPrimitive> {
  static const double _nodeCardWidth = 148.0;
  static const double _nodeCardHeight = 96.0;
  static const int _maxNodesPerRow = 10;

  List<NodeEntity> _graphNodes = const [];
  List<EdgeEntity> _graphEdges = const [];
  Map<String, Offset> _nodePositions = const {};
  Size _canvasSize = const Size(800, 600);
  String? _selectedNodeId;

  StreamSubscription<List<NodeEntity>>? _nodesSubscription;

  @override
  void initState() {
    super.initState();
    _loadGraph();
    _listenToRepository();
  }

  @override
  void didUpdateWidget(covariant GraphCanvasPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rootNodeId != oldWidget.rootNodeId ||
        widget.relationFilter != oldWidget.relationFilter ||
        widget.schemaFilter != oldWidget.schemaFilter ||
        widget.layoutMode != oldWidget.layoutMode ||
        widget.repository != oldWidget.repository) {
      _nodesSubscription?.cancel();
      _loadGraph();
      _listenToRepository();
    }
  }

  @override
  void dispose() {
    _nodesSubscription?.cancel();
    super.dispose();
  }

  void _listenToRepository() {
    final repo = widget.repository;
    if (repo == null) return;

    _nodesSubscription = repo.watchNodes().listen((_) {
      _loadGraph();
    });
  }

  Future<void> _loadGraph() async {
    final repo = widget.repository;
    if (repo == null) return;

    final allNodes = await repo.queryNodes();
    final nodesById = <String, NodeEntity>{
      for (final n in allNodes) n.id: n,
    };

    final edges = await repo.queryEdges(relation: widget.relationFilter);

    final selectedNodesMap = <String, NodeEntity>{};

    if (widget.schemaFilter != null && widget.schemaFilter!.isNotEmpty) {
      for (final node in allNodes) {
        if (node.schemaId == widget.schemaFilter) {
          selectedNodesMap[node.id] = node;
        }
      }
    }

    if (widget.relationFilter != null && widget.relationFilter!.isNotEmpty) {
      for (final edge in edges) {
        final src = nodesById[edge.sourceId];
        final dst = nodesById[edge.targetId];
        if (src != null) selectedNodesMap[src.id] = src;
        if (dst != null) selectedNodesMap[dst.id] = dst;
      }
    }

    if (widget.schemaFilter == null && widget.relationFilter == null) {
      if (edges.isNotEmpty) {
        for (final edge in edges) {
          final src = nodesById[edge.sourceId];
          final dst = nodesById[edge.targetId];
          if (src != null) selectedNodesMap[src.id] = src;
          if (dst != null) selectedNodesMap[dst.id] = dst;
        }
      }
      if (selectedNodesMap.isEmpty) {
        for (final node in allNodes) {
          selectedNodesMap[node.id] = node;
        }
      }
    }

    if (widget.rootNodeId != null &&
        nodesById.containsKey(widget.rootNodeId!) &&
        selectedNodesMap.isEmpty) {
      selectedNodesMap[widget.rootNodeId!] = nodesById[widget.rootNodeId!]!;
    }

    // Se rootNodeId foi especificado e há arestas, filtra a componente alcançável ou mantém os nós filtrados
    final filteredEdges = edges
        .where(
          (e) =>
              selectedNodesMap.containsKey(e.sourceId) &&
              selectedNodesMap.containsKey(e.targetId),
        )
        .toList();

    final nodesList = selectedNodesMap.values.toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    final layoutResult = _computeLayout(
      nodes: nodesList,
      edges: filteredEdges,
      rootNodeId: widget.rootNodeId,
      mode: widget.layoutMode,
    );

    if (!mounted) return;
    setState(() {
      _graphNodes = nodesList;
      _graphEdges = filteredEdges;
      _nodePositions = layoutResult.positions;
      _canvasSize = layoutResult.canvasSize;
    });
  }

  _GraphLayoutResult _computeLayout({
    required List<NodeEntity> nodes,
    required List<EdgeEntity> edges,
    required String? rootNodeId,
    required String mode,
  }) {
    if (nodes.isEmpty) {
      return const _GraphLayoutResult(
        positions: {},
        canvasSize: Size(800, 600),
      );
    }

    // Constrói lista de adjacência e grau de entrada em O(V + E)
    final adjacency = <String, List<String>>{
      for (final n in nodes) n.id: <String>[],
    };
    final inDegree = <String, int>{
      for (final n in nodes) n.id: 0,
    };

    for (final edge in edges) {
      if (adjacency.containsKey(edge.sourceId) &&
          inDegree.containsKey(edge.targetId)) {
        adjacency[edge.sourceId]!.add(edge.targetId);
        inDegree[edge.targetId] = (inDegree[edge.targetId] ?? 0) + 1;
      }
    }

    // Determina raízes para travessia BFS
    final roots = <String>[];
    if (rootNodeId != null && adjacency.containsKey(rootNodeId)) {
      roots.add(rootNodeId);
    }
    for (final n in nodes) {
      if ((inDegree[n.id] ?? 0) == 0 && !roots.contains(n.id)) {
        roots.add(n.id);
      }
    }
    if (roots.isEmpty) {
      roots.add(nodes.first.id);
    }

    // Atribui camadas via BFS
    final visited = <String>{};
    final layers = <int, List<String>>{};
    final queue = Queue<MapEntry<String, int>>();

    for (final r in roots) {
      if (visited.add(r)) {
        queue.add(MapEntry(r, 0));
      }
    }

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      final nodeId = current.key;
      final depth = current.value;
      layers.putIfAbsent(depth, () => <String>[]).add(nodeId);

      for (final neighbor in adjacency[nodeId] ?? const <String>[]) {
        if (visited.add(neighbor)) {
          queue.add(MapEntry(neighbor, depth + 1));
        }
      }
    }

    // Inclui nós desconectados ou em ciclos remanescentes
    for (final n in nodes) {
      if (visited.add(n.id)) {
        layers.putIfAbsent(0, () => <String>[]).add(n.id);
      }
    }

    if (mode.toLowerCase() == 'radial') {
      return _computeRadialPositions(layers);
    }

    return _computeHierarchicalPositions(layers);
  }

  _GraphLayoutResult _computeHierarchicalPositions(
    Map<int, List<String>> layers,
  ) {
    // Quebra camadas muito largas em linhas de até _maxNodesPerRow nós
    final visualRows = <List<String>>[];
    final sortedDepths = layers.keys.toList()..sort();

    for (final depth in sortedDepths) {
      final layerNodes = layers[depth]!;
      for (var i = 0; i < layerNodes.length; i += _maxNodesPerRow) {
        final end = math.min(i + _maxNodesPerRow, layerNodes.length);
        visualRows.add(layerNodes.sublist(i, end));
      }
    }

    const horizontalGap = 185.0;
    const verticalGap = 145.0;
    const paddingX = 110.0;
    const paddingY = 90.0;

    int maxCols = 1;
    for (final row in visualRows) {
      if (row.length > maxCols) maxCols = row.length;
    }

    final width =
        math.max(800.0, (maxCols - 1) * horizontalGap + paddingX * 2 + 120.0);
    final height = math.max(
      600.0,
      (visualRows.length - 1) * verticalGap + paddingY * 2 + 120.0,
    );

    final positions = <String, Offset>{};
    for (var rowIdx = 0; rowIdx < visualRows.length; rowIdx++) {
      final row = visualRows[rowIdx];
      final rowSpanWidth = (row.length - 1) * horizontalGap;
      final startX = (width - rowSpanWidth) / 2.0;
      final centerY = paddingY + rowIdx * verticalGap;

      for (var colIdx = 0; colIdx < row.length; colIdx++) {
        final centerX = startX + colIdx * horizontalGap;
        positions[row[colIdx]] = Offset(centerX, centerY);
      }
    }

    return _GraphLayoutResult(
      positions: positions,
      canvasSize: Size(width, height),
    );
  }

  _GraphLayoutResult _computeRadialPositions(Map<int, List<String>> layers) {
    final sortedDepths = layers.keys.toList()..sort();
    const orbitStep = 170.0;
    final maxOrbit = math.max(1, sortedDepths.length) * orbitStep;
    final side = math.max(800.0, (maxOrbit + 140.0) * 2);
    final center = Offset(side / 2.0, side / 2.0);

    final positions = <String, Offset>{};
    for (var dIdx = 0; dIdx < sortedDepths.length; dIdx++) {
      final layerNodes = layers[sortedDepths[dIdx]]!;
      if (dIdx == 0 && layerNodes.length == 1) {
        positions[layerNodes.first] = center;
        continue;
      }

      final radius = (dIdx == 0 ? 0.6 : dIdx.toDouble()) * orbitStep;
      for (var i = 0; i < layerNodes.length; i++) {
        final angle = (2 * math.pi * i) / layerNodes.length;
        positions[layerNodes[i]] = Offset(
          center.dx + radius * math.cos(angle),
          center.dy + radius * math.sin(angle),
        );
      }
    }

    return _GraphLayoutResult(
      positions: positions,
      canvasSize: Size(side, side),
    );
  }

  String? _extractNodeSvgPath(NodeEntity node) {
    const candidateKeys = [
      'svg_path',
      'glyph_svg',
      'rune_svg',
      'icon_svg',
      'glyph_path',
    ];
    for (final key in candidateKeys) {
      final val = node.data[key];
      if (val is String && val.trim().isNotEmpty) {
        return val.trim();
      }
    }
    for (final val in node.data.values) {
      if (val is String) {
        final trimmed = val.trim();
        if (trimmed.startsWith('M ') || trimmed.startsWith('m ')) {
          return trimmed;
        }
      }
    }
    return null;
  }

  void _handleNodeTap(String nodeId) {
    setState(() {
      _selectedNodeId = nodeId;
    });
    WorkspaceSelectionScope.readOf(context)?.selectNode(nodeId);
    widget.onNodeSelected?.call(nodeId);
  }

  NodeEntity? _findSelectedNode(String? effectiveSelectedId) {
    if (effectiveSelectedId == null) return null;
    for (final n in _graphNodes) {
      if (n.id == effectiveSelectedId) return n;
    }
    return null;
  }

  Future<void> _handleQuickConnectFromPreview(NodeEntity sourceNode) async {
    final repo = widget.repository;
    if (repo == null) return;
    final candidates = _graphNodes.where((n) => n.id != sourceNode.id).toList();
    if (candidates.isEmpty) return;

    final target = await showDialog<NodeEntity>(
      context: context,
      builder: (ctx) {
        return SimpleDialog(
          title: Text(
            'Conectar "${sourceNode.label}" a:',
            style: const TextStyle(fontSize: 14.0, fontWeight: FontWeight.w600),
          ),
          children: candidates.map((c) {
            return SimpleDialogOption(
              key: Key('graph_connect_target_${c.id}'),
              onPressed: () => Navigator.of(ctx).pop(c),
              child: Text('${c.label} (${c.id})'),
            );
          }).toList(),
        );
      },
    );

    if (target == null) return;
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_${sourceNode.id}_${target.id}_${DateTime.now().millisecondsSinceEpoch % 10000}',
        sourceId: sourceNode.id,
        targetId: target.id,
        relation: 'relacionado_a',
        createdAt: DateTime.now(),
      ),
    );
    await _loadGraph();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF09090B) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE2E8F0);
    final cardBgColor =
        isDark ? const Color(0xFF18181B) : const Color(0xFFFFFFFF);
    final textColor =
        isDark ? const Color(0xFFFAFAFA) : const Color(0xFF1E293B);
    final edgeColor =
        isDark ? const Color(0xFF8B5CF6) : const Color(0xFF7C3AED);

    final scopeSelectedId =
        WorkspaceSelectionScope.maybeOf(context)?.selectedNodeId;
    final effectiveSelectedId = _selectedNodeId ?? scopeSelectedId;
    final selectedNode = _findSelectedNode(effectiveSelectedId);

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              key: const Key('graph_canvas_viewer'),
              constrained: false,
              minScale: 0.25,
              maxScale: 3.5,
              boundaryMargin: const EdgeInsets.all(200.0),
              child: SizedBox(
                width: _canvasSize.width,
                height: _canvasSize.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Camada de arestas vetorizadas em lote
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: const Key('graph_edges_custom_paint'),
                          painter: _GraphEdgesPainter(
                            edges: _graphEdges,
                            nodePositions: _nodePositions,
                            edgeColor: edgeColor,
                            labelColor: textColor.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                    ),

                    // Camada de cards dos nós
                    for (final node in _graphNodes)
                      if (_nodePositions.containsKey(node.id))
                        _buildNodeCard(
                          node: node,
                          center: _nodePositions[node.id]!,
                          isDark: isDark,
                          cardBgColor: cardBgColor,
                          borderColor: borderColor,
                          textColor: textColor,
                        ),
                  ],
                ),
              ),
            ),
          ),
          if (selectedNode != null)
            Positioned(
              top: 12.0,
              right: 12.0,
              child: _buildPreviewCard(
                node: selectedNode,
                isDark: isDark,
                cardBgColor:
                    isDark ? const Color(0xFF121214) : const Color(0xFFFFFFFF),
                borderColor: borderColor,
                textColor: textColor,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPreviewCard({
    required NodeEntity node,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textColor,
  }) {
    final schemaTag =
        (node.schemaId ?? 'NÓ').replaceAll('_schema', '').toUpperCase();
    final rawSnippet = node.contentMd
        .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
        .trim();
    final summary = rawSnippet.isNotEmpty
        ? rawSnippet
        : (node.data.isNotEmpty
            ? node.data.entries.map((e) => '${e.key}: ${e.value}').join(' · ')
            : 'Sem descrição cadastrada.');

    return Container(
      key: const Key('graph_node_preview_card'),
      width: 210.0,
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: borderColor, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.1),
            blurRadius: 10.0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'PREVIEW · $schemaTag',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.0,
              fontFamily: 'JetBrains Mono',
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9),
            ),
          ),
          const SizedBox(height: 4.0),
          Text(
            node.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.0,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          const SizedBox(height: 4.0),
          Text(
            summary,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: textColor.withValues(alpha: 0.68),
            ),
          ),
          const SizedBox(height: 8.0),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const Key('graph_preview_open_button'),
                  borderRadius: BorderRadius.circular(5.0),
                  onTap: () {
                    WorkspaceSelectionScope.readOf(context)
                        ?.selectNode(node.id);
                    widget.onNodeSelected?.call(node.id);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF18181B)
                          : const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(5.0),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      'Abrir',
                      style: TextStyle(
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6.0),
              Expanded(
                child: InkWell(
                  key: const Key('graph_preview_connect_button'),
                  borderRadius: BorderRadius.circular(5.0),
                  onTap: () => _handleQuickConnectFromPreview(node),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF18181B)
                          : const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(5.0),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      'Conectar',
                      style: TextStyle(
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNodeCard({
    required NodeEntity node,
    required Offset center,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textColor,
  }) {
    final isSelected = _selectedNodeId == node.id;
    final svgPath = _extractNodeSvgPath(node);
    final left = center.dx - (_nodeCardWidth / 2.0);
    final top = center.dy - (_nodeCardHeight / 2.0);

    return Positioned(
      left: left,
      top: top,
      width: _nodeCardWidth,
      height: _nodeCardHeight,
      child: GestureDetector(
        key: Key('graph_node_${node.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _handleNodeTap(node.id),
        child: Container(
          padding: const EdgeInsets.all(8.0),
          decoration: BoxDecoration(
            color: cardBgColor,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(
              color: isSelected ? const Color(0xFF2E5BFF) : borderColor,
              width: isSelected ? 2.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                blurRadius: 6.0,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (svgPath != null) ...[
                SvgPathPreview(
                  key: Key('graph_node_svg_${node.id}'),
                  svgPath: svgPath,
                  size: const Size(38, 38),
                ),
                const SizedBox(height: 4.0),
              ] else ...[
                const Icon(
                  Icons.hub_rounded,
                  size: 20.0,
                  color: Color(0xFF2E5BFF),
                ),
                const SizedBox(height: 4.0),
              ],
              Text(
                node.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
              Text(
                node.id,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9.5,
                  color: textColor.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GraphLayoutResult {
  final Map<String, Offset> positions;
  final Size canvasSize;

  const _GraphLayoutResult({
    required this.positions,
    required this.canvasSize,
  });
}

class _GraphEdgesPainter extends CustomPainter {
  final List<EdgeEntity> edges;
  final Map<String, Offset> nodePositions;
  final Color edgeColor;
  final Color labelColor;

  const _GraphEdgesPainter({
    required this.edges,
    required this.nodePositions,
    required this.edgeColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (edges.isEmpty) return;

    final linePaint = Paint()
      ..color = edgeColor.withValues(alpha: 0.75)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;

    final arrowPaint = Paint()
      ..color = edgeColor
      ..style = PaintingStyle.fill;

    for (final edge in edges) {
      final start = nodePositions[edge.sourceId];
      final end = nodePositions[edge.targetId];
      if (start == null || end == null) continue;

      final midY = (start.dy + end.dy) / 2.0;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(
          start.dx,
          midY,
          end.dx,
          midY,
          end.dx,
          end.dy,
        );

      canvas.drawPath(path, linePaint);

      // Seta direcional próxima ao destino
      final angle = math.atan2(end.dy - start.dy, end.dx - start.dx);
      const arrowOffset = 46.0;
      final tipX = end.dx - arrowOffset * math.cos(angle);
      final tipY = end.dy - arrowOffset * math.sin(angle);
      const arrowSize = 7.0;

      final arrowPath = Path()
        ..moveTo(tipX, tipY)
        ..lineTo(
          tipX - arrowSize * math.cos(angle - 0.5),
          tipY - arrowSize * math.sin(angle - 0.5),
        )
        ..lineTo(
          tipX - arrowSize * math.cos(angle + 0.5),
          tipY - arrowSize * math.sin(angle + 0.5),
        )
        ..close();

      canvas.drawPath(arrowPath, arrowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GraphEdgesPainter oldDelegate) {
    return oldDelegate.edges != edges ||
        oldDelegate.nodePositions != nodePositions ||
        oldDelegate.edgeColor != edgeColor;
  }
}
