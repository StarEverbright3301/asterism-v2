import 'dart:async';
import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'acp_settings_dialog.dart';
import 'chat_drawer.dart';
import 'dialogs/quick_entity_dialogs.dart';
import 'layout/workspace_selection_scope.dart';
import 'shell/asterism_top_bar.dart';
import 'shell/command_palette_dialog.dart';
import 'shell/floating_utility_dock.dart';
import 'shell/node_explorer_sidebar.dart';
import 'shell/workspace_status_bar.dart';
import 'shell/workspace_taskbar.dart';
import 'welcome/welcome_hub_view.dart';
import 'workspace_canvas.dart';

/// Estrutura visual principal da aplicação ("Asterism Core — Workspace Shell", Página 1 do Molde):
/// - Topo: [AsterismTopBar] (`40px`) + `Ctrl+K` ([CommandPaletteDialog])
/// - Centro: [NodeExplorerSidebar] (`248px`) + [WorkspaceCanvas] + [FloatingUtilityDock] + [ChatDrawer]
/// - Rodapé: [WorkspaceTaskbar] (`38px`) + [WorkspaceStatusBar] (`26px`).
class ShellScaffold extends StatefulWidget {
  final bool initialDrawerOpen;
  final bool initialExplorerOpen;
  final Widget? canvasChild;
  final Widget? drawerContent;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final AcpAgentController? acpController;
  final WorkspaceManager? workspaceManager;
  final ValueChanged<ActiveWorkspaceSession>? onWorkspaceSessionChanged;

  const ShellScaffold({
    super.key,
    this.initialDrawerOpen = true,
    this.initialExplorerOpen = true,
    this.canvasChild,
    this.drawerContent,
    this.repository,
    this.dispatcher,
    this.acpController,
    this.workspaceManager,
    this.onWorkspaceSessionChanged,
  });

  @override
  State<ShellScaffold> createState() => _ShellScaffoldState();
}

class _ShellScaffoldState extends State<ShellScaffold> {
  late bool _isDrawerOpen;
  late bool _isExplorerOpen;
  bool _hasExplicitExplorerOverride = false;
  bool _showWelcomeHubOverlay = false;

  GraphRepository? _sessionRepository;
  IpcCommandDispatcher? _sessionDispatcher;
  String? _activeWorldName;

  List<NodeEntity> _allNodes = const [];
  ViewDefinition? _activeView;

  StreamSubscription<List<NodeEntity>>? _nodesSub;
  StreamSubscription<ViewDefinition?>? _viewSub;
  StreamSubscription<ActiveWorkspaceSession?>? _managerSub;

  final WorkspaceSelectionController _fallbackSelectionController =
      WorkspaceSelectionController();

  GraphRepository? get _effectiveRepository =>
      _sessionRepository ??
      widget.repository ??
      widget.dispatcher?.repository ??
      widget.workspaceManager?.currentSession?.repository;

  IpcCommandDispatcher? get _effectiveDispatcher =>
      _sessionDispatcher ??
      widget.dispatcher ??
      widget.workspaceManager?.currentSession?.dispatcher;

  @override
  void initState() {
    super.initState();
    _isDrawerOpen = widget.initialDrawerOpen;
    _isExplorerOpen = widget.initialExplorerOpen;
    _bindWorkspaceManager();
    _subscribeToRepository();
  }

  @override
  void didUpdateWidget(covariant ShellScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceManager != widget.workspaceManager) {
      _managerSub?.cancel();
      _bindWorkspaceManager();
    }
    if (oldWidget.repository != widget.repository ||
        oldWidget.dispatcher != widget.dispatcher) {
      if (widget.repository != null) {
        _sessionRepository = null;
        _sessionDispatcher = null;
      }
      _subscribeToRepository();
    }
  }

  @override
  void dispose() {
    _nodesSub?.cancel();
    _viewSub?.cancel();
    _managerSub?.cancel();
    _fallbackSelectionController.dispose();
    super.dispose();
  }

  void _bindWorkspaceManager() {
    final mgr = widget.workspaceManager;
    if (mgr == null) return;

    final current = mgr.currentSession;
    if (current != null && widget.repository == null) {
      _sessionRepository = current.repository;
      _sessionDispatcher = current.dispatcher;
      _activeWorldName = current.name;
    }

    _managerSub = mgr.onSessionChanged.listen((session) {
      if (!mounted) return;
      setState(() {
        _sessionRepository = session?.repository;
        _sessionDispatcher = session?.dispatcher;
        _activeWorldName = session?.name;
        _showWelcomeHubOverlay = false;
      });
      _subscribeToRepository();
    });
  }

  void _subscribeToRepository() {
    _nodesSub?.cancel();
    _viewSub?.cancel();

    final repo = _effectiveRepository;
    if (repo == null) {
      setState(() {
        _allNodes = const [];
        _activeView = null;
      });
      return;
    }

    repo.queryNodes().then((nodes) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _allNodes = nodes;
        });
      }
    });

    repo.getActiveView().then((view) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _activeView = view;
        });
      }
    });

    _nodesSub = repo.watchNodes().listen((nodes) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _allNodes = nodes;
        });
      }
    });

    _viewSub = repo.watchActiveView().listen((view) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _activeView = view;
          if (view != null) {
            _showWelcomeHubOverlay = false;
          }
        });
      }
    });
  }

  void _handleSessionChanged(ActiveWorkspaceSession session) {
    setState(() {
      _sessionRepository = session.repository;
      _sessionDispatcher = session.dispatcher;
      _activeWorldName = session.name;
      _showWelcomeHubOverlay = false;
    });
    _subscribeToRepository();
    widget.onWorkspaceSessionChanged?.call(session);
  }

  void _toggleDrawer() {
    setState(() {
      _isDrawerOpen = !_isDrawerOpen;
    });
  }

  void _toggleExplorer() {
    setState(() {
      _hasExplicitExplorerOverride = true;
      _isExplorerOpen = !_isExplorerOpen;
    });
  }

  void _openSettingsDialog(BuildContext innerContext) {
    final controller = widget.acpController;
    if (controller != null) {
      showDialog<AcpCliConfig>(
        context: innerContext,
        builder: (_) => AcpSettingsDialog(controller: controller),
      );
      return;
    }

    final dispatcher = _effectiveDispatcher;
    if (dispatcher != null) {
      final tempController = AcpAgentController(dispatcher: dispatcher);
      showDialog<AcpCliConfig>(
        context: innerContext,
        builder: (_) => AcpSettingsDialog(controller: tempController),
      );
    }
  }

  void _openCommandPalette(BuildContext innerContext) {
    showDialog<void>(
      context: innerContext,
      builder: (_) => CommandPaletteDialog(
        repository: _effectiveRepository,
        dispatcher: _effectiveDispatcher,
        acpController: widget.acpController,
        onGoWelcomeHub: () {
          setState(() {
            _showWelcomeHubOverlay = true;
          });
        },
        onOpenSettings: () => _openSettingsDialog(innerContext),
        onNodeSelected: (nodeId) {
          WorkspaceSelectionScope.readOf(innerContext)?.selectNode(nodeId);
          setState(() {
            _showWelcomeHubOverlay = false;
          });
        },
      ),
    );
  }

  Future<void> _resetDefaultLayout() async {
    final repo = _effectiveRepository;
    if (repo == null) return;
    final nodes = await repo.queryNodes();
    final targetNode = nodes.isNotEmpty ? nodes.first : null;
    final now = DateTime.now();

    final tree = {
      'id': 'root_reset_split',
      'type': 'split',
      'direction': 'horizontal',
      'ratio': 0.54,
      'children': [
        {
          'id': 'pane_graph_reset',
          'type': 'graph_canvas',
          'title': 'Grafo de Constelação',
          'props': <String, dynamic>{},
        },
        if (targetNode != null)
          {
            'id': 'pane_editor_reset',
            'type': 'rich_buffer',
            'title': targetNode.label,
            'props': {'node_id': targetNode.id},
          }
        else
          {
            'id': 'pane_graph_secondary',
            'type': 'graph_canvas',
            'title': 'Subgrafo',
            'props': <String, dynamic>{},
          },
      ],
    };

    await repo.upsertView(
      ViewDefinition(
        id: 'view_default_split',
        name: 'Split Constelação',
        layoutTreeJson: jsonEncode(tree),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.setActiveView('view_default_split');
    if (mounted) {
      setState(() {
        _showWelcomeHubOverlay = false;
      });
    }
  }

  int _computeWordCount(NodeEntity? selectedNode) {
    final target =
        selectedNode ?? (_allNodes.isNotEmpty ? _allNodes.first : null);
    if (target == null) return 0;
    final trimmed = target.contentMd.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  }

  @override
  Widget build(BuildContext context) {
    final outerSelection = WorkspaceSelectionScope.maybeOf(context);
    final effectiveSelectionController =
        outerSelection ?? _fallbackSelectionController;

    return WorkspaceSelectionScope(
      notifier: effectiveSelectionController,
      child: Builder(
        builder: (scopedContext) {
          final selectedNodeId =
              WorkspaceSelectionScope.maybeOf(scopedContext)?.selectedNodeId;
          NodeEntity? selectedNode;
          if (selectedNodeId != null) {
            for (final n in _allNodes) {
              if (n.id == selectedNodeId) {
                selectedNode = n;
                break;
              }
            }
          }

          final isZeroState = widget.canvasChild == null &&
              (_effectiveRepository == null || _activeView == null);
          final isWelcomeHubActive = _showWelcomeHubOverlay || isZeroState;
          final resolvedWorldName = _activeWorldName ??
              widget.workspaceManager?.currentSession?.name ??
              (_allNodes.isNotEmpty ? 'Crônicas de Vhal' : 'Bem-vindo');

          return CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                  () => _openCommandPalette(scopedContext),
              const SingleActivator(LogicalKeyboardKey.keyB, control: true):
                  _toggleExplorer,
              const SingleActivator(LogicalKeyboardKey.keyJ, control: true):
                  _toggleDrawer,
            },
            child: Focus(
              autofocus: true,
              child: Scaffold(
                body: LayoutBuilder(
                  builder: (context, constraints) {
                    final availableWidth = constraints.maxWidth;
                    // Se a janela for compacta (ex: 800px com ChatDrawer 360px aberto),
                    // garante espaço mínimo para o canvas central ocultando ou ajustando a sidebar.
                    final drawerW = _isDrawerOpen
                        ? ChatDrawer.expandedWidth
                        : ChatDrawer.collapsedWidth;
                    final canFitFullSidebar = availableWidth -
                            drawerW -
                            NodeExplorerSidebar.expandedWidth >=
                        220.0;
                    final showExplorer = _isExplorerOpen &&
                        (_hasExplicitExplorerOverride ||
                            availableWidth >= 900.0 ||
                            (!_isDrawerOpen && canFitFullSidebar));

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AsterismTopBar(
                          worldName: resolvedWorldName,
                          isExplorerOpen: _isExplorerOpen,
                          onToggleExplorer: _toggleExplorer,
                          onOpenCommandPalette: () =>
                              _openCommandPalette(scopedContext),
                          onGoWelcomeHub: () {
                            setState(() {
                              _showWelcomeHubOverlay = true;
                            });
                          },
                          onResetLayout: _resetDefaultLayout,
                          workspaceManager: widget.workspaceManager,
                          onWorkspaceSessionChanged: _handleSessionChanged,
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              if (showExplorer)
                                NodeExplorerSidebar(
                                  repository: _effectiveRepository,
                                  dispatcher: _effectiveDispatcher,
                                  workspaceManager: widget.workspaceManager,
                                  onOpenSettings: () =>
                                      _openSettingsDialog(scopedContext),
                                  onNodeActivated: (_) {
                                    if (_showWelcomeHubOverlay) {
                                      setState(() {
                                        _showWelcomeHubOverlay = false;
                                      });
                                    }
                                  },
                                ),
                              Expanded(
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: WorkspaceCanvas(
                                        repository: _effectiveRepository,
                                        dispatcher: _effectiveDispatcher,
                                        workspaceManager:
                                            widget.workspaceManager,
                                        onWorkspaceSessionChanged:
                                            _handleSessionChanged,
                                        child: _showWelcomeHubOverlay
                                            ? WelcomeHubView(
                                                workspaceManager:
                                                    widget.workspaceManager,
                                                repository:
                                                    _effectiveRepository,
                                                dispatcher:
                                                    _effectiveDispatcher,
                                                onSessionActivated:
                                                    _handleSessionChanged,
                                              )
                                            : widget.canvasChild,
                                      ),
                                    ),
                                    Positioned(
                                      left: 12.0,
                                      right: 12.0,
                                      bottom: 10.0,
                                      child: Center(
                                        child: FloatingUtilityDock(
                                          repository: _effectiveRepository,
                                          dispatcher: _effectiveDispatcher,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ChatDrawer(
                                isOpen: _isDrawerOpen,
                                onToggle: _toggleDrawer,
                                content: widget.drawerContent,
                                acpController: widget.acpController,
                              ),
                            ],
                          ),
                        ),
                        WorkspaceTaskbar(
                          isWelcomeHubActive: isWelcomeHubActive,
                          isAgentOpen: _isDrawerOpen,
                          selectedNode: selectedNode,
                          onSelectWelcomeTab: () {
                            setState(() {
                              _showWelcomeHubOverlay = !_showWelcomeHubOverlay;
                            });
                          },
                          onSelectAgentTab: _toggleDrawer,
                          onSelectVisualizerTab: () async {
                            setState(() {
                              _showWelcomeHubOverlay = false;
                            });
                            if (_activeView == null &&
                                _effectiveRepository != null) {
                              await _resetDefaultLayout();
                            }
                          },
                          onNewWindowTap: () {
                            showDialog<NodeEntity>(
                              context: scopedContext,
                              builder: (_) => QuickNodeDialog(
                                repository: _effectiveRepository,
                                dispatcher: _effectiveDispatcher,
                              ),
                            );
                          },
                        ),
                        WorkspaceStatusBar(
                          acpController: widget.acpController,
                          nodeCount: _allNodes.length,
                          wordCount: _computeWordCount(selectedNode),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
