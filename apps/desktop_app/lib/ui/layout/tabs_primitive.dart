import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'layout_node_renderer.dart';

/// Primitiva estrutural que organiza nós de layout em abas selecionáveis.
///
/// Mantém todos os filhos ativos no [IndexedStack] através de [KeyedSubtree]
/// para garantir persistência integral do foco, cursor e formulários internos.
class TabsPrimitive extends StatefulWidget {
  final LayoutNode node;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final ValueChanged<LayoutNode>? onNodeUpdated;

  const TabsPrimitive({
    super.key,
    required this.node,
    this.repository,
    this.dispatcher,
    this.onNodeUpdated,
  });

  @override
  State<TabsPrimitive> createState() => _TabsPrimitiveState();
}

class _TabsPrimitiveState extends State<TabsPrimitive> {
  late int _activeIndex;

  @override
  void initState() {
    super.initState();
    _clampActiveIndex();
  }

  @override
  void didUpdateWidget(covariant TabsPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.node.activeTabIndex != oldWidget.node.activeTabIndex) {
      _clampActiveIndex();
    }
  }

  void _clampActiveIndex() {
    final children = widget.node.children;
    if (children.isEmpty) {
      _activeIndex = 0;
      return;
    }
    final target = widget.node.activeTabIndex ?? 0;
    _activeIndex = target.clamp(0, children.length - 1);
  }

  void _selectTab(int index) {
    if (_activeIndex == index) return;
    setState(() {
      _activeIndex = index;
    });
    widget.onNodeUpdated?.call(
      widget.node.copyWith(activeTabIndex: index),
    );
  }

  @override
  Widget build(BuildContext context) {
    final children = widget.node.children;
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final headerBgColor =
        isDark ? const Color(0xFF14171D) : const Color(0xFFF3F4F6);
    final borderColor =
        isDark ? const Color(0xFF282D37) : const Color(0xFFE5E7EB);
    final activeTabBgColor =
        isDark ? const Color(0xFF1C2029) : const Color(0xFFFFFFFF);
    final activeTextColor =
        isDark ? const Color(0xFFFFFFFF) : const Color(0xFF111827);
    final inactiveTextColor =
        isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barra superior de abas deslizante
        Container(
          height: 38.0,
          decoration: BoxDecoration(
            color: headerBgColor,
            border: Border(
              bottom: BorderSide(color: borderColor, width: 1.0),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(children.length, (index) {
                final child = children[index];
                final isActive = index == _activeIndex;
                final label = child.title ?? child.id;

                return InkWell(
                  key: Key('tab_header_${widget.node.id}_$index'),
                  onTap: () => _selectTab(index),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14.0),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isActive ? activeTabBgColor : Colors.transparent,
                      border: Border(
                        bottom: BorderSide(
                          color: isActive
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                          width: 2.0,
                        ),
                        right: BorderSide(color: borderColor, width: 0.5),
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.0,
                        fontWeight:
                            isActive ? FontWeight.w600 : FontWeight.normal,
                        color: isActive ? activeTextColor : inactiveTextColor,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),

        // Conteúdo com persistência de estado via IndexedStack e KeyedSubtree
        Expanded(
          child: IndexedStack(
            index: _activeIndex.clamp(0, children.length - 1),
            children: [
              for (final child in children)
                KeyedSubtree(
                  key: ValueKey<String>('tab_child_${child.id}'),
                  child: LayoutNodeRenderer(
                    node: child,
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
                ),
            ],
          ),
        ),
      ],
    );
  }
}
