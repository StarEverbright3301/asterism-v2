import 'dart:async';
import 'dart:math' as math;

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../layout/workspace_selection_scope.dart';
import 'svg_path_preview.dart';

/// Primitiva visual para linhas do tempo e trilhas sequenciais com raias (*swimlanes*).
///
/// Ordena nós estritamente pela propriedade temporal/sequencial ([timeProperty])
/// e agrupa em raias paralelas ([laneProperty]) com rolagem horizontal fluida.
class AxisTrackPrimitive extends StatefulWidget {
  final String? schemaFilter;
  final String? tagFilter;
  final String timeProperty;
  final String laneProperty;
  final GraphRepository? repository;
  final ValueChanged<String>? onNodeSelected;

  const AxisTrackPrimitive({
    super.key,
    this.schemaFilter,
    this.tagFilter,
    this.timeProperty = 'time_point',
    this.laneProperty = 'lane',
    this.repository,
    this.onNodeSelected,
  });

  @override
  State<AxisTrackPrimitive> createState() => _AxisTrackPrimitiveState();
}

class _AxisTrackPrimitiveState extends State<AxisTrackPrimitive> {
  static const double _laneLabelWidth = 140.0;
  static const double _cardWidth = 168.0;
  static const double _cardStepWidth = 188.0;
  static const double _laneHeight = 116.0;

  List<NodeEntity> _sortedNodes = const [];
  Map<String, List<int>> _lanesToSortedIndices = const {};
  String? _selectedNodeId;

  StreamSubscription<List<NodeEntity>>? _nodesSubscription;

  @override
  void initState() {
    super.initState();
    _loadTimeline();
    _listenToRepository();
  }

  @override
  void didUpdateWidget(covariant AxisTrackPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.schemaFilter != oldWidget.schemaFilter ||
        widget.tagFilter != oldWidget.tagFilter ||
        widget.timeProperty != oldWidget.timeProperty ||
        widget.laneProperty != oldWidget.laneProperty ||
        widget.repository != oldWidget.repository) {
      _nodesSubscription?.cancel();
      _loadTimeline();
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
      _loadTimeline();
    });
  }

  dynamic _extractTimeValue(NodeEntity node) {
    if (node.data.containsKey(widget.timeProperty)) {
      return node.data[widget.timeProperty];
    }
    for (final fallback in const [
      'time_point',
      'order',
      'sequence',
      'era',
      'chapter'
    ]) {
      if (node.data.containsKey(fallback)) {
        return node.data[fallback];
      }
    }
    return null;
  }

  int _compareNodesByTime(NodeEntity a, NodeEntity b) {
    final valA = _extractTimeValue(a);
    final valB = _extractTimeValue(b);

    if (valA == null && valB == null) return a.id.compareTo(b.id);
    if (valA == null) return 1;
    if (valB == null) return -1;

    final numA =
        valA is num ? valA.toDouble() : double.tryParse(valA.toString());
    final numB =
        valB is num ? valB.toDouble() : double.tryParse(valB.toString());

    if (numA != null && numB != null) {
      final cmp = numA.compareTo(numB);
      if (cmp != 0) return cmp;
    }

    final strCmp = valA.toString().compareTo(valB.toString());
    if (strCmp != 0) return strCmp;
    return a.id.compareTo(b.id);
  }

  Future<void> _loadTimeline() async {
    final repo = widget.repository;
    if (repo == null) return;

    var nodes = await repo.queryNodes(
      schemaId: widget.schemaFilter,
      tag: widget.tagFilter,
    );

    if (widget.schemaFilter == null && widget.tagFilter == null) {
      final temporalNodes =
          nodes.where((n) => _extractTimeValue(n) != null).toList();
      if (temporalNodes.isNotEmpty) {
        nodes = temporalNodes;
      }
    }

    final sorted = List<NodeEntity>.from(nodes)..sort(_compareNodesByTime);

    final lanes = <String, List<int>>{};
    for (var i = 0; i < sorted.length; i++) {
      final node = sorted[i];
      final rawLane = node.data[widget.laneProperty] ?? node.data['swimlane'];
      final laneName = (rawLane != null && rawLane.toString().trim().isNotEmpty)
          ? rawLane.toString().trim()
          : 'Principal';
      lanes.putIfAbsent(laneName, () => <int>[]).add(i);
    }

    if (!mounted) return;
    setState(() {
      _sortedNodes = sorted;
      _lanesToSortedIndices = lanes;
    });
  }

  void _handleItemTap(String nodeId) {
    setState(() {
      _selectedNodeId = nodeId;
    });
    WorkspaceSelectionScope.readOf(context)?.selectNode(nodeId);
    widget.onNodeSelected?.call(nodeId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF10131A) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? const Color(0xFF282D37) : const Color(0xFFE2E8F0);
    final laneHeaderColor =
        isDark ? const Color(0xFF161B24) : const Color(0xFFF1F5F9);
    final cardBgColor =
        isDark ? const Color(0xFF181C26) : const Color(0xFFFFFFFF);
    final textColor =
        isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1E293B);

    final totalWidth = math.max(
      680.0,
      _laneLabelWidth + (_sortedNodes.length * _cardStepWidth) + 48.0,
    );

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.hardEdge,
      child: _sortedNodes.isEmpty
          ? Center(
              child: Text(
                'Nenhum evento temporal encontrado.',
                style: TextStyle(
                  fontSize: 12.0,
                  color: textColor.withValues(alpha: 0.6),
                ),
              ),
            )
          : SingleChildScrollView(
              key: const Key('axis_track_scroll_view'),
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: SizedBox(
                  width: totalWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in _lanesToSortedIndices.entries)
                        _buildSwimlaneRow(
                          laneName: entry.key,
                          nodeIndices: entry.value,
                          totalWidth: totalWidth,
                          isDark: isDark,
                          laneHeaderColor: laneHeaderColor,
                          cardBgColor: cardBgColor,
                          borderColor: borderColor,
                          textColor: textColor,
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildSwimlaneRow({
    required String laneName,
    required List<int> nodeIndices,
    required double totalWidth,
    required bool isDark,
    required Color laneHeaderColor,
    required Color cardBgColor,
    required Color borderColor,
    required Color textColor,
  }) {
    return Container(
      key: Key('axis_swimlane_$laneName'),
      width: totalWidth,
      height: _laneHeight,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Linha guia horizontal do eixo temporal
          Positioned(
            left: _laneLabelWidth,
            right: 16.0,
            top: _laneHeight / 2.0,
            child: Container(
              height: 2.0,
              color: const Color(0xFF2E5BFF).withValues(alpha: 0.25),
            ),
          ),

          // Cabeçalho da raia (Swimlane)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: _laneLabelWidth,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              decoration: BoxDecoration(
                color: laneHeaderColor,
                border: Border(
                  right: BorderSide(color: borderColor, width: 1.0),
                ),
              ),
              alignment: Alignment.centerLeft,
              child: Text(
                laneName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
            ),
          ),

          // Cards ordenados ao longo do eixo X
          for (final globalIdx in nodeIndices)
            _buildTimelineCard(
              node: _sortedNodes[globalIdx],
              globalIndex: globalIdx,
              isDark: isDark,
              cardBgColor: cardBgColor,
              borderColor: borderColor,
              textColor: textColor,
            ),
        ],
      ),
    );
  }

  Widget _buildTimelineCard({
    required NodeEntity node,
    required int globalIndex,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textColor,
  }) {
    final left = _laneLabelWidth + 16.0 + (globalIndex * _cardStepWidth);
    final timeVal = _extractTimeValue(node);
    final isSelected = _selectedNodeId == node.id;
    final svgPath =
        (node.data['svg_path'] ?? node.data['glyph_svg']) as String?;

    return Positioned(
      left: left,
      top: 12.0,
      width: _cardWidth,
      height: _laneHeight - 24.0,
      child: GestureDetector(
        key: Key('axis_track_item_${node.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _handleItemTap(node.id),
        child: Container(
          padding: const EdgeInsets.all(10.0),
          decoration: BoxDecoration(
            color: cardBgColor,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(
              color: isSelected ? const Color(0xFF2E5BFF) : borderColor,
              width: isSelected ? 2.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                blurRadius: 4.0,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6.0,
                      vertical: 2.0,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E5BFF).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                    child: Text(
                      'T=${timeVal ?? 0}',
                      style: const TextStyle(
                        fontSize: 10.0,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2E5BFF),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (svgPath != null && svgPath.trim().isNotEmpty)
                    SvgPathPreview(
                      svgPath: svgPath,
                      size: const Size(22, 22),
                    ),
                ],
              ),
              Text(
                node.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
