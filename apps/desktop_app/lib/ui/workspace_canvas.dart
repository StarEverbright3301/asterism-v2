import 'dart:async';
import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'layout/layout_node_renderer.dart';
import 'layout/visual_annotation_overlay.dart';
import 'layout/workspace_selection_scope.dart';

/// Canvas principal do Asterism onde as Lentes e Primitivas Visuais são projetadas.
///
/// Suporta injeção de [child] direto (retrocompatibilidade) ou reatividade completa
/// conectada a [repository.watchActiveView()], renderizando a árvore JSON-to-Widget
/// com persistência imediata de estado e redimensionamentos.
class WorkspaceCanvas extends StatefulWidget {
  final Widget? child;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final bool showAnnotations;
  final VisualInspectorService? visualInspector;

  const WorkspaceCanvas({
    super.key,
    this.child,
    this.repository,
    this.dispatcher,
    this.showAnnotations = false,
    this.visualInspector,
  });

  @override
  State<WorkspaceCanvas> createState() => _WorkspaceCanvasState();
}

class _WorkspaceCanvasState extends State<WorkspaceCanvas> {
  ViewDefinition? _activeView;
  StreamSubscription<ViewDefinition?>? _viewSubscription;
  final WorkspaceSelectionController _selectionController =
      WorkspaceSelectionController();

  @override
  void initState() {
    super.initState();
    _subscribeToRepository();
  }

  @override
  void didUpdateWidget(covariant WorkspaceCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _viewSubscription?.cancel();
      _subscribeToRepository();
    }
  }

  @override
  void dispose() {
    _viewSubscription?.cancel();
    _selectionController.dispose();
    super.dispose();
  }

  void _subscribeToRepository() {
    final repo = widget.repository;
    if (repo == null) {
      _activeView = null;
      return;
    }

    repo.getActiveView().then((initialView) {
      if (mounted) {
        setState(() {
          _activeView = initialView;
        });
      }
    });

    _viewSubscription = repo.watchActiveView().listen((updatedView) {
      if (mounted) {
        setState(() {
          _activeView = updatedView;
        });
      }
    });
  }

  void _handleNodeUpdated(LayoutNode updatedRoot) {
    final view = _activeView;
    final repo = widget.repository;
    if (view == null || repo == null) return;

    final updatedJson = jsonEncode(updatedRoot.toJson());
    final updatedView = view.copyWith(
      layoutTreeJson: updatedJson,
      updatedAt: DateTime.now(),
    );

    // Atualiza estado local imediatamente para refletir na UI sem atraso
    setState(() {
      _activeView = updatedView;
    });

    // Persiste no repositório de grafo
    repo.upsertView(updatedView);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final backgroundColor =
        isDark ? const Color(0xFF0F1115) : const Color(0xFFF7F8FA);

    Widget content;
    if (widget.child != null) {
      content = widget.child!;
    } else if (widget.repository == null || _activeView == null) {
      content = const SizedBox.expand(
        key: Key('workspace_zero_state'),
      );
    } else {
      final jsonStr = _activeView!.layoutTreeJson.trim();
      if (jsonStr.isEmpty || jsonStr == '{}' || jsonStr == 'null') {
        content = const SizedBox.expand(
          key: Key('workspace_zero_state'),
        );
      } else {
        try {
          final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
          final rootNode = LayoutNode.fromJson(decoded);

          content = LayoutNodeRenderer(
            key: ValueKey<String>('canvas_root_${rootNode.id}'),
            node: rootNode,
            repository: widget.repository,
            dispatcher: widget.dispatcher,
            onNodeUpdated: _handleNodeUpdated,
          );
        } catch (_) {
          content = const SizedBox.expand(
            key: Key('workspace_zero_state'),
          );
        }
      }
    }

    final effectiveInspector =
        widget.visualInspector ?? widget.dispatcher?.visualInspector;

    return WorkspaceSelectionScope(
      notifier: _selectionController,
      child: VisualAnnotationScope(
        showAnnotations: widget.showAnnotations,
        inspector: effectiveInspector,
        child: Container(
          color: backgroundColor,
          width: double.infinity,
          height: double.infinity,
          child: content,
        ),
      ),
    );
  }
}
