import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';
import '../dialogs/quick_entity_dialogs.dart';
import '../layout/workspace_selection_scope.dart';

/// Paleta de Comandos Global (`Ctrl+K`) para busca em tempo real de nós, schemas e ações diretas.
class CommandPaletteDialog extends StatefulWidget {
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final AcpAgentController? acpController;
  final VoidCallback? onGoWelcomeHub;
  final VoidCallback? onOpenSettings;
  final ValueChanged<String>? onNodeSelected;

  const CommandPaletteDialog({
    super.key,
    this.repository,
    this.dispatcher,
    this.acpController,
    this.onGoWelcomeHub,
    this.onOpenSettings,
    this.onNodeSelected,
  });

  @override
  State<CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<CommandPaletteDialog> {
  final TextEditingController _searchController = TextEditingController();
  List<NodeEntity> _nodes = const [];
  List<SchemaDefinition> _schemas = const [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadEntities();
  }

  Future<void> _loadEntities([String? search]) async {
    final repo = widget.repository ?? widget.dispatcher?.repository;
    if (repo == null) return;

    final nodes = await repo.queryNodes(
      search:
          (search != null && search.trim().isNotEmpty) ? search.trim() : null,
    );
    final schemas = await repo.listSchemas();
    if (!mounted) return;
    setState(() {
      _nodes = nodes;
      _schemas = schemas;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String val) {
    setState(() {
      _query = val.trim().toLowerCase();
    });
    _loadEntities(val);
  }

  Future<void> _selectNodeAndFocus(NodeEntity node) async {
    final repo = widget.repository ?? widget.dispatcher?.repository;
    WorkspaceSelectionScope.readOf(context)?.selectNode(node.id);
    widget.onNodeSelected?.call(node.id);

    if (repo != null) {
      final activeView = await repo.getActiveView();
      if (activeView == null) {
        final now = DateTime.now();
        final tree = {
          'id': 'root_split_cmd',
          'type': 'split',
          'direction': 'horizontal',
          'ratio': 0.54,
          'children': [
            {
              'id': 'pane_graph_cmd',
              'type': 'graph_canvas',
              'title': 'Grafo de Constelação',
              'props': {'root_node_id': node.id},
            },
            {
              'id': 'pane_editor_cmd',
              'type': 'rich_buffer',
              'title': node.label,
              'props': {'node_id': node.id},
            },
          ],
        };
        await repo.upsertView(
          ViewDefinition(
            id: 'view_cmd_auto',
            name: 'Split Constelação',
            layoutTreeJson: jsonEncode(tree),
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    final repo = widget.repository ?? widget.dispatcher?.repository;
    final dispatcher = widget.dispatcher;

    final filteredSchemas = _schemas.where((s) {
      if (_query.isEmpty) return true;
      return s.label.toLowerCase().contains(_query) ||
          s.id.toLowerCase().contains(_query);
    }).toList();

    final directCommands = <_CommandActionItem>[
      _CommandActionItem(
        keyId: 'cmd_create_node',
        label: '＋ Criar Novo Nó',
        subtitle: 'Manipulação direta no grafo SQLite',
        onTap: () async {
          Navigator.of(context).pop();
          await showDialog<NodeEntity>(
            context: context,
            builder: (_) => QuickNodeDialog(
              repository: repo,
              dispatcher: dispatcher,
            ),
          );
        },
      ),
      _CommandActionItem(
        keyId: 'cmd_create_schema',
        label: '＋ Criar Novo Schema',
        subtitle: 'Schema Studio — Definir campos tipados',
        onTap: () async {
          Navigator.of(context).pop();
          await showDialog<SchemaDefinition>(
            context: context,
            builder: (_) => QuickSchemaDialog(
              repository: repo,
              dispatcher: dispatcher,
            ),
          );
        },
      ),
      _CommandActionItem(
        keyId: 'cmd_go_welcome_hub',
        label: '⌂ Ir para Bem-vindo (Welcome Hub)',
        subtitle: 'Alternar para a tela inicial de mundos e presets',
        onTap: () {
          Navigator.of(context).pop();
          widget.onGoWelcomeHub?.call();
        },
      ),
      _CommandActionItem(
        keyId: 'cmd_open_settings',
        label: '⚙ Abrir Configurações',
        subtitle: 'Runtimes ACP, Modelos e Preferências',
        onTap: () {
          Navigator.of(context).pop();
          widget.onOpenSettings?.call();
        },
      ),
      _CommandActionItem(
        keyId: 'cmd_undo_last',
        label: '↶ Desfazer última alteração (Undo)',
        subtitle: 'Reverte o último evento do EventSourcingManager',
        onTap: () async {
          Navigator.of(context).pop();
          await dispatcher?.eventSourcing.undo(steps: 1);
        },
      ),
      for (final skill in AcpSkillDefinition.defaultSkills)
        _CommandActionItem(
          keyId: 'cmd_skill_${skill.command}',
          label: '${skill.command} — ${skill.title}',
          subtitle: skill.description,
          onTap: () async {
            Navigator.of(context).pop();
            await widget.acpController?.sendUserMessage(skill.command);
          },
        ),
    ].where((cmd) {
      if (_query.isEmpty) return true;
      return cmd.label.toLowerCase().contains(_query) ||
          cmd.subtitle.toLowerCase().contains(_query);
    }).toList();

    return Dialog(
      key: const Key('command_palette_dialog'),
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520.0, maxHeight: 460.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14.0, 12.0, 14.0, 8.0),
              child: TextField(
                key: const Key('command_palette_search_input'),
                controller: _searchController,
                autofocus: true,
                style: TextStyle(fontSize: 13.5, color: palette.fg),
                decoration: InputDecoration(
                  hintText: 'Buscar nós, schemas e comandos…',
                  hintStyle: TextStyle(color: palette.muted, fontSize: 13.0),
                  prefixIcon: Icon(
                    Icons.search,
                    size: 18.0,
                    color: palette.muted,
                  ),
                  suffixIcon: Container(
                    margin: const EdgeInsets.symmetric(
                        vertical: 8.0, horizontal: 6.0),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6.0, vertical: 2.0),
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(4.0),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      'ESC',
                      style: TextStyle(
                        fontSize: 10.0,
                        fontFamily: AsterismTokens.monoFontFamily,
                        color: palette.muted,
                      ),
                    ),
                  ),
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: _onQueryChanged,
              ),
            ),
            Divider(height: 1.0, color: palette.border),
            Flexible(
              child: ListView(
                padding:
                    const EdgeInsets.symmetric(vertical: 6.0, horizontal: 8.0),
                shrinkWrap: true,
                children: [
                  if (_nodes.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8.0, 4.0, 8.0, 4.0),
                      child: Text(
                        'NÓS DO GRAFO (${_nodes.length})',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          color: palette.muted,
                        ),
                      ),
                    ),
                    for (final node in _nodes)
                      InkWell(
                        key: Key('command_palette_node_${node.id}'),
                        borderRadius: BorderRadius.circular(6.0),
                        onTap: () => _selectNodeAndFocus(node),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.0,
                            vertical: 6.0,
                          ),
                          child: Row(
                            children: [
                              Text(
                                node.schemaId == 'rune_schema' ? '◇' : '●',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: palette.accentText,
                                ),
                              ),
                              const SizedBox(width: 8.0),
                              Expanded(
                                child: Text(
                                  node.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: palette.fg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8.0),
                              Text(
                                node.id,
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
                  ],
                  if (filteredSchemas.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 4.0),
                      child: Text(
                        'SCHEMAS (${filteredSchemas.length})',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          color: palette.muted,
                        ),
                      ),
                    ),
                    for (final schema in filteredSchemas)
                      InkWell(
                        key: Key('command_palette_schema_${schema.id}'),
                        borderRadius: BorderRadius.circular(6.0),
                        onTap: () async {
                          Navigator.of(context).pop();
                          await showDialog<SchemaDefinition>(
                            context: context,
                            builder: (_) => QuickSchemaDialog(
                              repository: repo,
                              dispatcher: dispatcher,
                              existingSchema: schema,
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.0,
                            vertical: 6.0,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.schema_outlined,
                                size: 14.0,
                                color: palette.cyan,
                              ),
                              const SizedBox(width: 8.0),
                              Expanded(
                                child: Text(
                                  schema.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: palette.fg,
                                  ),
                                ),
                              ),
                              Text(
                                '${schema.fields.length} campos',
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
                  ],
                  if (directCommands.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 4.0),
                      child: Text(
                        'COMANDOS & SKILLS',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          color: palette.muted,
                        ),
                      ),
                    ),
                    for (final cmd in directCommands)
                      InkWell(
                        key: Key('command_palette_${cmd.keyId}'),
                        borderRadius: BorderRadius.circular(6.0),
                        onTap: cmd.onTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.0,
                            vertical: 6.0,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  cmd.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: palette.fg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8.0),
                              Flexible(
                                child: Text(
                                  cmd.subtitle,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.0,
                                    color: palette.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommandActionItem {
  final String keyId;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  const _CommandActionItem({
    required this.keyId,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });
}
