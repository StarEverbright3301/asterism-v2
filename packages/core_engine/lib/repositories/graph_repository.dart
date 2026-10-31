import 'dart:async';
import 'dart:convert';
import 'package:sqlite3/sqlite3.dart';

import '../database/schema_definition.dart';
import '../database/sqlite_engine.dart';
import '../models/edge_entity.dart';
import '../models/node_entity.dart';
import '../models/view_definition.dart';

/// Contrato formal para manipulação do grafo relacional, esquemas e visualizações.
abstract class GraphRepository {
  /// Registra ou atualiza um [SchemaDefinition].
  Future<void> upsertSchema(SchemaDefinition schema);

  /// Recupera um esquema pelo seu [id], retornando `null` se não existir.
  Future<SchemaDefinition?> getSchema(String id);

  /// Lista todos os esquemas cadastrados.
  Future<List<SchemaDefinition>> listSchemas();

  /// Remove um esquema pelo seu [id].
  Future<void> deleteSchema(String id);

  /// Cria ou atualiza um [NodeEntity].
  Future<void> upsertNode(NodeEntity node);

  /// Atualiza parcialmente os campos de dados (`data`) de um nó.
  Future<void> patchNode(String id, Map<String, dynamic> dataPatch);

  /// Recupera um nó pelo seu [id], retornando `null` se não existir.
  Future<NodeEntity?> getNode(String id);

  /// Consulta nós filtrando opcionalmente por [schemaId], [tag] ou busca de texto em label/contentMd.
  Future<List<NodeEntity>> queryNodes(
      {String? schemaId, String? tag, String? search});

  /// Remove um nó pelo seu [id].
  Future<void> deleteNode(String id);

  /// Conecta dois nós através de uma aresta direcionada [edge].
  Future<void> linkEdge(EdgeEntity edge);

  /// Desconecta nós removendo a aresta correspondente a [sourceId], [targetId] e [relation].
  Future<void> unlinkEdge(String sourceId, String targetId, String relation);

  /// Consulta arestas no grafo com filtros combináveis.
  Future<List<EdgeEntity>> queryEdges(
      {String? sourceId, String? targetId, String? relation});

  /// Cria ou atualiza uma definição de [view].
  Future<void> upsertView(ViewDefinition view);

  /// Recupera uma vista pelo [id].
  Future<ViewDefinition?> getView(String id);

  /// Define a vista com [viewId] como a única ativa.
  Future<void> setActiveView(String viewId);

  /// Recupera a vista atualmente ativa, ou `null` se nenhuma estiver ativa.
  Future<ViewDefinition?> getActiveView();

  /// Lista todas as vistas cadastradas.
  Future<List<ViewDefinition>> listViews();

  /// Stream reativa que emite a lista de nós imediatamente e a cada mutação de nós.
  Stream<List<NodeEntity>> watchNodes({String? schemaId, String? tag});

  /// Stream reativa que emite a vista ativa imediatamente e a cada alteração de vista ativa.
  Stream<ViewDefinition?> watchActiveView();

  /// Retorna a contagem total de nós no banco de dados.
  Future<int> countNodes();

  /// Executa checkpoint TRUNCATE do WAL e compacta o banco via VACUUM.
  Future<void> compactDatabase();

  /// Notifica os assinantes de streams reativas sobre mutações externas (ex.: undo/reversão/snapshot).
  void notifyExternalMutation();

  /// Encerra as streams e fecha a conexão com o banco de dados.
  void close();
}

/// Implementação de alta performance do [GraphRepository] baseada em SQLite.
class SqliteGraphRepository implements GraphRepository {
  final SqliteEngine _engine;
  final bool _ownsEngine;
  bool _isCompacting = false;

  /// Retorna a instância do [SqliteEngine] subjacente.
  SqliteEngine get engine => _engine;

  final StreamController<void> _nodeEventController =
      StreamController<void>.broadcast();
  final StreamController<void> _activeViewEventController =
      StreamController<void>.broadcast();

  SqliteGraphRepository(this._engine) : _ownsEngine = false;

  /// Cria um repositório com banco SQLite em memória.
  factory SqliteGraphRepository.inMemory() {
    return SqliteGraphRepository._withOwnedEngine(SqliteEngine.inMemory());
  }

  /// Cria um repositório com banco SQLite apontando para um arquivo no disco.
  factory SqliteGraphRepository.openFile(String path) {
    return SqliteGraphRepository._withOwnedEngine(SqliteEngine.openFile(path));
  }

  SqliteGraphRepository._withOwnedEngine(this._engine) : _ownsEngine = true;

  static int _repoEventSeq = 0;

  void _logEvent({
    required String command,
    required List<String> affectedIds,
    Map<String, dynamic>? beforeState,
    Map<String, dynamic>? afterState,
  }) {
    final eventId =
        'evt_${DateTime.now().microsecondsSinceEpoch}_${++_repoEventSeq}_${affectedIds.isNotEmpty ? affectedIds.first : '0'}';
    _engine.db.execute(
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
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  // ==========================================
  // SCHEMAS CRUD
  // ==========================================

  @override
  Future<void> upsertSchema(SchemaDefinition schema) async {
    final existing = await getSchema(schema.id);
    _engine.transaction(() {
      final fieldsJson =
          jsonEncode(schema.fields.map((k, v) => MapEntry(k, v.toJson())));
      _engine.db.execute(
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
      _logEvent(
        command: 'UPSERT_SCHEMA',
        affectedIds: [schema.id],
        beforeState: existing?.toJson(),
        afterState: schema.toJson(),
      );
    });
  }

  @override
  Future<SchemaDefinition?> getSchema(String id) async {
    final rows = _engine.db.select('SELECT * FROM schemas WHERE id = ?;', [id]);
    if (rows.isEmpty) return null;
    return _rowToSchema(rows.first);
  }

  @override
  Future<List<SchemaDefinition>> listSchemas() async {
    final rows = _engine.db.select('SELECT * FROM schemas ORDER BY label ASC;');
    return rows.map(_rowToSchema).toList();
  }

  @override
  Future<void> deleteSchema(String id) async {
    final existing = await getSchema(id);
    _engine.transaction(() {
      _engine.db.execute('DELETE FROM schemas WHERE id = ?;', [id]);
      _logEvent(
        command: 'DELETE_SCHEMA',
        affectedIds: [id],
        beforeState: existing?.toJson(),
      );
    });
  }

  // ==========================================
  // NODES CRUD & SEARCH
  // ==========================================

  @override
  Future<void> upsertNode(NodeEntity node) async {
    if (node.schemaId != null) {
      final schema = await getSchema(node.schemaId!);
      if (schema != null) {
        schema.assertValidData(node.data);
      }
    }

    final existing = await getNode(node.id);
    _engine.transaction(() {
      _engine.db.execute(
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
      _logEvent(
        command: 'UPSERT_NODE',
        affectedIds: [node.id],
        beforeState: existing?.toJson(),
        afterState: node.toJson(),
      );
    });

    if (!_nodeEventController.isClosed) {
      _nodeEventController.add(null);
    }
  }

  @override
  Future<void> patchNode(String id, Map<String, dynamic> dataPatch) async {
    final existing = await getNode(id);
    if (existing == null) {
      throw StateError('Impossível aplicar patch: Nó "$id" não encontrado.');
    }

    final mergedData = Map<String, dynamic>.from(existing.data)
      ..addAll(dataPatch);
    final updatedNode = existing.copyWith(
      data: mergedData,
      updatedAt: DateTime.now(),
    );

    await upsertNode(updatedNode);
  }

  @override
  Future<NodeEntity?> getNode(String id) async {
    final rows = _engine.db.select('SELECT * FROM nodes WHERE id = ?;', [id]);
    if (rows.isEmpty) return null;
    return _rowToNode(rows.first);
  }

  @override
  Future<List<NodeEntity>> queryNodes(
      {String? schemaId, String? tag, String? search}) async {
    final whereClauses = <String>[];
    final params = <dynamic>[];

    if (schemaId != null) {
      whereClauses.add('schema_id = ?');
      params.add(schemaId);
    }

    if (search != null && search.trim().isNotEmpty) {
      whereClauses.add('(label LIKE ? OR content_md LIKE ?)');
      final term = '%${search.trim()}%';
      params.add(term);
      params.add(term);
    }

    final whereSql =
        whereClauses.isNotEmpty ? 'WHERE ${whereClauses.join(' AND ')}' : '';
    final sql = 'SELECT * FROM nodes $whereSql ORDER BY updated_at DESC;';
    final rows = _engine.db.select(sql, params);
    var nodes = rows.map(_rowToNode).toList();

    if (tag != null && tag.isNotEmpty) {
      nodes = nodes.where((n) => n.tags.contains(tag)).toList();
    }

    return nodes;
  }

  @override
  Future<void> deleteNode(String id) async {
    final existing = await getNode(id);
    _engine.transaction(() {
      _engine.db.execute('DELETE FROM nodes WHERE id = ?;', [id]);
      _logEvent(
        command: 'DELETE_NODE',
        affectedIds: [id],
        beforeState: existing?.toJson(),
      );
    });

    if (!_nodeEventController.isClosed) {
      _nodeEventController.add(null);
    }
  }

  // ==========================================
  // EDGES CRUD & GRAPH TRAVERSAL
  // ==========================================

  @override
  Future<void> linkEdge(EdgeEntity edge) async {
    final existingRows = _engine.db.select(
      'SELECT * FROM edges WHERE id = ?;',
      [edge.id],
    );
    final existingEdge =
        existingRows.isNotEmpty ? _rowToEdge(existingRows.first) : null;

    _engine.transaction(() {
      _engine.db.execute(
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
      _logEvent(
        command: 'LINK_EDGE',
        affectedIds: [edge.id, edge.sourceId, edge.targetId],
        beforeState: existingEdge?.toJson(),
        afterState: edge.toJson(),
      );
    });

    if (!_nodeEventController.isClosed) {
      _nodeEventController.add(null);
    }
  }

  @override
  Future<void> unlinkEdge(
      String sourceId, String targetId, String relation) async {
    final existingRows = _engine.db.select(
      'SELECT * FROM edges WHERE source_id = ? AND target_id = ? AND relation = ?;',
      [sourceId, targetId, relation],
    );
    final existingEdge =
        existingRows.isNotEmpty ? _rowToEdge(existingRows.first) : null;

    _engine.transaction(() {
      _engine.db.execute(
        'DELETE FROM edges WHERE source_id = ? AND target_id = ? AND relation = ?;',
        [sourceId, targetId, relation],
      );
      _logEvent(
        command: 'UNLINK_EDGE',
        affectedIds: [
          if (existingEdge != null) existingEdge.id,
          sourceId,
          targetId,
        ],
        beforeState: existingEdge?.toJson(),
      );
    });

    if (!_nodeEventController.isClosed) {
      _nodeEventController.add(null);
    }
  }

  @override
  Future<List<EdgeEntity>> queryEdges(
      {String? sourceId, String? targetId, String? relation}) async {
    final whereClauses = <String>[];
    final params = <dynamic>[];

    if (sourceId != null) {
      whereClauses.add('source_id = ?');
      params.add(sourceId);
    }
    if (targetId != null) {
      whereClauses.add('target_id = ?');
      params.add(targetId);
    }
    if (relation != null) {
      whereClauses.add('relation = ?');
      params.add(relation);
    }

    final whereSql =
        whereClauses.isNotEmpty ? 'WHERE ${whereClauses.join(' AND ')}' : '';
    final sql = 'SELECT * FROM edges $whereSql ORDER BY created_at ASC;';
    final rows = _engine.db.select(sql, params);
    return rows.map(_rowToEdge).toList();
  }

  // ==========================================
  // VIEWS MANAGEMENT
  // ==========================================

  @override
  Future<void> upsertView(ViewDefinition view) async {
    _engine.transaction(() {
      if (view.isActive) {
        _engine.db.execute(
            'UPDATE views SET is_active = 0 WHERE id != ?;', [view.id]);
      }
      _engine.db.execute(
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
      _logEvent(
        command: 'UPSERT_VIEW',
        affectedIds: [view.id],
        afterState: view.toJson(),
      );
    });

    if (view.isActive && !_activeViewEventController.isClosed) {
      _activeViewEventController.add(null);
    }
  }

  @override
  Future<ViewDefinition?> getView(String id) async {
    final rows = _engine.db.select('SELECT * FROM views WHERE id = ?;', [id]);
    if (rows.isEmpty) return null;
    return _rowToView(rows.first);
  }

  @override
  Future<void> setActiveView(String viewId) async {
    _engine.transaction(() {
      _engine.db.execute('UPDATE views SET is_active = 0;');
      _engine.db.execute(
        'UPDATE views SET is_active = 1, updated_at = ? WHERE id = ?;',
        [DateTime.now().millisecondsSinceEpoch, viewId],
      );
      _logEvent(command: 'SET_ACTIVE_VIEW', affectedIds: [viewId]);
    });

    if (!_activeViewEventController.isClosed) {
      _activeViewEventController.add(null);
    }
  }

  @override
  Future<ViewDefinition?> getActiveView() async {
    final rows =
        _engine.db.select('SELECT * FROM views WHERE is_active = 1 LIMIT 1;');
    if (rows.isEmpty) return null;
    return _rowToView(rows.first);
  }

  @override
  Future<List<ViewDefinition>> listViews() async {
    final rows =
        _engine.db.select('SELECT * FROM views ORDER BY updated_at DESC;');
    return rows.map(_rowToView).toList();
  }

  // ==========================================
  // STREAMS REATIVAS
  // ==========================================

  @override
  Stream<List<NodeEntity>> watchNodes({String? schemaId, String? tag}) {
    late StreamController<List<NodeEntity>> controller;
    StreamSubscription<void>? sub;

    Future<void> emitCurrent() async {
      if (controller.isClosed || _isCompacting) return;
      try {
        final nodes = await queryNodes(schemaId: schemaId, tag: tag);
        if (!controller.isClosed && !_isCompacting) {
          controller.add(nodes);
        }
      } catch (e, st) {
        if (!controller.isClosed && !_isCompacting) {
          controller.addError(e, st);
        }
      }
    }

    controller = StreamController<List<NodeEntity>>.broadcast(
      onListen: () {
        emitCurrent();
        sub = _nodeEventController.stream.listen((_) => emitCurrent());
      },
      onCancel: () {
        sub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Stream<ViewDefinition?> watchActiveView() {
    late StreamController<ViewDefinition?> controller;
    StreamSubscription<void>? sub;

    Future<void> emitCurrent() async {
      if (controller.isClosed || _isCompacting) return;
      try {
        final view = await getActiveView();
        if (!controller.isClosed && !_isCompacting) {
          controller.add(view);
        }
      } catch (e, st) {
        if (!controller.isClosed && !_isCompacting) {
          controller.addError(e, st);
        }
      }
    }

    controller = StreamController<ViewDefinition?>.broadcast(
      onListen: () {
        emitCurrent();
        sub = _activeViewEventController.stream.listen((_) => emitCurrent());
      },
      onCancel: () {
        sub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Future<int> countNodes() async {
    final rows = _engine.db.select('SELECT COUNT(*) AS cnt FROM nodes;');
    if (rows.isEmpty) return 0;
    return (rows.first['cnt'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> compactDatabase() async {
    _isCompacting = true;
    try {
      _engine.compactDatabase();
    } finally {
      _isCompacting = false;
    }
    notifyExternalMutation();
  }

  @override
  void notifyExternalMutation() {
    if (!_nodeEventController.isClosed) {
      _nodeEventController.add(null);
    }
    if (!_activeViewEventController.isClosed) {
      _activeViewEventController.add(null);
    }
  }

  // ==========================================
  // MAPEADORES PRIVADOS
  // ==========================================

  SchemaDefinition _rowToSchema(Row row) {
    return SchemaDefinition.fromJson({
      'id': row['id'],
      'label': row['label'],
      'fields': row['fields_json'],
      'created_at': row['created_at'],
      'updated_at': row['updated_at'],
    });
  }

  NodeEntity _rowToNode(Row row) {
    return NodeEntity.fromJson({
      'id': row['id'],
      'schema_id': row['schema_id'],
      'label': row['label'],
      'tags_json': row['tags_json'],
      'data_json': row['data_json'],
      'content_md': row['content_md'],
      'created_at': row['created_at'],
      'updated_at': row['updated_at'],
    });
  }

  EdgeEntity _rowToEdge(Row row) {
    return EdgeEntity.fromJson({
      'id': row['id'],
      'source_id': row['source_id'],
      'target_id': row['target_id'],
      'relation': row['relation'],
      'meta_json': row['meta_json'],
      'created_at': row['created_at'],
    });
  }

  ViewDefinition _rowToView(Row row) {
    return ViewDefinition.fromJson({
      'id': row['id'],
      'name': row['name'],
      'layout_tree_json': row['layout_tree_json'],
      'is_active': row['is_active'],
      'created_at': row['created_at'],
      'updated_at': row['updated_at'],
    });
  }

  /// Fecha os controladores de stream e realiza checkpoint/fechamento explícito do engine.
  void closeWithEngineCheckpoint() {
    _nodeEventController.close();
    _activeViewEventController.close();
    _engine.checkpointAndClose();
  }

  @override
  void close() {
    _nodeEventController.close();
    _activeViewEventController.close();
    if (_ownsEngine) {
      _engine.checkpointAndClose();
    }
  }
}
