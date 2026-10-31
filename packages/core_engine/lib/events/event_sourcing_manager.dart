import 'dart:convert';

import 'package:meta/meta.dart';

import '../database/schema_definition.dart';
import '../database/sqlite_engine.dart';
import '../models/edge_entity.dart';
import '../models/node_entity.dart';
import '../models/view_definition.dart';
import '../repositories/graph_repository.dart';
import 'mutation_event.dart';

/// Resultado estruturado de uma operação de reversão na Time Machine.
@immutable
class RevertOperationResult {
  final bool success;
  final int revertedCount;
  final String message;
  final List<String> blockingDependencies;

  const RevertOperationResult({
    required this.success,
    required this.revertedCount,
    required this.message,
    this.blockingDependencies = const [],
  });
}

/// Gerenciador de Event Sourcing para registro de auditoria, reversão atômica (undo)
/// e snapshots nomeados no Asterism Core Engine.
class EventSourcingManager {
  final SqliteEngine engine;
  final GraphRepository repository;

  EventSourcingManager({
    required this.engine,
    required this.repository,
  }) {
    _ensureSnapshotTable();
  }

  void _ensureSnapshotTable() {
    engine.db.execute('''
CREATE TABLE IF NOT EXISTS snapshots (
  name TEXT PRIMARY KEY,
  schemas_json TEXT NOT NULL,
  nodes_json TEXT NOT NULL,
  edges_json TEXT NOT NULL,
  views_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
''');
  }

  static int _eventSequence = 0;

  /// Registra um evento de mutação no log de auditoria persistente.
  Future<String> recordEvent({
    required String command,
    required List<String> affectedIds,
    required Map<String, dynamic>? beforeState,
    required Map<String, dynamic>? afterState,
  }) async {
    final eventId =
        'evt_${DateTime.now().microsecondsSinceEpoch}_${++_eventSequence}_${affectedIds.isNotEmpty ? affectedIds.first : '0'}';
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    engine.db.execute(
      '''
      INSERT INTO events_log (event_id, command, affected_ids_json, before_state_json, after_state_json, timestamp)
      VALUES (?, ?, ?, ?, ?, ?);
      ''',
      [
        eventId,
        command,
        jsonEncode(affectedIds),
        beforeState != null ? jsonEncode(beforeState) : null,
        afterState != null ? jsonEncode(afterState) : null,
        timestamp,
      ],
    );

    return eventId;
  }

  /// Recupera o histórico de eventos em ordem cronológica reversa (LIFO).
  Future<List<MutationEvent>> getHistory({int limit = 50}) async {
    final rows = engine.db.select(
      '''
      SELECT event_id, command, affected_ids_json, before_state_json, after_state_json, timestamp
      FROM events_log
      ORDER BY rowid DESC
      LIMIT ?;
      ''',
      [limit],
    );

    return rows
        .map((row) => MutationEvent.fromJson({
              'event_id': row['event_id'],
              'command': row['command'],
              'affected_ids_json': row['affected_ids_json'],
              'before_state_json': row['before_state_json'],
              'after_state_json': row['after_state_json'],
              'timestamp': row['timestamp'],
            }))
        .toList();
  }

  /// Desfaz os últimos [steps] eventos do log de eventos de forma reversa (LIFO).
  /// Se beforeState for nulo para uma criação, a entidade é removida.
  /// Se beforeState contiver dados anteriores, a entidade é restaurada ao estado anterior.
  /// Retorna true se a reversão ocorreu com sucesso.
  Future<bool> undo({int steps = 1}) async {
    if (steps <= 0) return false;

    final didUndo = engine.transaction(() {
      final rows = engine.db.select(
        '''
        SELECT event_id, command, affected_ids_json, before_state_json, after_state_json, timestamp
        FROM events_log
        ORDER BY rowid DESC
        LIMIT ?;
        ''',
        [steps],
      );

      if (rows.isEmpty) return false;

      for (final row in rows) {
        final event = MutationEvent.fromJson({
          'event_id': row['event_id'],
          'command': row['command'],
          'affected_ids_json': row['affected_ids_json'],
          'before_state_json': row['before_state_json'],
          'after_state_json': row['after_state_json'],
          'timestamp': row['timestamp'],
        });

        _revertEvent(event);

        // Remove o evento desfeito do log para manter a integridade do histórico
        engine.db.execute(
          'DELETE FROM events_log WHERE event_id = ?;',
          [event.eventId],
        );
      }

      return true;
    });

    if (didUndo) {
      repository.notifyExternalMutation();
    }
    return didUndo;
  }

  /// Reverte em pilha (LIFO) todos os eventos desde o topo até [targetEventId] (inclusive).
  Future<RevertOperationResult> revertToEvent(String targetEventId) async {
    final targetRows = engine.db.select(
      'SELECT rowid FROM events_log WHERE event_id = ?;',
      [targetEventId],
    );
    if (targetRows.isEmpty) {
      return RevertOperationResult(
        success: false,
        revertedCount: 0,
        message: 'Evento "$targetEventId" não encontrado no log.',
      );
    }

    final targetRowId = (targetRows.first['rowid'] as num).toInt();

    final rows = engine.db.select(
      '''
      SELECT event_id, command, affected_ids_json, before_state_json, after_state_json, timestamp
      FROM events_log
      WHERE rowid >= ?
      ORDER BY rowid DESC;
      ''',
      [targetRowId],
    );

    if (rows.isEmpty) {
      return RevertOperationResult(
        success: false,
        revertedCount: 0,
        message: 'Nenhum evento para reverter até "$targetEventId".',
      );
    }

    engine.transaction(() {
      for (final row in rows) {
        final event = MutationEvent.fromJson({
          'event_id': row['event_id'],
          'command': row['command'],
          'affected_ids_json': row['affected_ids_json'],
          'before_state_json': row['before_state_json'],
          'after_state_json': row['after_state_json'],
          'timestamp': row['timestamp'],
        });

        _revertEvent(event);
        engine.db.execute(
          'DELETE FROM events_log WHERE event_id = ?;',
          [event.eventId],
        );
      }
    });

    repository.notifyExternalMutation();
    return RevertOperationResult(
      success: true,
      revertedCount: rows.length,
      message: 'Revertidos ${rows.length} evento(s) até $targetEventId.',
    );
  }

  /// Reverte isoladamente um único evento ([eventId]) verificando dependências de chave estrangeira (FK Guard).
  Future<RevertOperationResult> cherryPickRevertEvent(String eventId) async {
    final rows = engine.db.select(
      '''
      SELECT rowid, event_id, command, affected_ids_json, before_state_json, after_state_json, timestamp
      FROM events_log
      WHERE event_id = ?;
      ''',
      [eventId],
    );

    if (rows.isEmpty) {
      return RevertOperationResult(
        success: false,
        revertedCount: 0,
        message: 'Evento "$eventId" não encontrado no histórico.',
      );
    }

    final row = rows.first;
    final eventRowId = (row['rowid'] as num).toInt();
    final event = MutationEvent.fromJson({
      'event_id': row['event_id'],
      'command': row['command'],
      'affected_ids_json': row['affected_ids_json'],
      'before_state_json': row['before_state_json'],
      'after_state_json': row['after_state_json'],
      'timestamp': row['timestamp'],
    });

    final cmd = event.command.toUpperCase();
    final before = event.beforeState;
    final after = event.afterState;

    // 1. Validação de FK para criação de Schema
    if (_isSchemaEvent(cmd, before, after) && before == null) {
      final schemaId = event.affectedIds.isNotEmpty
          ? event.affectedIds.first
          : (after?['id'] as String?);
      if (schemaId != null) {
        final depRows = engine.db.select(
          'SELECT id, label FROM nodes WHERE schema_id = ?;',
          [schemaId],
        );
        if (depRows.isNotEmpty) {
          final depIds = depRows.map((r) => r['id'] as String).toList();
          final depLabels = depRows.map((r) => r['label'] as String).join(', ');
          return RevertOperationResult(
            success: false,
            revertedCount: 0,
            message:
                'Não é possível reverter isoladamente o schema "$schemaId" pois há ${depRows.length} nó(s) dependente(s) ($depLabels). Use "Reverter até este ponto".',
            blockingDependencies: depIds,
          );
        }
      }
    }

    // 2. Validação de integridade para criação de Nó
    if (_isNodeEvent(cmd, before, after) && before == null) {
      final nodeId = event.affectedIds.isNotEmpty
          ? event.affectedIds.first
          : (after?['id'] as String?);
      if (nodeId != null) {
        final depEdgeRows = engine.db.select(
          'SELECT id FROM edges WHERE source_id = ? OR target_id = ?;',
          [nodeId, nodeId],
        );
        final laterEvents = engine.db.select(
          '''
          SELECT event_id, affected_ids_json
          FROM events_log
          WHERE rowid > ?;
          ''',
          [eventRowId],
        );
        final laterTouchingSameNode = <String>[];
        for (final le in laterEvents) {
          final idsRaw = le['affected_ids_json'] as String? ?? '[]';
          try {
            final ids = (jsonDecode(idsRaw) as List).cast<String>();
            if (ids.contains(nodeId)) {
              laterTouchingSameNode.add(le['event_id'] as String);
            }
          } catch (_) {}
        }

        if (depEdgeRows.isNotEmpty || laterTouchingSameNode.isNotEmpty) {
          final edgeIds = depEdgeRows.map((r) => r['id'] as String).toList();
          final blockers =
              <String>{...edgeIds, ...laterTouchingSameNode}.toList();
          return RevertOperationResult(
            success: false,
            revertedCount: 0,
            message:
                'Não é possível reverter isoladamente o nó "$nodeId" pois existem arestas ou edições posteriores dependentes (${blockers.join(", ")}). Use "Reverter até este ponto".',
            blockingDependencies: blockers,
          );
        }
      }
    }

    try {
      engine.transaction(() {
        _revertEvent(event);
        engine.db.execute(
          'DELETE FROM events_log WHERE event_id = ?;',
          [event.eventId],
        );
      });
    } catch (e) {
      return RevertOperationResult(
        success: false,
        revertedCount: 0,
        message: 'Falha de integridade ao reverter evento "$eventId": $e',
      );
    }

    repository.notifyExternalMutation();
    return RevertOperationResult(
      success: true,
      revertedCount: 1,
      message: 'Evento "$eventId" (${event.command}) revertido com sucesso.',
    );
  }

  void _revertEvent(MutationEvent event) {
    final cmd = event.command.toUpperCase();
    final before = event.beforeState;
    final after = event.afterState;

    if (_isNodeEvent(cmd, before, after)) {
      _revertNode(event);
    } else if (_isEdgeEvent(cmd, before, after)) {
      _revertEdge(event);
    } else if (_isSchemaEvent(cmd, before, after)) {
      _revertSchema(event);
    } else if (_isViewEvent(cmd, before, after)) {
      _revertView(event);
    } else {
      if (before != null && before.containsKey('id')) {
        _revertNode(event);
      } else if (event.affectedIds.isNotEmpty) {
        engine.db.execute(
          'DELETE FROM nodes WHERE id = ?;',
          [event.affectedIds.first],
        );
      }
    }
  }

  bool _isNodeEvent(
    String cmd,
    Map<String, dynamic>? before,
    Map<String, dynamic>? after,
  ) {
    if (cmd.contains('NODE')) return true;
    if (before != null &&
        (before.containsKey('content_md') || before.containsKey('tags'))) {
      return true;
    }
    if (after != null &&
        (after.containsKey('content_md') || after.containsKey('tags'))) {
      return true;
    }
    return false;
  }

  bool _isEdgeEvent(
    String cmd,
    Map<String, dynamic>? before,
    Map<String, dynamic>? after,
  ) {
    if (cmd.contains('EDGE')) return true;
    if (before != null &&
        (before.containsKey('source_id') || before.containsKey('target_id'))) {
      return true;
    }
    if (after != null &&
        (after.containsKey('source_id') || after.containsKey('target_id'))) {
      return true;
    }
    return false;
  }

  bool _isSchemaEvent(
    String cmd,
    Map<String, dynamic>? before,
    Map<String, dynamic>? after,
  ) {
    if (cmd.contains('SCHEMA')) return true;
    if (before != null &&
        (before.containsKey('fields') || before.containsKey('fields_json'))) {
      return true;
    }
    if (after != null &&
        (after.containsKey('fields') || after.containsKey('fields_json'))) {
      return true;
    }
    return false;
  }

  bool _isViewEvent(
    String cmd,
    Map<String, dynamic>? before,
    Map<String, dynamic>? after,
  ) {
    if (cmd.contains('VIEW')) return true;
    if (before != null && before.containsKey('layout_tree_json')) return true;
    if (after != null && after.containsKey('layout_tree_json')) return true;
    return false;
  }

  void _revertNode(MutationEvent event) {
    if (event.beforeState == null) {
      // Criação -> remove o nó (arestas conectadas caem em cascata via FK)
      final nodeId = event.affectedIds.isNotEmpty
          ? event.affectedIds.first
          : (event.afterState?['id'] as String?);
      if (nodeId != null) {
        engine.db.execute('DELETE FROM nodes WHERE id = ?;', [nodeId]);
      }
    } else {
      // Restaura para beforeState
      final node = NodeEntity.fromJson(event.beforeState!);
      engine.db.execute(
        '''
        INSERT INTO nodes (id, schema_id, label, tags_json, data_json, content_md, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          schema_id = excluded.schema_id,
          label = excluded.label,
          tags_json = excluded.tags_json,
          data_json = excluded.data_json,
          content_md = excluded.content_md,
          updated_at = excluded.updated_at;
        ''',
        [
          node.id,
          node.schemaId,
          node.label,
          jsonEncode(node.tags),
          jsonEncode(node.data),
          node.contentMd,
          node.createdAt.millisecondsSinceEpoch,
          node.updatedAt.millisecondsSinceEpoch,
        ],
      );
    }
  }

  void _revertEdge(MutationEvent event) {
    if (event.beforeState == null) {
      final edgeId = event.affectedIds.isNotEmpty
          ? event.affectedIds.first
          : (event.afterState?['id'] as String?);
      if (edgeId != null) {
        engine.db.execute('DELETE FROM edges WHERE id = ?;', [edgeId]);
      }
    } else {
      final edge = EdgeEntity.fromJson(event.beforeState!);
      engine.db.execute(
        '''
        INSERT INTO edges (id, source_id, target_id, relation, meta_json, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          source_id = excluded.source_id,
          target_id = excluded.target_id,
          relation = excluded.relation,
          meta_json = excluded.meta_json;
        ''',
        [
          edge.id,
          edge.sourceId,
          edge.targetId,
          edge.relation,
          jsonEncode(edge.meta),
          edge.createdAt.millisecondsSinceEpoch,
        ],
      );
    }
  }

  void _revertSchema(MutationEvent event) {
    if (event.beforeState == null) {
      final schemaId = event.affectedIds.isNotEmpty
          ? event.affectedIds.first
          : (event.afterState?['id'] as String?);
      if (schemaId != null) {
        engine.db.execute('DELETE FROM schemas WHERE id = ?;', [schemaId]);
      }
    } else {
      final schema = SchemaDefinition.fromJson(event.beforeState!);
      final fieldsJson =
          jsonEncode(schema.fields.map((k, v) => MapEntry(k, v.toJson())));
      engine.db.execute(
        '''
        INSERT INTO schemas (id, label, fields_json, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          label = excluded.label,
          fields_json = excluded.fields_json,
          updated_at = excluded.updated_at;
        ''',
        [
          schema.id,
          schema.label,
          fieldsJson,
          schema.createdAt.millisecondsSinceEpoch,
          schema.updatedAt.millisecondsSinceEpoch,
        ],
      );
    }
  }

  void _revertView(MutationEvent event) {
    if (event.beforeState == null) {
      final viewId = event.affectedIds.isNotEmpty
          ? event.affectedIds.first
          : (event.afterState?['id'] as String?);
      if (viewId != null) {
        engine.db.execute('DELETE FROM views WHERE id = ?;', [viewId]);
      }
    } else {
      final view = ViewDefinition.fromJson(event.beforeState!);
      engine.db.execute(
        '''
        INSERT INTO views (id, name, layout_tree_json, is_active, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          layout_tree_json = excluded.layout_tree_json,
          is_active = excluded.is_active,
          updated_at = excluded.updated_at;
        ''',
        [
          view.id,
          view.name,
          view.layoutTreeJson,
          view.isActive ? 1 : 0,
          view.createdAt.millisecondsSinceEpoch,
          view.updatedAt.millisecondsSinceEpoch,
        ],
      );
    }
  }

  /// Cria um snapshot completo das tabelas de dados (schemas, nodes, edges, views) salvo no banco.
  Future<String> createSnapshot(String snapshotName) async {
    if (snapshotName.trim().isEmpty) {
      throw ArgumentError.value(
        snapshotName,
        'snapshotName',
        'Nome do snapshot não pode ser vazio.',
      );
    }

    final schemas = engine.db
        .select('SELECT * FROM schemas;')
        .map((r) => {
              'id': r['id'],
              'label': r['label'],
              'fields_json': r['fields_json'],
              'created_at': r['created_at'],
              'updated_at': r['updated_at'],
            })
        .toList();

    final nodes = engine.db
        .select('SELECT * FROM nodes;')
        .map((r) => {
              'id': r['id'],
              'schema_id': r['schema_id'],
              'label': r['label'],
              'tags_json': r['tags_json'],
              'data_json': r['data_json'],
              'content_md': r['content_md'],
              'created_at': r['created_at'],
              'updated_at': r['updated_at'],
            })
        .toList();

    final edges = engine.db
        .select('SELECT * FROM edges;')
        .map((r) => {
              'id': r['id'],
              'source_id': r['source_id'],
              'target_id': r['target_id'],
              'relation': r['relation'],
              'meta_json': r['meta_json'],
              'created_at': r['created_at'],
            })
        .toList();

    final views = engine.db
        .select('SELECT * FROM views;')
        .map((r) => {
              'id': r['id'],
              'name': r['name'],
              'layout_tree_json': r['layout_tree_json'],
              'is_active': r['is_active'],
              'created_at': r['created_at'],
              'updated_at': r['updated_at'],
            })
        .toList();

    final now = DateTime.now().millisecondsSinceEpoch;

    engine.db.execute(
      '''
      INSERT INTO snapshots (name, schemas_json, nodes_json, edges_json, views_json, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(name) DO UPDATE SET
        schemas_json = excluded.schemas_json,
        nodes_json = excluded.nodes_json,
        edges_json = excluded.edges_json,
        views_json = excluded.views_json,
        created_at = excluded.created_at;
      ''',
      [
        snapshotName,
        jsonEncode(schemas),
        jsonEncode(nodes),
        jsonEncode(edges),
        jsonEncode(views),
        now,
      ],
    );

    return snapshotName;
  }

  /// Restaura o estado das tabelas para o momento exato do snapshot nomeado.
  Future<bool> restoreSnapshot(String snapshotName) async {
    final rows = engine.db.select(
      'SELECT * FROM snapshots WHERE name = ?;',
      [snapshotName],
    );
    if (rows.isEmpty) return false;

    final row = rows.first;
    final schemas = (jsonDecode(row['schemas_json'] as String) as List)
        .cast<Map<String, dynamic>>();
    final nodes = (jsonDecode(row['nodes_json'] as String) as List)
        .cast<Map<String, dynamic>>();
    final edges = (jsonDecode(row['edges_json'] as String) as List)
        .cast<Map<String, dynamic>>();
    final views = (jsonDecode(row['views_json'] as String) as List)
        .cast<Map<String, dynamic>>();

    engine.transaction(() {
      // 1. Limpa tabelas na ordem de integridade referencial
      engine.db.execute('DELETE FROM edges;');
      engine.db.execute('DELETE FROM nodes;');
      engine.db.execute('DELETE FROM schemas;');
      engine.db.execute('DELETE FROM views;');

      // 2. Restaura schemas
      for (final s in schemas) {
        engine.db.execute(
          '''
          INSERT INTO schemas (id, label, fields_json, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?);
          ''',
          [
            s['id'],
            s['label'],
            s['fields_json'],
            s['created_at'],
            s['updated_at'],
          ],
        );
      }

      // 3. Restaura nodes
      for (final n in nodes) {
        engine.db.execute(
          '''
          INSERT INTO nodes (id, schema_id, label, tags_json, data_json, content_md, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            n['id'],
            n['schema_id'],
            n['label'],
            n['tags_json'],
            n['data_json'],
            n['content_md'],
            n['created_at'],
            n['updated_at'],
          ],
        );
      }

      // 4. Restaura edges
      for (final e in edges) {
        engine.db.execute(
          '''
          INSERT INTO edges (id, source_id, target_id, relation, meta_json, created_at)
          VALUES (?, ?, ?, ?, ?, ?);
          ''',
          [
            e['id'],
            e['source_id'],
            e['target_id'],
            e['relation'],
            e['meta_json'],
            e['created_at'],
          ],
        );
      }

      // 5. Restaura views
      for (final v in views) {
        engine.db.execute(
          '''
          INSERT INTO views (id, name, layout_tree_json, is_active, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?);
          ''',
          [
            v['id'],
            v['name'],
            v['layout_tree_json'],
            v['is_active'],
            v['created_at'],
            v['updated_at'],
          ],
        );
      }
    });

    repository.notifyExternalMutation();
    return true;
  }

  /// Lista os nomes de todos os snapshots registrados.
  Future<List<String>> listSnapshots() async {
    final rows = engine.db.select(
      'SELECT name FROM snapshots ORDER BY created_at DESC;',
    );
    return rows.map((r) => r['name'] as String).toList();
  }
}
