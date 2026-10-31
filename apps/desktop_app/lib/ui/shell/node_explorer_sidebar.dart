import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';
import '../dialogs/quick_entity_dialogs.dart';
import '../layout/workspace_selection_scope.dart';

/// Sidebar Esquerda (`248px`) de exploração direta de nós, schemas, views e perfil.
class NodeExplorerSidebar extends StatefulWidget {
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final WorkspaceManager? workspaceManager;
  final VoidCallback? onOpenSettings;
  final ValueChanged<String>? onNodeActivated;
  final bool groupNodesByFolder;

  static const double expandedWidth = 248.0;

  const NodeExplorerSidebar({
    super.key,
    this.repository,
    this.dispatcher,
    this.workspaceManager,
    this.onOpenSettings,
    this.onNodeActivated,
    this.groupNodesByFolder = true,
  });

  @override
  State<NodeExplorerSidebar> createState() => _NodeExplorerSidebarState();
}

class _NodeExplorerSidebarState extends State<NodeExplorerSidebar> {
  List<NodeEntity> _nodes = const [];
  StreamSubscription<List<NodeEntity>>? _nodesSub;
  final Set<String> _collapsedFolders = <String>{};

  static const List<String> _preferredFolderOrder = [
    'Personagens',
    'Locais',
    'Capítulos',
    'Runas',
    'Notas',
  ];

  GraphRepository? get _effectiveRepository =>
      widget.repository ??
      widget.dispatcher?.repository ??
      widget.workspaceManager?.currentSession?.repository;

  IpcCommandDispatcher? get _effectiveDispatcher =>
      widget.dispatcher ?? widget.workspaceManager?.currentSession?.dispatcher;

  @override
  void initState() {
    super.initState();
    _subscribeNodes();
  }

  @override
  void didUpdateWidget(covariant NodeExplorerSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.dispatcher != widget.dispatcher ||
        oldWidget.workspaceManager != widget.workspaceManager) {
      _nodesSub?.cancel();
      _subscribeNodes();
    }
  }

  void _subscribeNodes() {
    final repo = _effectiveRepository;
    if (repo == null) {
      _nodes = const [];
      return;
    }

    repo.queryNodes().then((initial) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _nodes = initial;
        });
      }
    });

    _nodesSub = repo.watchNodes().listen((updated) {
      if (mounted && _effectiveRepository == repo) {
        setState(() {
          _nodes = updated;
        });
      }
    });
  }

  @override
  void dispose() {
    _nodesSub?.cancel();
    super.dispose();
  }

  String _resolveFolderForNode(NodeEntity node) {
    if (widget.groupNodesByFolder) {
      for (final tag in node.tags) {
        if (tag.startsWith('folder:')) {
          final folder = tag.substring('folder:'.length).trim();
          if (folder.isNotEmpty) return folder;
        }
      }
    }
    if (node.schemaId != null && node.schemaId!.isNotEmpty) {
      switch (node.schemaId) {
        case 'character_schema':
          return 'Personagens';
        case 'location_schema':
          return 'Locais';
        case 'chapter_schema':
          return 'Capítulos';
        case 'rune_schema':
          return 'Runas';
        default:
          return node.schemaId!;
      }
    }
    return 'Geral';
  }

  String _glyphForNode(NodeEntity node, String folder) {
    if (node.schemaId == 'rune_schema' || folder == 'Runas') {
      return '◇';
    }
    if (node.schemaId == 'chapter_schema' || folder == 'Capítulos') {
      return '▤';
    }
    return '●';
  }

  Future<void> _handleNodeTap(NodeEntity node) async {
    WorkspaceSelectionScope.readOf(context)?.selectNode(node.id);
    widget.onNodeActivated?.call(node.id);

    final repo = _effectiveRepository;
    if (repo == null) return;

    final activeView = await repo.getActiveView();
    final now = DateTime.now();

    if (activeView == null) {
      final tree = {
        'id': 'root_split_explorer',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.54,
        'children': [
          {
            'id': 'pane_graph_explorer',
            'type': 'graph_canvas',
            'title': 'Grafo de Constelação',
            'props': {'root_node_id': node.id},
          },
          {
            'id': 'pane_editor_explorer',
            'type': 'rich_buffer',
            'title': node.label,
            'props': {'node_id': node.id},
          },
        ],
      };
      await repo.upsertView(
        ViewDefinition(
          id: 'view_explorer_auto',
          name: 'Split Constelação',
          layoutTreeJson: jsonEncode(tree),
          isActive: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      return;
    }

    // Se a view ativa possui um rich_buffer, aponta-o para o nó clicado
    try {
      final rawJson = activeView.layoutTreeJson.trim();
      if (rawJson.isNotEmpty && rawJson != '{}' && rawJson != 'null') {
        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        final rootNode = LayoutNode.fromJson(decoded);
        final updatedRoot = _updateFirstRichBufferNode(rootNode, node);
        if (updatedRoot != null) {
          await repo.upsertView(
            activeView.copyWith(
              layoutTreeJson: jsonEncode(updatedRoot.toJson()),
              updatedAt: now,
            ),
          );
        }
      }
    } catch (_) {}
  }

  LayoutNode? _updateFirstRichBufferNode(
      LayoutNode current, NodeEntity target) {
    if (current.type == 'rich_buffer') {
      final nextProps = Map<String, dynamic>.from(current.props)
        ..['node_id'] = target.id;
      return current.copyWith(
        title: target.label,
        props: nextProps,
      );
    }
    if (current.children.isEmpty) return null;

    var changed = false;
    final nextChildren = <LayoutNode>[];
    for (final child in current.children) {
      if (!changed) {
        final updatedChild = _updateFirstRichBufferNode(child, target);
        if (updatedChild != null) {
          nextChildren.add(updatedChild);
          changed = true;
          continue;
        }
      }
      nextChildren.add(child);
    }
    if (!changed) return null;
    return current.copyWith(children: nextChildren);
  }

  Future<void> _openCreateNodeDialog() async {
    final created = await showDialog<NodeEntity>(
      context: context,
      builder: (_) => QuickNodeDialog(
        repository: _effectiveRepository,
        dispatcher: _effectiveDispatcher,
      ),
    );
    if (created != null && mounted) {
      await _handleNodeTap(created);
    }
  }

  Future<void> _openCreateSchemaDialog() async {
    await showDialog<SchemaDefinition>(
      context: context,
      builder: (_) => QuickSchemaDialog(
        repository: _effectiveRepository,
        dispatcher: _effectiveDispatcher,
      ),
    );
  }

  Future<void> _openViewManagerDialog() async {
    final selectedNodeId =
        WorkspaceSelectionScope.readOf(context)?.selectedNodeId;
    await showDialog<ViewDefinition>(
      context: context,
      builder: (_) => QuickViewManagerDialog(
        repository: _effectiveRepository,
        dispatcher: _effectiveDispatcher,
        selectedNodeId: selectedNodeId,
      ),
    );
  }

  Future<void> _activateGlobalGraphView() async {
    final repo = _effectiveRepository;
    if (repo == null) return;
    final now = DateTime.now();
    final tree = {
      'id': 'root_global_graph',
      'type': 'graph_canvas',
      'title': 'Grafo Global',
      'props': <String, dynamic>{},
    };
    await repo.upsertView(
      ViewDefinition(
        id: 'view_global_graph',
        name: 'Grafo Global',
        layoutTreeJson: jsonEncode(tree),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.setActiveView('view_global_graph');
  }

  String _formatDbFootprint() {
    final session = widget.workspaceManager?.currentSession;
    if (session != null) {
      try {
        final f = File(session.dbPath);
        if (f.existsSync()) {
          final kb = f.lengthSync() / 1024.0;
          if (kb < 1024.0) {
            return '.asterism.db · ${kb.toStringAsFixed(1)} KB';
          }
          return '.asterism.db · ${(kb / 1024.0).toStringAsFixed(1)} MB';
        }
      } catch (_) {}
    }
    return '.asterism.db · 4.2 MB';
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    final selectedNodeId =
        WorkspaceSelectionScope.maybeOf(context)?.selectedNodeId;

    final grouped = <String, List<NodeEntity>>{};
    for (final node in _nodes) {
      final folder = _resolveFolderForNode(node);
      grouped.putIfAbsent(folder, () => <NodeEntity>[]).add(node);
    }

    final sortedFolders = grouped.keys.toList()
      ..sort((a, b) {
        final idxA = _preferredFolderOrder.indexOf(a);
        final idxB = _preferredFolderOrder.indexOf(b);
        if (idxA != -1 && idxB != -1) return idxA.compareTo(idxB);
        if (idxA != -1) return -1;
        if (idxB != -1) return 1;
        return a.compareTo(b);
      });

    return Container(
      key: const Key('node_explorer_sidebar'),
      width: NodeExplorerSidebar.expandedWidth,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          right: BorderSide(color: palette.border, width: 1.0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cabeçalho: EXPLORADOR DE NÓS + Botões Diretos (+ Nó, + Schema)
          Container(
            padding: const EdgeInsets.fromLTRB(12.0, 10.0, 8.0, 8.0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'EXPLORADOR DE NÓS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: palette.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 4.0),
                InkWell(
                  key: const Key('explorer_add_node_button'),
                  borderRadius: BorderRadius.circular(4.0),
                  onTap: _openCreateNodeDialog,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6.0,
                      vertical: 3.0,
                    ),
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(4.0),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      '＋ Nó',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: palette.fg,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4.0),
                InkWell(
                  key: const Key('explorer_add_schema_button'),
                  borderRadius: BorderRadius.circular(4.0),
                  onTap: _openCreateSchemaDialog,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6.0,
                      vertical: 3.0,
                    ),
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(4.0),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      '＋ Schema',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: palette.accentText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Árvore de Nós e Pastas
          Expanded(
            child: ListView(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4.0,
                    vertical: 4.0,
                  ),
                  child: Row(
                    children: [
                      Text(
                        '▾ 📁 ',
                        style: TextStyle(fontSize: 12.0, color: palette.muted),
                      ),
                      Expanded(
                        child: Text(
                          'Mundo',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: palette.fg,
                          ),
                        ),
                      ),
                      Text(
                        '${_nodes.length}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontFamily: AsterismTokens.monoFontFamily,
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_nodes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16.0, 8.0, 8.0, 8.0),
                    child: Text(
                      'Nenhum nó neste mundo. Clique em "＋ Nó" acima.',
                      style: TextStyle(fontSize: 11.5, color: palette.muted),
                    ),
                  )
                else
                  for (final folder in sortedFolders) ...[
                    InkWell(
                      key: Key('explorer_folder_$folder'),
                      borderRadius: BorderRadius.circular(5.0),
                      onTap: () {
                        setState(() {
                          if (_collapsedFolders.contains(folder)) {
                            _collapsedFolders.remove(folder);
                          } else {
                            _collapsedFolders.add(folder);
                          }
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12.0, 5.0, 6.0, 5.0),
                        child: Row(
                          children: [
                            Text(
                              _collapsedFolders.contains(folder) ? '▸' : '▾',
                              style: TextStyle(
                                fontSize: 11.0,
                                color: palette.muted,
                              ),
                            ),
                            const SizedBox(width: 6.0),
                            Expanded(
                              child: Text(
                                folder,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w500,
                                  color: palette.fg,
                                ),
                              ),
                            ),
                            Text(
                              '${grouped[folder]!.length}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontFamily: AsterismTokens.monoFontFamily,
                                color: palette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!_collapsedFolders.contains(folder))
                      for (final node in grouped[folder]!)
                        Padding(
                          padding:
                              const EdgeInsets.only(left: 18.0, bottom: 2.0),
                          child: InkWell(
                            key: Key('explorer_node_item_${node.id}'),
                            borderRadius: BorderRadius.circular(6.0),
                            onTap: () => _handleNodeTap(node),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8.0,
                                vertical: 5.0,
                              ),
                              decoration: BoxDecoration(
                                color: selectedNodeId == node.id
                                    ? palette.selected
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(6.0),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    _glyphForNode(node, folder),
                                    style: TextStyle(
                                      fontSize: 11.0,
                                      color: selectedNodeId == node.id
                                          ? palette.accentText
                                          : palette.muted,
                                    ),
                                  ),
                                  const SizedBox(width: 6.0),
                                  Expanded(
                                    child: Text(
                                      node.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.0,
                                        fontWeight: selectedNodeId == node.id
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: selectedNodeId == node.id
                                            ? palette.fg
                                            : palette.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                  ],
              ],
            ),
          ),

          // Seção Inferior de Atalhos (Schema Studio, Gerenciador de Views, Grafo Global)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: palette.border, width: 1.0),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SidebarShortcutButton(
                  buttonKey: const Key('explorer_schema_studio_button'),
                  glyph: '❖',
                  label: 'Schema Studio',
                  palette: palette,
                  onTap: _openCreateSchemaDialog,
                ),
                _SidebarShortcutButton(
                  buttonKey: const Key('explorer_view_manager_button'),
                  glyph: '◫',
                  label: 'Gerenciador de Views',
                  palette: palette,
                  onTap: _openViewManagerDialog,
                ),
                _SidebarShortcutButton(
                  buttonKey: const Key('explorer_global_graph_button'),
                  glyph: '◎',
                  label: 'Grafo Global',
                  palette: palette,
                  onTap: _activateGlobalGraphView,
                ),
              ],
            ),
          ),

          // Rodapé: Configurações & Perfil
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: palette.border, width: 1.0),
              ),
            ),
            child: InkWell(
              key: const Key('explorer_settings_profile_button'),
              onTap: widget.onOpenSettings,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10.0,
                  vertical: 8.0,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28.0,
                      height: 28.0,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: palette.accent,
                        borderRadius: BorderRadius.circular(7.0),
                      ),
                      child: const Text(
                        'PH',
                        style: TextStyle(
                          fontSize: 11.0,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Configurações & Perfil',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.0,
                              fontWeight: FontWeight.w500,
                              color: palette.fg,
                            ),
                          ),
                          Text(
                            _formatDbFootprint(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontFamily: AsterismTokens.monoFontFamily,
                              fontFamilyFallback:
                                  AsterismTokens.monoFontFamilyFallback,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarShortcutButton extends StatelessWidget {
  final Key buttonKey;
  final String glyph;
  final String label;
  final AsterismPalette palette;
  final VoidCallback onTap;

  const _SidebarShortcutButton({
    required this.buttonKey,
    required this.glyph,
    required this.label,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      borderRadius: BorderRadius.circular(6.0),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 5.0),
        child: Row(
          children: [
            Text(
              glyph,
              style: TextStyle(fontSize: 12.0, color: palette.accentText),
            ),
            const SizedBox(width: 8.0),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.0, color: palette.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
