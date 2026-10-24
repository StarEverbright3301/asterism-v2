import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../primitives/axis_track_primitive.dart';
import '../primitives/graph_canvas_primitive.dart';
import '../primitives/html_sandbox_primitive.dart';
import '../primitives/property_inspector_primitive.dart';
import '../primitives/rich_buffer_primitive.dart';
import '../primitives/spatial_canvas_primitive.dart';
import 'split_primitive.dart';
import 'tabs_primitive.dart';
import 'visual_annotation_overlay.dart';

/// Renderizador recursivo de nós de layout JSON-to-Widget no Asterism.
///
/// Direciona nós estruturais para [SplitPrimitive] ou [TabsPrimitive],
/// e nós folha para as primitivas visuais correspondentes preservando chaves de estado
/// e integrando telemetria e anotações visuais via [InspectablePanelBoundary].
class LayoutNodeRenderer extends StatelessWidget {
  final LayoutNode node;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final ValueChanged<LayoutNode>? onNodeUpdated;
  final bool? showAnnotations;
  final VisualInspectorService? visualInspector;

  const LayoutNodeRenderer({
    super.key,
    required this.node,
    this.repository,
    this.dispatcher,
    this.onNodeUpdated,
    this.showAnnotations,
    this.visualInspector,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final scope = VisualAnnotationScope.maybeOf(context);
    final effectiveShowAnnotations =
        showAnnotations ?? scope?.showAnnotations ?? false;
    final effectiveInspector =
        visualInspector ?? scope?.inspector ?? dispatcher?.visualInspector;

    switch (node.type) {
      case 'split':
        return SplitPrimitive(
          key: ValueKey<String>('layout_node_${node.id}'),
          node: node,
          repository: repository,
          dispatcher: dispatcher,
          onNodeUpdated: onNodeUpdated,
        );

      case 'tabs':
        return TabsPrimitive(
          key: ValueKey<String>('layout_node_${node.id}'),
          node: node,
          repository: repository,
          dispatcher: dispatcher,
          onNodeUpdated: onNodeUpdated,
        );

      default:
        final leaf = _buildLeafPrimitive(context, isDark);
        return InspectablePanelBoundary(
          node: node,
          inspector: effectiveInspector,
          showAnnotations: effectiveShowAnnotations,
          child: leaf,
        );
    }
  }

  Widget _buildLeafPrimitive(BuildContext context, bool isDark) {
    switch (node.type) {
      case 'rich_buffer':
        final nodeId = node.props['node_id'] as String?;
        if (nodeId != null && repository != null) {
          return Padding(
            padding: const EdgeInsets.all(4.0),
            child: RichBufferPrimitive(
              key: ValueKey<String>('primitive_${node.type}_${node.id}'),
              nodeId: nodeId,
              repository: repository,
            ),
          );
        }
        return _buildFallbackContainer(isDark);

      case 'property_inspector':
        final nodeId = node.props['node_id'] as String?;
        if (nodeId != null && repository != null) {
          return Padding(
            padding: const EdgeInsets.all(4.0),
            child: PropertyInspectorPrimitive(
              key: ValueKey<String>('primitive_${node.type}_${node.id}'),
              nodeId: nodeId,
              repository: repository,
            ),
          );
        }
        return _buildFallbackContainer(isDark);

      case 'spatial_canvas':
        final nodeId =
            (node.props['node_id'] ?? node.props['map_node_id']) as String?;
        final relationFilter = node.props['relation'] as String?;
        if (nodeId != null && repository != null) {
          return Padding(
            padding: const EdgeInsets.all(4.0),
            child: SpatialCanvasPrimitive(
              key: ValueKey<String>('primitive_${node.type}_${node.id}'),
              nodeId: nodeId,
              repository: repository,
              relationFilter: relationFilter,
            ),
          );
        }
        return _buildFallbackContainer(isDark);

      case 'graph_canvas':
        if (repository != null) {
          final rootNodeId =
              (node.props['root_node_id'] ?? node.props['node_id']) as String?;
          final relationFilter = (node.props['relation'] ??
              node.props['relation_filter']) as String?;
          final schemaFilter =
              (node.props['schema'] ?? node.props['schema_id']) as String?;
          final layoutMode =
              (node.props['layout_mode'] as String?) ?? 'hierarchical';

          return Padding(
            padding: const EdgeInsets.all(4.0),
            child: GraphCanvasPrimitive(
              key: ValueKey<String>('primitive_${node.type}_${node.id}'),
              rootNodeId: rootNodeId,
              relationFilter: relationFilter,
              schemaFilter: schemaFilter,
              layoutMode: layoutMode,
              repository: repository,
            ),
          );
        }
        return _buildFallbackContainer(isDark);

      case 'axis_track':
        if (repository != null) {
          final schemaFilter =
              (node.props['schema'] ?? node.props['schema_id']) as String?;
          final tagFilter = node.props['tag'] as String?;
          final timeProperty =
              (node.props['time_property'] as String?) ?? 'time_point';
          final laneProperty =
              (node.props['lane_property'] as String?) ?? 'lane';

          return Padding(
            padding: const EdgeInsets.all(4.0),
            child: AxisTrackPrimitive(
              key: ValueKey<String>('primitive_${node.type}_${node.id}'),
              schemaFilter: schemaFilter,
              tagFilter: tagFilter,
              timeProperty: timeProperty,
              laneProperty: laneProperty,
              repository: repository,
            ),
          );
        }
        return _buildFallbackContainer(isDark);

      case 'html_sandbox':
        final hasProps = node.props.containsKey('html_content') ||
            node.props.containsKey('file_path') ||
            node.props.containsKey('html');
        if (hasProps || repository != null || dispatcher != null) {
          final htmlContent =
              (node.props['html_content'] ?? node.props['html']) as String?;
          final filePath =
              (node.props['file_path'] ?? node.props['file']) as String?;

          return Padding(
            padding: const EdgeInsets.all(4.0),
            child: HtmlSandboxPrimitive(
              key: ValueKey<String>('primitive_${node.type}_${node.id}'),
              panelId: node.id,
              title: node.title,
              htmlContent: htmlContent,
              filePath: filePath,
              repository: repository,
              dispatcher: dispatcher,
            ),
          );
        }
        return _buildFallbackContainer(isDark);

      default:
        return _buildFallbackContainer(isDark);
    }
  }

  Widget _buildFallbackContainer(bool isDark) {
    return Container(
      key: ValueKey<String>('primitive_${node.type}_${node.id}'),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14171D) : Colors.white,
        border: Border.all(
          color: isDark ? const Color(0xFF282D37) : const Color(0xFFE2E4E9),
          width: 1.0,
        ),
        borderRadius: BorderRadius.circular(6.0),
      ),
      padding: const EdgeInsets.all(12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  node.title ?? node.type,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isDark
                        ? const Color(0xFFE5E7EB)
                        : const Color(0xFF1F2937),
                  ),
                ),
              ),
              const SizedBox(width: 4.0),
              Flexible(
                child: Text(
                  node.id,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: isDark
                        ? const Color(0xFF6B7280)
                        : const Color(0xFF9CA3AF),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8.0),
          Expanded(
            child: Center(
              child: Text(
                'Primitive [${node.type}] - ${node.title ?? node.id}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? const Color(0xFF9CA3AF)
                      : const Color(0xFF6B7280),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
