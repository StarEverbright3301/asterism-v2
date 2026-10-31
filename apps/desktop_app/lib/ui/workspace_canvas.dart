import 'dart:async';
import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../theme/asterism_tokens.dart';
import 'layout/layout_node_renderer.dart';
import 'layout/visual_annotation_overlay.dart';
import 'layout/workspace_selection_scope.dart';
import 'welcome/welcome_hub_view.dart';

/// Canvas principal do Asterism onde as Lentes e Primitivas Visuais são projetadas.
///
/// Suporta injeção de [child] direto (retrocompatibilidade) ou reatividade completa
/// conectada a [repository.watchActiveView()], renderizando a árvore JSON-to-Widget
/// com persistência imediata de estado e redimensionamentos, ou exibindo o
/// [WelcomeHubView] quando nenhuma View estiver ativa.
class WorkspaceCanvas extends StatefulWidget {
  final Widget? child;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final WorkspaceManager? workspaceManager;
  final ValueChanged<ActiveWorkspaceSession>? onWorkspaceSessionChanged;
  final bool showAnnotations;
  final VisualInspectorService? visualInspector;

  const WorkspaceCanvas({
    super.key,
    this.child,
    this.repository,
    this.dispatcher,
    this.workspaceManager,
    this.onWorkspaceSessionChanged,
    this.showAnnotations = false,
    this.visualInspector,
  });

  @override
  State<WorkspaceCanvas> createState() => _WorkspaceCanvasState();
}

class _WorkspaceCanvasState extends State<WorkspaceCanvas> {
  ViewDefinition? _activeView;
  GraphRepository? _sessionRepository;
  IpcCommandDispatcher? _sessionDispatcher;
  StreamSubscription<ViewDefinition?>? _viewSubscription;
  StreamSubscription<ActiveWorkspaceSession?>? _managerSubscription;
  final WorkspaceSelectionController _selectionController =
      WorkspaceSelectionController();

  GraphRepository? get _effectiveRepository =>
      _sessionRepository ?? widget.repository;

  IpcCommandDispatcher? get _effectiveDispatcher =>
      _sessionDispatcher ?? widget.dispatcher;

  @override
  void initState() {
    super.initState();
    _bindWorkspaceManager();
    _subscribeToRepository();
  }

  @override
  void didUpdateWidget(covariant WorkspaceCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.workspaceManager != oldWidget.workspaceManager) {
      _managerSubscription?.cancel();
      _bindWorkspaceManager();
    }
    if (widget.repository != oldWidget.repository) {
      if (widget.repository != null) {
        _sessionRepository = null;
        _sessionDispatcher = null;
      }
      _viewSubscription?.cancel();
      _subscribeToRepository();
    }
  }

  @override
  void dispose() {
    _managerSubscription?.cancel();
    _viewSubscription?.cancel();
    _selectionController.dispose();
    super.dispose();
  }

  void _bindWorkspaceManager() {
    final manager = widget.workspaceManager;
    if (manager == null) return;

    final current = manager.currentSession;
    if (current != null && widget.repository == null) {
      _sessionRepository = current.repository;
      _sessionDispatcher = current.dispatcher;
    }

    _managerSubscription = manager.onSessionChanged.listen((session) {
      if (!mounted) return;
      if (session == null) {
        setState(() {
          _sessionRepository = null;
          _sessionDispatcher = null;
          _activeView = null;
        });
        _viewSubscription?.cancel();
      } else {
        _applySession(session, notifyCallback: false);
      }
    });
  }

  void _handleSessionActivated(ActiveWorkspaceSession session) {
    _applySession(session, notifyCallback: true);
  }

  void _applySession(
    ActiveWorkspaceSession session, {
    required bool notifyCallback,
  }) {
    _viewSubscription?.cancel();
    setState(() {
      _sessionRepository = session.repository;
      _sessionDispatcher = session.dispatcher;
      _activeView = null;
    });
    _subscribeToRepository();
    if (notifyCallback) {
      widget.onWorkspaceSessionChanged?.call(session);
    }
  }

  void _subscribeToRepository() {
    final repo = _effectiveRepository;
    if (repo == null) {
      _activeView = null;
      return;
    }

    repo.getActiveView().then((initialView) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _activeView = initialView;
        });
      }
    });

    _viewSubscription = repo.watchActiveView().listen((updatedView) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _activeView = updatedView;
        });
      }
    });
  }

  void _handleNodeUpdated(LayoutNode updatedRoot) {
    final view = _activeView;
    final repo = _effectiveRepository;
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

  Widget _buildZeroStateWelcomeHub() {
    return SizedBox.expand(
      key: const Key('workspace_zero_state'),
      child: WelcomeHubView(
        workspaceManager: widget.workspaceManager,
        repository: _effectiveRepository,
        dispatcher: _effectiveDispatcher,
        onSessionActivated: _handleSessionActivated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    final backgroundColor = palette.bg;
    final repo = _effectiveRepository;
    final dispatcher = _effectiveDispatcher;

    Widget content;
    if (widget.child != null) {
      content = widget.child!;
    } else if (repo == null || _activeView == null) {
      content = _buildZeroStateWelcomeHub();
    } else {
      final jsonStr = _activeView!.layoutTreeJson.trim();
      if (jsonStr.isEmpty || jsonStr == '{}' || jsonStr == 'null') {
        content = _buildZeroStateWelcomeHub();
      } else {
        try {
          final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
          final rootNode = LayoutNode.fromJson(decoded);

          content = LayoutNodeRenderer(
            key: ValueKey<String>('canvas_root_${rootNode.id}'),
            node: rootNode,
            repository: repo,
            dispatcher: dispatcher,
            onNodeUpdated: _handleNodeUpdated,
          );
        } catch (_) {
          content = _buildZeroStateWelcomeHub();
        }
      }
    }

    final effectiveInspector =
        widget.visualInspector ?? dispatcher?.visualInspector;
    final outerSelection = WorkspaceSelectionScope.maybeOf(context);

    final inner = VisualAnnotationScope(
      showAnnotations: widget.showAnnotations,
      inspector: effectiveInspector,
      child: Container(
        color: backgroundColor,
        width: double.infinity,
        height: double.infinity,
        child: content,
      ),
    );

    if (outerSelection != null) {
      return inner;
    }

    return WorkspaceSelectionScope(
      notifier: _selectionController,
      child: inner,
    );
  }
}
