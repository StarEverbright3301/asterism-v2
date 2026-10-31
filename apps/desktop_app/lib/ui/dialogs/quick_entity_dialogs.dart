import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';

/// Diálogo de criação/edição direta de um Nó (`＋ Nó`) sem precisar do Agente.
class QuickNodeDialog extends StatefulWidget {
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final NodeEntity? existingNode;

  const QuickNodeDialog({
    super.key,
    this.repository,
    this.dispatcher,
    this.existingNode,
  });

  @override
  State<QuickNodeDialog> createState() => _QuickNodeDialogState();
}

class _QuickNodeDialogState extends State<QuickNodeDialog> {
  late final TextEditingController _labelController;
  late final TextEditingController _folderController;
  late final TextEditingController _contentController;
  String? _selectedSchemaId;
  List<SchemaDefinition> _schemas = const [];
  bool _isSaving = false;
  String? _errorText;

  static const List<String> _suggestedFolders = [
    'Personagens',
    'Locais',
    'Capítulos',
    'Runas',
    'Notas',
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingNode;
    _labelController = TextEditingController(text: existing?.label ?? '');
    String initialFolder = 'Personagens';
    if (existing != null) {
      for (final tag in existing.tags) {
        if (tag.startsWith('folder:')) {
          initialFolder = tag.substring('folder:'.length);
          break;
        }
      }
    }
    _folderController = TextEditingController(text: initialFolder);
    _contentController = TextEditingController(text: existing?.contentMd ?? '');
    _selectedSchemaId = existing?.schemaId;
    _loadSchemas();
  }

  Future<void> _loadSchemas() async {
    final repo = widget.repository ?? widget.dispatcher?.repository;
    if (repo == null) return;
    final schemas = await repo.listSchemas();
    if (!mounted) return;
    setState(() {
      _schemas = schemas;
    });
  }

  @override
  void dispose() {
    _labelController.dispose();
    _folderController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  String _slugifyId(String label) {
    final slug = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'node' : slug;
    return '${base}_${DateTime.now().millisecondsSinceEpoch % 100000}';
  }

  Future<void> _handleSave() async {
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      setState(() {
        _errorText = 'O nome (label) do nó é obrigatório.';
      });
      return;
    }

    final repo = widget.repository ?? widget.dispatcher?.repository;
    final dispatcher = widget.dispatcher;
    if (repo == null && dispatcher == null) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final folder = _folderController.text.trim();
      final tags = <String>[
        if (folder.isNotEmpty) 'folder:$folder',
      ];
      if (widget.existingNode != null) {
        for (final t in widget.existingNode!.tags) {
          if (!t.startsWith('folder:') && !tags.contains(t)) {
            tags.add(t);
          }
        }
      }

      final nodeId = widget.existingNode?.id ?? _slugifyId(label);
      final contentMd = _contentController.text.trim().isEmpty
          ? '# $label\n'
          : _contentController.text;

      // Prepare default data satisfying required schema fields if needed
      final data = Map<String, dynamic>.from(
        widget.existingNode?.data ?? const <String, dynamic>{},
      );
      if (_selectedSchemaId != null && repo != null) {
        final schema = await repo.getSchema(_selectedSchemaId!);
        if (schema != null) {
          for (final field in schema.fields.values) {
            if (field.required && !data.containsKey(field.name)) {
              switch (field.type) {
                case FieldType.string:
                case FieldType.text:
                case FieldType.enumType:
                case FieldType.imageUri:
                case FieldType.nodeRef:
                  data[field.name] = '';
                  break;
                case FieldType.number:
                case FieldType.timePoint:
                  data[field.name] = 0;
                  break;
                case FieldType.boolean:
                  data[field.name] = false;
                  break;
                case FieldType.svgPath:
                  data[field.name] = 'M 10 10 L 90 90';
                  break;
              }
            }
          }
        }
      }

      final now = DateTime.now();
      final node = NodeEntity(
        id: nodeId,
        schemaId: _selectedSchemaId,
        label: label,
        tags: tags,
        data: data,
        contentMd: contentMd,
        createdAt: widget.existingNode?.createdAt ?? now,
        updatedAt: now,
      );

      if (dispatcher != null) {
        final res = await dispatcher.dispatch(
          CommandRequest(
            id: 'quick_node_$nodeId',
            domain: 'node',
            action: 'upsert',
            payload: {
              'id': node.id,
              'schema_id': node.schemaId,
              'label': node.label,
              'tags': node.tags,
              'data': node.data,
              'content_md': node.contentMd,
            },
          ),
        );
        if (!res.ok) {
          setState(() {
            _errorText = res.error ?? 'Erro ao salvar nó.';
            _isSaving = false;
          });
          return;
        }
      } else if (repo != null) {
        await repo.upsertNode(node);
      }

      if (!mounted) return;
      Navigator.of(context).pop(node);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.toString();
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);

    return Dialog(
      key: const Key('quick_node_dialog'),
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.existingNode == null
                      ? 'Criar Novo Nó'
                      : 'Editar Nó (${widget.existingNode!.id})',
                  style: TextStyle(
                    fontSize: 15.0,
                    fontWeight: FontWeight.w600,
                    color: palette.fg,
                  ),
                ),
                const SizedBox(height: 12.0),
                if (_errorText != null) ...[
                  Container(
                    padding: const EdgeInsets.all(8.0),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6.0),
                      border: Border.all(color: Colors.redAccent),
                    ),
                    child: Text(
                      _errorText!,
                      style: TextStyle(fontSize: 12.0, color: palette.fg),
                    ),
                  ),
                  const SizedBox(height: 10.0),
                ],
                TextField(
                  key: const Key('quick_node_label_input'),
                  controller: _labelController,
                  autofocus: true,
                  style: TextStyle(fontSize: 13.0, color: palette.fg),
                  decoration: const InputDecoration(
                    labelText: 'Nome / Label do Nó',
                    hintText: 'Ex: Lyra Vhal, Ilha Serrana...',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10.0),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        key: const Key('quick_node_schema_dropdown'),
                        initialValue:
                            _schemas.any((s) => s.id == _selectedSchemaId)
                                ? _selectedSchemaId
                                : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Schema (opcional)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Sem Schema'),
                          ),
                          ..._schemas.map(
                            (s) => DropdownMenuItem<String?>(
                              value: s.id,
                              child: Text(
                                '${s.label} (${s.id})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          setState(() {
                            _selectedSchemaId = val;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10.0),
                    Expanded(
                      child: TextField(
                        key: const Key('quick_node_folder_input'),
                        controller: _folderController,
                        style: TextStyle(fontSize: 13.0, color: palette.fg),
                        decoration: const InputDecoration(
                          labelText: 'Pasta',
                          hintText: 'Personagens, Locais...',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6.0),
                Wrap(
                  spacing: 6.0,
                  runSpacing: 4.0,
                  children: _suggestedFolders.map((folder) {
                    return ActionChip(
                      label: Text(
                        folder,
                        style: const TextStyle(fontSize: 11.0),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() {
                          _folderController.text = folder;
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10.0),
                TextField(
                  key: const Key('quick_node_content_input'),
                  controller: _contentController,
                  maxLines: 4,
                  minLines: 2,
                  style: TextStyle(fontSize: 12.5, color: palette.fg),
                  decoration: const InputDecoration(
                    labelText: 'Conteúdo Markdown',
                    hintText: '# Descrição e notas...',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14.0),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('quick_node_cancel_button'),
                      onPressed:
                          _isSaving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                    const SizedBox(width: 8.0),
                    FilledButton(
                      key: const Key('quick_node_save_button'),
                      onPressed: _isSaving ? null : _handleSave,
                      child: const Text('Salvar Nó'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Diálogo de criação/edição direta de um Schema (`＋ Schema` / `Schema Studio`).
class QuickSchemaDialog extends StatefulWidget {
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final SchemaDefinition? existingSchema;

  const QuickSchemaDialog({
    super.key,
    this.repository,
    this.dispatcher,
    this.existingSchema,
  });

  @override
  State<QuickSchemaDialog> createState() => _QuickSchemaDialogState();
}

class _QuickSchemaDialogState extends State<QuickSchemaDialog> {
  late final TextEditingController _idController;
  late final TextEditingController _labelController;
  late final TextEditingController _fieldsSpecController;
  List<SchemaDefinition> _existingSchemas = const [];
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingSchema;
    _idController = TextEditingController(text: existing?.id ?? '');
    _labelController = TextEditingController(text: existing?.label ?? '');
    if (existing != null && existing.fields.isNotEmpty) {
      final spec = existing.fields.values
          .map((f) => '${f.name}:${f.type.value}')
          .join(', ');
      _fieldsSpecController = TextEditingController(text: spec);
    } else {
      _fieldsSpecController = TextEditingController(
        text: 'role:string, power:number',
      );
    }
    _loadSchemas();
  }

  Future<void> _loadSchemas() async {
    final repo = widget.repository ?? widget.dispatcher?.repository;
    if (repo == null) return;
    final list = await repo.listSchemas();
    if (!mounted) return;
    setState(() {
      _existingSchemas = list;
    });
  }

  @override
  void dispose() {
    _idController.dispose();
    _labelController.dispose();
    _fieldsSpecController.dispose();
    super.dispose();
  }

  String _slugifySchemaId(String label) {
    final slug = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return slug.isEmpty ? 'custom_schema' : '${slug}_schema';
  }

  Map<String, FieldDefinition> _parseFields(String spec) {
    final result = <String, FieldDefinition>{};
    final parts = spec.split(',');
    for (final rawPart in parts) {
      final trimmed = rawPart.trim();
      if (trimmed.isEmpty) continue;
      final segments = trimmed.split(':');
      final fieldName = segments.first.trim();
      if (fieldName.isEmpty) continue;
      final typeWire =
          segments.length > 1 ? segments[1].trim().toLowerCase() : 'string';
      FieldType type;
      try {
        type = FieldType.fromString(typeWire);
      } catch (_) {
        type = FieldType.string;
      }
      result[fieldName] = FieldDefinition(name: fieldName, type: type);
    }
    return result;
  }

  Future<void> _handleSave() async {
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      setState(() {
        _errorText = 'O nome do Schema é obrigatório.';
      });
      return;
    }

    final rawId = _idController.text.trim();
    final schemaId = rawId.isNotEmpty ? rawId : _slugifySchemaId(label);
    final fields = _parseFields(_fieldsSpecController.text);

    final repo = widget.repository ?? widget.dispatcher?.repository;
    final dispatcher = widget.dispatcher;

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final now = DateTime.now();
      final schema = SchemaDefinition(
        id: schemaId,
        label: label,
        fields: fields,
        createdAt: widget.existingSchema?.createdAt ?? now,
        updatedAt: now,
      );

      if (dispatcher != null) {
        final res = await dispatcher.dispatch(
          CommandRequest(
            id: 'quick_schema_$schemaId',
            domain: 'schema',
            action: 'upsert',
            payload: {
              'id': schema.id,
              'label': schema.label,
              'fields': schema.fields.map((k, v) => MapEntry(k, v.toJson())),
            },
          ),
        );
        if (!res.ok) {
          setState(() {
            _errorText = res.error ?? 'Erro ao salvar schema.';
            _isSaving = false;
          });
          return;
        }
      } else if (repo != null) {
        await repo.upsertSchema(schema);
      }

      if (!mounted) return;
      Navigator.of(context).pop(schema);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.toString();
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);

    return Dialog(
      key: const Key('quick_schema_dialog'),
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Schema Studio — Criar / Editar Schema',
                  style: TextStyle(
                    fontSize: 15.0,
                    fontWeight: FontWeight.w600,
                    color: palette.fg,
                  ),
                ),
                const SizedBox(height: 12.0),
                if (_errorText != null) ...[
                  Container(
                    padding: const EdgeInsets.all(8.0),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6.0),
                      border: Border.all(color: Colors.redAccent),
                    ),
                    child: Text(
                      _errorText!,
                      style: TextStyle(fontSize: 12.0, color: palette.fg),
                    ),
                  ),
                  const SizedBox(height: 10.0),
                ],
                TextField(
                  key: const Key('quick_schema_label_input'),
                  controller: _labelController,
                  autofocus: true,
                  style: TextStyle(fontSize: 13.0, color: palette.fg),
                  decoration: const InputDecoration(
                    labelText: 'Nome do Schema',
                    hintText: 'Ex: Personagem, Facção, Runa...',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10.0),
                TextField(
                  key: const Key('quick_schema_id_input'),
                  controller: _idController,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontFamily: AsterismTokens.monoFontFamily,
                    color: palette.fg,
                  ),
                  decoration: const InputDecoration(
                    labelText:
                        'ID do Schema (opcional — gerado automaticamente)',
                    hintText: 'Ex: character_schema',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10.0),
                TextField(
                  key: const Key('quick_schema_fields_input'),
                  controller: _fieldsSpecController,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontFamily: AsterismTokens.monoFontFamily,
                    color: palette.fg,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Campos (nome:tipo separados por vírgula)',
                    hintText: 'nome:string, poder:number, glifo:svg_path',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_existingSchemas.isNotEmpty) ...[
                  const SizedBox(height: 12.0),
                  Text(
                    'Schemas Existentes (${_existingSchemas.length}):',
                    style: TextStyle(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w600,
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 4.0),
                  Wrap(
                    spacing: 6.0,
                    runSpacing: 4.0,
                    children: _existingSchemas.map((s) {
                      return ActionChip(
                        key: Key('quick_schema_existing_${s.id}'),
                        label: Text(
                          '${s.label} (${s.fields.length})',
                          style: const TextStyle(fontSize: 11.0),
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() {
                            _idController.text = s.id;
                            _labelController.text = s.label;
                            _fieldsSpecController.text = s.fields.values
                                .map((f) => '${f.name}:${f.type.value}')
                                .join(', ');
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 14.0),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('quick_schema_cancel_button'),
                      onPressed:
                          _isSaving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                    const SizedBox(width: 8.0),
                    FilledButton(
                      key: const Key('quick_schema_save_button'),
                      onPressed: _isSaving ? null : _handleSave,
                      child: const Text('Salvar Schema'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Diálogo de gerenciamento de Views (`Gerenciador de Views`).
class QuickViewManagerDialog extends StatefulWidget {
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final String? selectedNodeId;

  const QuickViewManagerDialog({
    super.key,
    this.repository,
    this.dispatcher,
    this.selectedNodeId,
  });

  @override
  State<QuickViewManagerDialog> createState() => _QuickViewManagerDialogState();
}

class _QuickViewManagerDialogState extends State<QuickViewManagerDialog> {
  List<ViewDefinition> _views = const [];
  final TextEditingController _nameController =
      TextEditingController(text: 'Split Constelação + Editor');

  @override
  void initState() {
    super.initState();
    _loadViews();
  }

  Future<void> _loadViews() async {
    final repo = widget.repository ?? widget.dispatcher?.repository;
    if (repo == null) return;
    final list = await repo.listViews();
    if (!mounted) return;
    setState(() {
      _views = list;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _createPresetView(String presetType) async {
    final repo = widget.repository ?? widget.dispatcher?.repository;
    if (repo == null) return;

    final nodes = await repo.queryNodes();
    final targetNodeId =
        widget.selectedNodeId ?? (nodes.isNotEmpty ? nodes.first.id : null);

    Map<String, dynamic> tree;
    String viewName = _nameController.text.trim().isEmpty
        ? 'Nova View'
        : _nameController.text.trim();

    if (presetType == 'graph') {
      viewName = 'Grafo Global';
      tree = {
        'id': 'root_graph_view',
        'type': 'graph_canvas',
        'title': 'Grafo de Constelação',
        'props': <String, dynamic>{},
      };
    } else if (presetType == 'editor' && targetNodeId != null) {
      viewName = 'Editor Imersivo';
      tree = {
        'id': 'root_editor_view',
        'type': 'rich_buffer',
        'title': 'Editor Markdown',
        'props': {'node_id': targetNodeId},
      };
    } else {
      tree = {
        'id': 'root_split_view',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.54,
        'children': [
          {
            'id': 'pane_graph_left',
            'type': 'graph_canvas',
            'title': 'Grafo de Constelação',
            'props': <String, dynamic>{},
          },
          if (targetNodeId != null)
            {
              'id': 'pane_editor_right',
              'type': 'rich_buffer',
              'title': 'Editor Markdown',
              'props': {'node_id': targetNodeId},
            }
          else
            {
              'id': 'pane_graph_right',
              'type': 'graph_canvas',
              'title': 'Subgrafo',
              'props': <String, dynamic>{},
            },
        ],
      };
    }

    final now = DateTime.now();
    final viewId = 'view_${now.millisecondsSinceEpoch}';
    final view = ViewDefinition(
      id: viewId,
      name: viewName,
      layoutTreeJson: jsonEncode(tree),
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    await repo.upsertView(view);
    await repo.setActiveView(viewId);

    if (!mounted) return;
    Navigator.of(context).pop(view);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    final repo = widget.repository ?? widget.dispatcher?.repository;

    return Dialog(
      key: const Key('quick_view_manager_dialog'),
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
        side: BorderSide(color: palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Gerenciador de Views',
                style: TextStyle(
                  fontSize: 15.0,
                  fontWeight: FontWeight.w600,
                  color: palette.fg,
                ),
              ),
              const SizedBox(height: 10.0),
              if (_views.isNotEmpty) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160.0),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _views.length,
                    itemBuilder: (context, idx) {
                      final v = _views[idx];
                      return ListTile(
                        key: Key('view_manager_item_${v.id}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          v.isActive
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 16.0,
                          color: v.isActive ? palette.accent : palette.muted,
                        ),
                        title: Text(
                          v.name,
                          style: TextStyle(fontSize: 12.5, color: palette.fg),
                        ),
                        subtitle: Text(
                          v.id,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontFamily: AsterismTokens.monoFontFamily,
                            color: palette.muted,
                          ),
                        ),
                        onTap: () async {
                          await repo?.setActiveView(v.id);
                          if (context.mounted) {
                            Navigator.of(context).pop(v);
                          }
                        },
                      );
                    },
                  ),
                ),
                const Divider(),
              ],
              Text(
                'Criar Nova View Rápida:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 8.0),
              Wrap(
                spacing: 8.0,
                runSpacing: 8.0,
                children: [
                  OutlinedButton(
                    key: const Key('view_manager_create_split_button'),
                    onPressed: () => _createPresetView('split'),
                    child: const Text('◫ Split Grafo + Editor'),
                  ),
                  OutlinedButton(
                    key: const Key('view_manager_create_graph_button'),
                    onPressed: () => _createPresetView('graph'),
                    child: const Text('◎ Grafo Global'),
                  ),
                ],
              ),
              const SizedBox(height: 12.0),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Fechar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
