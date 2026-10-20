import 'dart:convert';
import 'dart:io';

import '../database/schema_definition.dart';
import '../events/event_sourcing_manager.dart';
import '../models/edge_entity.dart';
import '../models/node_entity.dart';
import '../models/view_definition.dart';
import '../repositories/graph_repository.dart';
import '../vision/visual_inspector_service.dart';
import 'package:cli_protocol/cli_protocol.dart';

/// Despachante central de comandos IPC do Asterism Core Engine.
///
/// Responsável por autenticar a sessão do cliente, rotear comandos para os
/// subsistemas especializados (schemas, nodes, edges, views, state/undo),
/// gerenciar auditoria de eventos e empacotar todos os retornos em [CommandEnvelope]
/// sem permitir vazamento de exceções não tratadas.
class IpcCommandDispatcher {
  final GraphRepository repository;
  final EventSourcingManager eventSourcing;
  final String? expectedToken;
  final VisualInspectorService visualInspector;

  IpcCommandDispatcher({
    required this.repository,
    required this.eventSourcing,
    this.expectedToken,
    VisualInspectorService? visualInspector,
  }) : visualInspector = visualInspector ?? VisualInspectorService();

  /// Despacha uma [CommandRequest] para o handler correspondente.
  Future<CommandEnvelope> dispatch(CommandRequest request) async {
    // 1. Validação de autenticação
    if (expectedToken != null && expectedToken != request.token) {
      return CommandEnvelope.failure(
        'Unauthorized IPC token',
        command: request.fullCommand,
      );
    }

    try {
      switch (request.domain) {
        case 'schema':
          return await _handleSchemaDomain(request);
        case 'node':
          return await _handleNodeDomain(request);
        case 'edge':
          return await _handleEdgeDomain(request);
        case 'view':
          return await _handleViewDomain(request);
        case 'state':
          return await _handleStateDomain(request);
        case 'inspect':
          return await _handleInspectDomain(request);
        default:
          return CommandEnvelope.failure(
            'Unknown command "${request.fullCommand}"',
            command: request.fullCommand,
          );
      }
    } catch (e) {
      return CommandEnvelope.failure(
        e.toString(),
        command: request.fullCommand,
      );
    }
  }

  // ==========================================
  // SCHEMA DOMAIN HANDLERS
  // ==========================================

  Future<CommandEnvelope> _handleSchemaDomain(CommandRequest request) async {
    final payload = request.payload;

    switch (request.action) {
      case 'upsert':
        final schema = SchemaDefinition.fromJson({
          'id': payload['id'],
          'label': payload['label'],
          'fields': payload['fields'] ??
              payload['fields_json'] ??
              <String, dynamic>{},
          'created_at':
              payload['created_at'] ?? DateTime.now().millisecondsSinceEpoch,
          'updated_at':
              payload['updated_at'] ?? DateTime.now().millisecondsSinceEpoch,
        });
        await repository.upsertSchema(schema);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'schema.upsert',
          affectedIds: [schema.id],
          data: {'schema': schema.toJson()},
        );

      case 'get':
        final id = payload['id'] as String;
        final schema = await repository.getSchema(id);
        if (schema == null) {
          return CommandEnvelope.failure(
            'Schema "$id" not found',
            command: 'schema.get',
            affectedIds: [id],
          );
        }
        return CommandEnvelope.success(
          command: 'schema.get',
          affectedIds: [id],
          data: {'schema': schema.toJson()},
        );

      case 'list':
        final schemas = await repository.listSchemas();
        return CommandEnvelope.success(
          command: 'schema.list',
          data: {'schemas': schemas.map((s) => s.toJson()).toList()},
        );

      case 'delete':
        final id = payload['id'] as String;
        await repository.deleteSchema(id);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'schema.delete',
          affectedIds: [id],
        );

      default:
        return CommandEnvelope.failure(
          'Unknown schema action "${request.action}"',
          command: request.fullCommand,
        );
    }
  }

  // ==========================================
  // NODE DOMAIN HANDLERS
  // ==========================================

  Future<CommandEnvelope> _handleNodeDomain(CommandRequest request) async {
    final payload = request.payload;

    switch (request.action) {
      case 'upsert':
        final node = NodeEntity.fromJson({
          'id': payload['id'],
          'schema_id': payload['schema_id'] ?? payload['schemaId'],
          'label': payload['label'],
          'tags': payload['tags'],
          'data': payload['data'],
          'content_md': payload['content_md'] ?? payload['contentMd'] ?? '',
          'created_at':
              payload['created_at'] ?? DateTime.now().millisecondsSinceEpoch,
          'updated_at':
              payload['updated_at'] ?? DateTime.now().millisecondsSinceEpoch,
        });
        await repository.upsertNode(node);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'node.upsert',
          affectedIds: [node.id],
          data: {'node': node.toJson()},
        );

      case 'patch':
        final id = payload['id'] as String;
        final dataPatch = (payload['data'] as Map<dynamic, dynamic>?)?.map(
              (k, v) => MapEntry(k.toString(), v),
            ) ??
            const <String, dynamic>{};
        await repository.patchNode(id, dataPatch);
        final updated = await repository.getNode(id);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'node.patch',
          affectedIds: [id],
          data: {'node': updated?.toJson() ?? const {}},
        );

      case 'write-body':
        final id = payload['id'] as String;
        final existing = await repository.getNode(id);
        if (existing == null) {
          return CommandEnvelope.failure(
            'Node "$id" not found',
            command: 'node.write-body',
            affectedIds: [id],
          );
        }
        final content = payload['content'] as String? ?? '';
        final mode = (payload['mode'] as String?)?.toLowerCase() ?? 'overwrite';
        final newContent =
            mode == 'append' ? '${existing.contentMd}$content' : content;
        final updated = existing.copyWith(
          contentMd: newContent,
          updatedAt: DateTime.now(),
        );
        await repository.upsertNode(updated);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'node.write-body',
          affectedIds: [id],
          data: {'node': updated.toJson()},
        );

      case 'get':
        final id = payload['id'] as String;
        final node = await repository.getNode(id);
        if (node == null) {
          return CommandEnvelope.failure(
            'Node "$id" not found',
            command: 'node.get',
            affectedIds: [id],
          );
        }
        return CommandEnvelope.success(
          command: 'node.get',
          affectedIds: [id],
          data: {'node': node.toJson()},
        );

      case 'query':
        final schemaId =
            (payload['schema_id'] ?? payload['schemaId']) as String?;
        final tag = payload['tag'] as String?;
        final search = payload['search'] as String?;
        final includeEdges = payload['include_edges'] as bool? ?? false;

        final nodes = await repository.queryNodes(
          schemaId: schemaId,
          tag: tag,
          search: search,
        );
        final data = <String, dynamic>{
          'nodes': nodes.map((n) => n.toJson()).toList(),
        };
        if (includeEdges) {
          final edges = await repository.queryEdges();
          data['edges'] = edges.map((e) => e.toJson()).toList();
        }
        return CommandEnvelope.success(
          command: 'node.query',
          data: data,
        );

      case 'delete':
        final id = payload['id'] as String;
        await repository.deleteNode(id);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'node.delete',
          affectedIds: [id],
        );

      default:
        return CommandEnvelope.failure(
          'Unknown node action "${request.action}"',
          command: request.fullCommand,
        );
    }
  }

  // ==========================================
  // EDGE DOMAIN HANDLERS
  // ==========================================

  Future<CommandEnvelope> _handleEdgeDomain(CommandRequest request) async {
    final payload = request.payload;

    switch (request.action) {
      case 'link':
        final from = (payload['from'] ?? payload['source_id']) as String;
        final to = (payload['to'] ?? payload['target_id']) as String;
        final rel = (payload['rel'] ?? payload['relation']) as String;
        final id = (payload['id'] as String?) ?? '${from}_${rel}_$to';
        final meta = (payload['meta'] as Map<dynamic, dynamic>?)?.map(
              (k, v) => MapEntry(k.toString(), v),
            ) ??
            const <String, dynamic>{};
        final edge = EdgeEntity(
          id: id,
          sourceId: from,
          targetId: to,
          relation: rel,
          meta: meta,
          createdAt: DateTime.now(),
        );
        await repository.linkEdge(edge);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'edge.link',
          affectedIds: [edge.id, from, to],
          data: {'edge': edge.toJson()},
        );

      case 'unlink':
        final from = (payload['from'] ?? payload['source_id']) as String;
        final to = (payload['to'] ?? payload['target_id']) as String;
        final rel = (payload['rel'] ?? payload['relation']) as String;
        await repository.unlinkEdge(from, to, rel);
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'edge.unlink',
          affectedIds: [from, to],
        );

      case 'query':
        final from = (payload['from'] ?? payload['source_id']) as String?;
        final to = (payload['to'] ?? payload['target_id']) as String?;
        final rel = (payload['rel'] ?? payload['relation']) as String?;
        final edges = await repository.queryEdges(
          sourceId: from,
          targetId: to,
          relation: rel,
        );
        return CommandEnvelope.success(
          command: 'edge.query',
          data: {'edges': edges.map((e) => e.toJson()).toList()},
        );

      default:
        return CommandEnvelope.failure(
          'Unknown edge action "${request.action}"',
          command: request.fullCommand,
        );
    }
  }

  // ==========================================
  // VIEW DOMAIN HANDLERS
  // ==========================================

  Future<CommandEnvelope> _handleViewDomain(CommandRequest request) async {
    final payload = request.payload;

    switch (request.action) {
      case 'set-tree':
        final id = (payload['id'] ?? payload['view_id'] ?? 'root') as String;
        final name = (payload['name'] ?? 'Root View') as String;
        final layoutRaw = payload['layout'] ??
            payload['layout_tree'] ??
            payload['layout_tree_json'] ??
            '{}';
        final layoutTreeJson =
            layoutRaw is String ? layoutRaw : jsonEncode(layoutRaw);
        final activate = payload['activate'] as bool? ?? true;

        final view = ViewDefinition(
          id: id,
          name: name,
          layoutTreeJson: layoutTreeJson,
          isActive: activate,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        await repository.upsertView(view);
        if (activate) {
          await repository.setActiveView(id);
        }
        final lastHistory = await eventSourcing.getHistory(limit: 1);
        return CommandEnvelope.success(
          eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
          command: 'view.set-tree',
          affectedIds: [id],
          data: {'view': view.toJson()},
        );

      case 'get-active':
        final active = await repository.getActiveView();
        if (active == null) {
          return CommandEnvelope.failure(
            'No active view found',
            command: 'view.get-active',
          );
        }
        return CommandEnvelope.success(
          command: 'view.get-active',
          affectedIds: [active.id],
          data: {'view': active.toJson()},
        );

      case 'list':
        final views = await repository.listViews();
        return CommandEnvelope.success(
          command: 'view.list',
          data: {'views': views.map((v) => v.toJson()).toList()},
        );

      case 'mount-html':
        return await _handleViewMountHtml(request);

      default:
        return CommandEnvelope.failure(
          'Unknown view action "${request.action}"',
          command: request.fullCommand,
        );
    }
  }

  Future<CommandEnvelope> _handleViewMountHtml(CommandRequest request) async {
    final payload = request.payload;
    final panelId = (payload['panel'] ??
        payload['panel_id'] ??
        'html_panel_default') as String;
    final title = (payload['title'] ?? 'HTML Sandbox') as String;
    String? resolvedHtml =
        (payload['html'] ?? payload['html_content']) as String?;
    final filePath = (payload['file'] ?? payload['file_path']) as String?;

    if (resolvedHtml == null && filePath != null) {
      final file = File(filePath);
      if (!file.existsSync()) {
        return CommandEnvelope.failure(
          'HTML file not found: $filePath',
          command: 'view.mount-html',
        );
      }
      resolvedHtml = await file.readAsString();
    }

    resolvedHtml ??= '<div>Empty HTML Sandbox</div>';

    final viewId = payload['view_id'] as String?;
    ViewDefinition? currentView;
    if (viewId != null) {
      currentView = await repository.getView(viewId);
    } else {
      currentView = await repository.getActiveView();
    }

    final viewToUpdate = currentView ??
        ViewDefinition(
          id: viewId ?? 'default_view',
          name: 'Default View',
          layoutTreeJson: '{}',
          isActive: true,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

    final sandboxNode = {
      'id': panelId,
      'type': 'html_sandbox',
      'title': title,
      'props': {
        'html_content': resolvedHtml,
        if (filePath != null) 'file_path': filePath,
      },
      'children': <Map<String, dynamic>>[],
    };

    Map<String, dynamic> updatedTree;
    final rawTreeStr = viewToUpdate.layoutTreeJson.trim();
    Map<String, dynamic>? currentTree;
    if (rawTreeStr.isNotEmpty && rawTreeStr != '{}' && rawTreeStr != 'null') {
      try {
        currentTree = jsonDecode(rawTreeStr) as Map<String, dynamic>;
      } catch (_) {}
    }

    if (currentTree == null ||
        currentTree.isEmpty ||
        payload['replace_root'] == true) {
      updatedTree = sandboxNode;
    } else {
      final currentLayoutNode = LayoutNode.fromJson(currentTree);
      var replaced = false;

      final updatedLayoutNode = currentLayoutNode.replaceNode(panelId, (_) {
        replaced = true;
        return LayoutNode.fromJson(sandboxNode);
      });

      if (replaced) {
        updatedTree = updatedLayoutNode.toJson();
      } else {
        if (currentLayoutNode.type == 'split' ||
            currentLayoutNode.type == 'tabs') {
          final newChildren = [
            ...currentLayoutNode.children,
            LayoutNode.fromJson(sandboxNode),
          ];
          updatedTree =
              currentLayoutNode.copyWith(children: newChildren).toJson();
        } else {
          final rootSplit = LayoutNode(
            id: 'split_${DateTime.now().millisecondsSinceEpoch}',
            type: 'split',
            direction: 'horizontal',
            ratio: 0.5,
            children: [
              currentLayoutNode,
              LayoutNode.fromJson(sandboxNode),
            ],
          );
          updatedTree = rootSplit.toJson();
        }
      }
    }

    final updatedView = viewToUpdate.copyWith(
      layoutTreeJson: jsonEncode(updatedTree),
      isActive: true,
      updatedAt: DateTime.now(),
    );

    await repository.upsertView(updatedView);
    await repository.setActiveView(updatedView.id);

    final lastHistory = await eventSourcing.getHistory(limit: 1);
    return CommandEnvelope.success(
      eventId: lastHistory.isNotEmpty ? lastHistory.first.eventId : null,
      command: 'view.mount-html',
      affectedIds: [updatedView.id, panelId],
      data: {
        'view': updatedView.toJson(),
        'panel_id': panelId,
      },
    );
  }

  // ==========================================
  // STATE DOMAIN HANDLERS
  // ==========================================

  Future<CommandEnvelope> _handleStateDomain(CommandRequest request) async {
    final payload = request.payload;

    switch (request.action) {
      case 'undo':
        final steps = (payload['steps'] as num?)?.toInt() ?? 1;
        final ok = await eventSourcing.undo(steps: steps);
        if (ok) {
          return CommandEnvelope.success(
            command: 'state.undo',
            data: {'steps': steps},
          );
        } else {
          return CommandEnvelope.failure(
            'Nothing to undo',
            command: 'state.undo',
          );
        }

      case 'snapshot':
        final name = payload['name'] as String;
        final snapName = await eventSourcing.createSnapshot(name);
        return CommandEnvelope.success(
          command: 'state.snapshot',
          data: {'snapshot': snapName},
        );

      case 'restore':
        final name = payload['name'] as String;
        final ok = await eventSourcing.restoreSnapshot(name);
        if (ok) {
          return CommandEnvelope.success(
            command: 'state.restore',
            data: {'snapshot': name},
          );
        } else {
          return CommandEnvelope.failure(
            'Snapshot "$name" not found',
            command: 'state.restore',
          );
        }

      case 'snapshots':
        final snapshots = await eventSourcing.listSnapshots();
        return CommandEnvelope.success(
          command: 'state.snapshots',
          data: {'snapshots': snapshots},
        );

      case 'history':
        final limit = (payload['limit'] as num?)?.toInt() ?? 50;
        final history = await eventSourcing.getHistory(limit: limit);
        return CommandEnvelope.success(
          command: 'state.history',
          data: {'history': history.map((e) => e.toJson()).toList()},
        );

      default:
        return CommandEnvelope.failure(
          'Unknown state action "${request.action}"',
          command: request.fullCommand,
        );
    }
  }

  // ==========================================
  // INSPECT DOMAIN HANDLERS
  // ==========================================

  Future<CommandEnvelope> _handleInspectDomain(CommandRequest request) async {
    final payload = request.payload;

    switch (request.action) {
      case 'screenshot':
        final annotate = (payload['annotate'] ?? false) as bool;
        final outputPath =
            (payload['out'] ?? payload['output_path']) as String?;
        final width = (payload['width'] as num?)?.toDouble();
        final height = (payload['height'] as num?)?.toDouble();

        LayoutNode? layoutTree;
        final activeView = await repository.getActiveView();
        if (activeView != null &&
            activeView.layoutTreeJson.trim().isNotEmpty &&
            activeView.layoutTreeJson != '{}') {
          try {
            final decoded = jsonDecode(activeView.layoutTreeJson);
            if (decoded is Map<String, dynamic>) {
              layoutTree = LayoutNode.fromJson(decoded);
            }
          } catch (_) {
            // Em caso de falha de parse na view ativa, calcula a partir dos painéis registrados
          }
        }

        final report = await visualInspector.captureScreenshot(
          annotate: annotate,
          outputPath: outputPath,
          layoutTree: layoutTree,
          width: width,
          height: height,
        );

        return CommandEnvelope.success(
          command: 'inspect.screenshot',
          affectedIds: report.panels.map((p) => p.viewId).toList(),
          uiWarnings: report.uiWarnings,
          data: report.toJson(),
        );

      case 'telemetry':
        final width = (payload['width'] as num?)?.toDouble();
        final height = (payload['height'] as num?)?.toDouble();

        LayoutNode? layoutTree;
        final activeView = await repository.getActiveView();
        if (activeView != null &&
            activeView.layoutTreeJson.trim().isNotEmpty &&
            activeView.layoutTreeJson != '{}') {
          try {
            final decoded = jsonDecode(activeView.layoutTreeJson);
            if (decoded is Map<String, dynamic>) {
              layoutTree = LayoutNode.fromJson(decoded);
            }
          } catch (_) {
            // Ignora falha de parse
          }
        }

        final report = visualInspector.analyze(
          layoutTree: layoutTree,
          width: width,
          height: height,
        );

        return CommandEnvelope.success(
          command: 'inspect.telemetry',
          affectedIds: report.panels.map((p) => p.viewId).toList(),
          uiWarnings: report.uiWarnings,
          data: report.toJson(),
        );

      default:
        return CommandEnvelope.failure(
          'Unknown inspect action "${request.action}"',
          command: request.fullCommand,
        );
    }
  }
}
