import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'layout_node_renderer.dart';
import 'tabs_primitive.dart';

/// Primitiva estrutural que divide o espaço em duas ou mais áreas proporcionais
/// com divisor arrastável e auto-conversão responsiva para abas em telas estreitas (< 768px).
class SplitPrimitive extends StatefulWidget {
  final LayoutNode node;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final ValueChanged<LayoutNode>? onNodeUpdated;

  const SplitPrimitive({
    super.key,
    required this.node,
    this.repository,
    this.dispatcher,
    this.onNodeUpdated,
  });

  @override
  State<SplitPrimitive> createState() => _SplitPrimitiveState();
}

class _SplitPrimitiveState extends State<SplitPrimitive> {
  static const double _collapseBreakpoint = 768.0;
  static const double _dividerThickness = 6.0;

  late double _ratio;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _ratio = (widget.node.ratio ?? 0.5).clamp(0.1, 0.9);
  }

  @override
  void didUpdateWidget(covariant SplitPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && widget.node.ratio != oldWidget.node.ratio) {
      setState(() {
        _ratio = (widget.node.ratio ?? 0.5).clamp(0.1, 0.9);
      });
    }
  }

  void _onDragStart() {
    _isDragging = true;
  }

  void _onDragUpdate(double delta, double totalSize) {
    if (totalSize <= 0) return;
    setState(() {
      _ratio = (_ratio + (delta / totalSize)).clamp(0.1, 0.9);
    });
    widget.onNodeUpdated?.call(widget.node.copyWith(ratio: _ratio));
  }

  void _onDragEnd() {
    _isDragging = false;
    widget.onNodeUpdated?.call(widget.node.copyWith(ratio: _ratio));
  }

  @override
  Widget build(BuildContext context) {
    final windowWidth = MediaQuery.maybeSizeOf(context)?.width;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrowViewport = windowWidth != null
            ? (windowWidth < _collapseBreakpoint)
            : (constraints.maxWidth < _collapseBreakpoint);

        // Auto-conversão responsiva: colapso automático de split em tabs quando largura da tela < 768px
        if (isNarrowViewport) {
          return TabsPrimitive(
            key: ValueKey<String>('split_collapsed_tabs_${widget.node.id}'),
            node: widget.node.copyWith(type: 'tabs'),
            repository: widget.repository,
            dispatcher: widget.dispatcher,
            onNodeUpdated: widget.onNodeUpdated,
          );
        }

        final children = widget.node.children;
        if (children.isEmpty) {
          return const SizedBox.shrink();
        }

        if (children.length == 1) {
          return LayoutNodeRenderer(
            node: children.first,
            repository: widget.repository,
            dispatcher: widget.dispatcher,
            onNodeUpdated: (updatedChild) {
              final updatedParent = widget.node.replaceNode(
                updatedChild.id,
                (_) => updatedChild,
              );
              widget.onNodeUpdated?.call(updatedParent);
            },
          );
        }

        final isVertical = widget.node.direction == 'vertical';
        final totalSize =
            isVertical ? constraints.maxHeight : constraints.maxWidth;
        final usableSize =
            (totalSize - _dividerThickness).clamp(0.0, double.infinity);

        final firstSize = usableSize * _ratio;
        final secondSize = usableSize * (1.0 - _ratio);

        final firstChild = children[0];
        final secondChild = children.length == 2
            ? children[1]
            : LayoutNode(
                id: '${widget.node.id}_nested_tail',
                type: 'split',
                direction: widget.node.direction,
                ratio: 0.5,
                children: children.sublist(1),
              );

        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final dividerColor =
            isDark ? const Color(0xFF282D37) : const Color(0xFFE5E7EB);
        final hoverColor = theme.colorScheme.primary.withValues(alpha: 0.6);

        final dividerWidget = MouseRegion(
          cursor: isVertical
              ? SystemMouseCursors.resizeRow
              : SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            key: Key('split_divider_${widget.node.id}'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: !isVertical ? (_) => _onDragStart() : null,
            onHorizontalDragUpdate: !isVertical
                ? (details) => _onDragUpdate(details.delta.dx, totalSize)
                : null,
            onHorizontalDragEnd: !isVertical ? (_) => _onDragEnd() : null,
            onVerticalDragStart: isVertical ? (_) => _onDragStart() : null,
            onVerticalDragUpdate: isVertical
                ? (details) => _onDragUpdate(details.delta.dy, totalSize)
                : null,
            onVerticalDragEnd: isVertical ? (_) => _onDragEnd() : null,
            child: Container(
              width: isVertical ? double.infinity : _dividerThickness,
              height: isVertical ? _dividerThickness : double.infinity,
              color: _isDragging ? hoverColor : dividerColor,
            ),
          ),
        );

        Widget buildFirstWidget() {
          return SizedBox(
            width: isVertical ? constraints.maxWidth : firstSize,
            height: isVertical ? firstSize : constraints.maxHeight,
            child: LayoutNodeRenderer(
              node: firstChild,
              repository: widget.repository,
              dispatcher: widget.dispatcher,
              onNodeUpdated: (updatedChild) {
                final updatedParent = widget.node.replaceNode(
                  updatedChild.id,
                  (_) => updatedChild,
                );
                widget.onNodeUpdated?.call(updatedParent);
              },
            ),
          );
        }

        Widget buildSecondWidget() {
          return SizedBox(
            width: isVertical ? constraints.maxWidth : secondSize,
            height: isVertical ? secondSize : constraints.maxHeight,
            child: LayoutNodeRenderer(
              node: secondChild,
              repository: widget.repository,
              dispatcher: widget.dispatcher,
              onNodeUpdated: (updatedChild) {
                final updatedParent = widget.node.replaceNode(
                  updatedChild.id,
                  (_) => updatedChild,
                );
                widget.onNodeUpdated?.call(updatedParent);
              },
            ),
          );
        }

        if (isVertical) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildFirstWidget(),
              dividerWidget,
              buildSecondWidget(),
            ],
          );
        } else {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildFirstWidget(),
              dividerWidget,
              buildSecondWidget(),
            ],
          );
        }
      },
    );
  }
}
