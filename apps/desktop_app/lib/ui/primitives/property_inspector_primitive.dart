import 'dart:async';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../layout/workspace_selection_scope.dart';
import 'svg_path_preview.dart';

/// Gerador dinâmico de formulários para inspeção e edição de dados de nós
/// com base nas definições formais de [SchemaDefinition].
class PropertyInspectorPrimitive extends StatefulWidget {
  final String nodeId;
  final GraphRepository? repository;
  final bool followSelection;

  const PropertyInspectorPrimitive({
    super.key,
    required this.nodeId,
    this.repository,
    this.followSelection = true,
  });

  @override
  State<PropertyInspectorPrimitive> createState() =>
      _PropertyInspectorPrimitiveState();
}

class _PropertyInspectorPrimitiveState
    extends State<PropertyInspectorPrimitive> {
  late String _activeNodeId;
  NodeEntity? _node;
  SchemaDefinition? _schema;
  List<NodeEntity> _availableNodes = const [];
  StreamSubscription<List<NodeEntity>>? _nodesSubscription;
  final Map<String, TextEditingController> _fieldControllers = {};

  TextEditingController _getControllerForField(
      String fieldName, dynamic value) {
    final strVal = value?.toString() ?? '';
    final existing = _fieldControllers[fieldName];
    if (existing == null) {
      final ctrl = TextEditingController(text: strVal);
      _fieldControllers[fieldName] = ctrl;
      return ctrl;
    } else {
      if (existing.text != strVal) {
        existing.text = strVal;
      }
      return existing;
    }
  }

  @override
  void initState() {
    super.initState();
    _activeNodeId = widget.nodeId;
    _loadNodeAndSchema();
    _listenToNodes();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.followSelection) {
      final selectedId =
          WorkspaceSelectionScope.maybeOf(context)?.selectedNodeId;
      if (selectedId != null && selectedId != _activeNodeId) {
        _activeNodeId = selectedId;
        for (final c in _fieldControllers.values) {
          c.dispose();
        }
        _fieldControllers.clear();
        _loadNodeAndSchema();
      }
    }
  }

  @override
  void didUpdateWidget(covariant PropertyInspectorPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.nodeId != oldWidget.nodeId ||
        widget.repository != oldWidget.repository) {
      _activeNodeId = widget.nodeId;
      for (final c in _fieldControllers.values) {
        c.dispose();
      }
      _fieldControllers.clear();
      _nodesSubscription?.cancel();
      _loadNodeAndSchema();
      _listenToNodes();
    }
  }

  @override
  void dispose() {
    _nodesSubscription?.cancel();
    for (final c in _fieldControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadNodeAndSchema() async {
    final repo = widget.repository;
    if (repo == null) return;

    final targetId = _activeNodeId;
    final node = await repo.getNode(targetId);
    if (node != null && mounted && _activeNodeId == targetId) {
      SchemaDefinition? schema;
      if (node.schemaId != null) {
        schema = await repo.getSchema(node.schemaId!);
      }

      final allNodes = await repo.queryNodes();

      if (mounted && _activeNodeId == targetId) {
        setState(() {
          _node = node;
          _schema = schema;
          _availableNodes = allNodes;
        });
      }
    }
  }

  void _listenToNodes() {
    final repo = widget.repository;
    if (repo == null) return;

    _nodesSubscription = repo.watchNodes().listen((nodes) async {
      if (!mounted) return;
      _availableNodes = nodes;

      for (final n in nodes) {
        if (n.id == _activeNodeId) {
          if (_node == null || _node!.schemaId != n.schemaId) {
            SchemaDefinition? newSchema;
            if (n.schemaId != null) {
              newSchema = await repo.getSchema(n.schemaId!);
            }
            if (mounted) {
              setState(() {
                _node = n;
                _schema = newSchema;
              });
            }
          } else {
            if (mounted) {
              setState(() {
                _node = n;
              });
            }
          }
          break;
        }
      }
    });
  }

  Future<void> _patchField(String fieldName, dynamic value) async {
    final repo = widget.repository;
    if (repo == null) return;

    await repo.patchNode(_activeNodeId, {fieldName: value});
  }

  Future<void> _updateLabel(String newLabel) async {
    final repo = widget.repository;
    final current = _node;
    if (repo == null || current == null) return;

    if (current.label != newLabel) {
      final updated = current.copyWith(
        label: newLabel,
        updatedAt: DateTime.now(),
      );
      await repo.upsertNode(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF14171D) : const Color(0xFFFFFFFF);
    final borderColor =
        isDark ? const Color(0xFF282D37) : const Color(0xFFE5E7EB);
    final textColor =
        isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2937);

    final node = _node;
    if (node == null) {
      return Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: const Center(
          child: CircularProgressIndicator(strokeWidth: 2.0),
        ),
      );
    }

    final schema = _schema;
    final fields = schema?.fields.values.toList() ?? const <FieldDefinition>[];

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Cabeçalho do Nó: Título/Label e ID
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: Key('inspector_label_$_activeNodeId'),
                  initialValue: node.label,
                  style: TextStyle(
                    fontSize: 16.0,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Rótulo / Nome do Nó',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onFieldSubmitted: _updateLabel,
                ),
              ),
              const SizedBox(width: 12.0),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1F2937)
                      : const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(4.0),
                ),
                child: Text(
                  node.schemaId ?? 'sem-schema',
                  style: const TextStyle(
                    fontSize: 11.0,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF2E5BFF),
                  ),
                ),
              ),
            ],
          ),

          // Tags
          if (node.tags.isNotEmpty) ...[
            const SizedBox(height: 10.0),
            Wrap(
              spacing: 6.0,
              runSpacing: 4.0,
              children: [
                for (final tag in node.tags)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '#$tag',
                      style: const TextStyle(fontSize: 11.0),
                    ),
                  ),
              ],
            ),
          ],

          const SizedBox(height: 16.0),
          Divider(color: borderColor, height: 1.0),
          const SizedBox(height: 16.0),

          // Campos formais do Schema
          if (fields.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0),
              child: Center(
                child: Text(
                  'Nenhum campo estruturado para este nó.',
                  style: TextStyle(
                    fontSize: 13.0,
                    color: isDark
                        ? const Color(0xFF9CA3AF)
                        : const Color(0xFF6B7280),
                  ),
                ),
              ),
            )
          else
            for (final fieldDef in fields) ...[
              _buildFieldWidget(fieldDef, node.data[fieldDef.name], isDark),
              const SizedBox(height: 16.0),
            ],
        ],
      ),
    );
  }

  Widget _buildFieldWidget(
      FieldDefinition fieldDef, dynamic currentValue, bool isDark) {
    final fieldName = fieldDef.name;
    final fieldKey = Key('inspector_field_${_activeNodeId}_$fieldName');

    switch (fieldDef.type) {
      case FieldType.string:
      case FieldType.text:
      case FieldType.timePoint:
      case FieldType.imageUri:
        final controller = _getControllerForField(fieldName, currentValue);
        return TextFormField(
          key: fieldKey,
          controller: controller,
          decoration: InputDecoration(
            labelText: fieldName,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (val) => _patchField(fieldName, val),
        );

      case FieldType.number:
        final controller = _getControllerForField(fieldName, currentValue);
        return TextFormField(
          key: fieldKey,
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: fieldName,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (val) {
            final parsed = num.tryParse(val);
            if (parsed != null) {
              _patchField(fieldName, parsed);
            }
          },
        );

      case FieldType.boolean:
        final boolVal = currentValue == true;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              fieldName,
              style: const TextStyle(
                fontSize: 13.0,
                fontWeight: FontWeight.w500,
              ),
            ),
            Switch(
              key: fieldKey,
              value: boolVal,
              onChanged: (val) {
                _patchField(fieldName, val);
              },
            ),
          ],
        );

      case FieldType.enumType:
        final options = fieldDef.enumOptions ?? const <String>[];
        if (options.isEmpty) {
          return TextFormField(
            key: fieldKey,
            initialValue: currentValue?.toString() ?? '',
            decoration: InputDecoration(
              labelText: fieldName,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: (val) => _patchField(fieldName, val),
          );
        }

        final selectedVal = options.contains(currentValue?.toString())
            ? currentValue?.toString()
            : null;

        return DropdownButtonFormField<String>(
          key: fieldKey,
          initialValue: selectedVal,
          decoration: InputDecoration(
            labelText: fieldName,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final opt in options)
              DropdownMenuItem(
                value: opt,
                child: Text(opt),
              ),
          ],
          onChanged: (val) {
            if (val != null) {
              _patchField(fieldName, val);
            }
          },
        );

      case FieldType.nodeRef:
        final selectedVal =
            _availableNodes.any((n) => n.id == currentValue?.toString())
                ? currentValue?.toString()
                : null;

        return DropdownButtonFormField<String>(
          key: fieldKey,
          initialValue: selectedVal,
          decoration: InputDecoration(
            labelText: '$fieldName (Referência de Nó)',
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final n in _availableNodes)
              DropdownMenuItem(
                value: n.id,
                child: Text('${n.label} (${n.id})'),
              ),
          ],
          onChanged: (val) {
            if (val != null) {
              _patchField(fieldName, val);
            }
          },
        );

      case FieldType.svgPath:
        final pathStr = currentValue?.toString() ?? '';
        final controller = _getControllerForField(fieldName, currentValue);
        final previewKey =
            Key('inspector_svg_preview_${_activeNodeId}_$fieldName');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              key: fieldKey,
              controller: controller,
              decoration: InputDecoration(
                labelText: '$fieldName (SVG Path d=...)',
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              onChanged: (val) => _patchField(fieldName, val),
            ),
            const SizedBox(height: 8.0),
            Center(
              child: SvgPathPreview(
                key: previewKey,
                svgPath: pathStr,
                size: const Size(140, 140),
              ),
            ),
          ],
        );
    }
  }
}
