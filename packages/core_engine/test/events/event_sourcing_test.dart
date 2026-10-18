import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('MutationEvent DTO Suite', () {
    test('serializes and deserializes MutationEvent correctly', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final event = MutationEvent(
        eventId: 'evt_001',
        command: 'UPSERT_NODE',
        affectedIds: const ['node_1'],
        beforeState: const {
          'label': 'Antigo',
          'data': {'val': 10}
        },
        afterState: const {
          'label': 'Novo',
          'data': {'val': 20}
        },
        timestamp: now,
      );

      final json = event.toJson();
      expect(json['event_id'], equals('evt_001'));
      expect(json['command'], equals('UPSERT_NODE'));
      expect(json['affected_ids'], equals(['node_1']));
      expect(
          json['before_state'],
          equals({
            'label': 'Antigo',
            'data': {'val': 10}
          }));
      expect(
          json['after_state'],
          equals({
            'label': 'Novo',
            'data': {'val': 20}
          }));
      expect(json['timestamp'], equals(now));

      final restored = MutationEvent.fromJson(json);
      expect(restored.eventId, equals(event.eventId));
      expect(restored.command, equals(event.command));
      expect(restored.affectedIds, equals(event.affectedIds));
      expect(restored.beforeState, equals(event.beforeState));
      expect(restored.afterState, equals(event.afterState));
      expect(restored.timestamp, equals(event.timestamp));
      expect(restored, equals(event));
      expect(restored.hashCode, equals(event.hashCode));
    });

    test('deserializes from SQLite row format with json strings and snake_case',
        () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final sqliteRowMap = {
        'event_id': 'evt_sql_1',
        'command': 'DELETE_NODE',
        'affected_ids_json': '["node_del_1", "node_del_2"]',
        'before_state_json': '{"id": "node_del_1", "label": "Deletado"}',
        'after_state_json': null,
        'timestamp': now,
      };

      final event = MutationEvent.fromJson(sqliteRowMap);
      expect(event.eventId, equals('evt_sql_1'));
      expect(event.command, equals('DELETE_NODE'));
      expect(event.affectedIds, equals(['node_del_1', 'node_del_2']));
      expect(event.beforeState!['label'], equals('Deletado'));
      expect(event.afterState, isNull);
      expect(event.timestamp, equals(now));
    });
  });

  group('EventSourcingManager Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager manager;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      manager = EventSourcingManager(engine: engine, repository: repository);
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    test(
        'recordEvent stores events in events_log and getHistory returns them LIFO',
        () async {
      final id1 = await manager.recordEvent(
        command: 'CREATE_NODE',
        affectedIds: ['n1'],
        beforeState: null,
        afterState: {'id': 'n1', 'label': 'N1'},
      );

      final id2 = await manager.recordEvent(
        command: 'PATCH_NODE',
        affectedIds: ['n1'],
        beforeState: {'id': 'n1', 'label': 'N1'},
        afterState: {'id': 'n1', 'label': 'N1_Patched'},
      );

      final history = await manager.getHistory(limit: 10);
      expect(history.length, equals(2));
      expect(history.first.eventId, equals(id2));
      expect(history.last.eventId, equals(id1));
      expect(history.first.command, equals('PATCH_NODE'));
      expect(history.last.command, equals('CREATE_NODE'));
    });

    test('undo(1) after node creation deletes the node and cascades edges',
        () async {
      final now = DateTime.now();
      final nodeA = NodeEntity(
          id: 'node_a', label: 'Node A', createdAt: now, updatedAt: now);
      await repository.upsertNode(nodeA);

      // Limpa events_log para isolar o evento de criação de nodeB
      engine.db.execute('DELETE FROM events_log;');

      final nodeB = NodeEntity(
          id: 'node_b', label: 'Node B', createdAt: now, updatedAt: now);
      await repository.upsertNode(nodeB);

      // Insere aresta diretamente no banco sem registrar como último evento,
      // garantindo que o último evento no log seja o nó B
      final edge = EdgeEntity(
        id: 'e_ab',
        sourceId: 'node_a',
        targetId: 'node_b',
        relation: 'LINKS',
        createdAt: now,
      );
      engine.db.execute(
        '''
        INSERT INTO edges (id, source_id, target_id, relation, meta_json, created_at)
        VALUES (?, ?, ?, ?, ?, ?);
        ''',
        [
          edge.id,
          edge.sourceId,
          edge.targetId,
          edge.relation,
          '{}',
          now.millisecondsSinceEpoch
        ],
      );

      expect(await repository.getNode('node_b'), isNotNull);
      expect(await repository.queryEdges(), isNotEmpty);

      // Executa undo(1) do evento de criação do nó B
      final success = await manager.undo(steps: 1);
      expect(success, isTrue);

      // Nó B deve ter sido deletado
      expect(await repository.getNode('node_b'), isNull);
      // Nó A ainda existe
      expect(await repository.getNode('node_a'), isNotNull);
      // Aresta deve ter sido cascateada pelo SQLite
      expect(await repository.queryEdges(), isEmpty);

      // events_log deve estar vazio
      final history = await manager.getHistory();
      expect(history, isEmpty);
    });

    test('undo(1) after patch recovers exact beforeState', () async {
      final now = DateTime.now();
      final originalNode = NodeEntity(
        id: 'node_cfg',
        label: 'Config Inicial',
        data: const {'theme': 'light', 'zoom': 1.0},
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(originalNode);

      // Limpa log de eventos antes do patch
      engine.db.execute('DELETE FROM events_log;');

      final patchedNode = originalNode.copyWith(
        label: 'Config Alterada',
        data: const {'theme': 'dark', 'zoom': 1.5},
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(patchedNode);

      // Registra evento de mutação com beforeState e afterState
      engine.db.execute('DELETE FROM events_log;');
      await manager.recordEvent(
        command: 'PATCH_NODE',
        affectedIds: ['node_cfg'],
        beforeState: originalNode.toJson(),
        afterState: patchedNode.toJson(),
      );

      final current = await repository.getNode('node_cfg');
      expect(current!.label, equals('Config Alterada'));
      expect(current.data['theme'], equals('dark'));
      expect(current.data['zoom'], equals(1.5));

      // Executa undo
      final success = await manager.undo(steps: 1);
      expect(success, isTrue);

      final recovered = await repository.getNode('node_cfg');
      expect(recovered, isNotNull);
      expect(recovered!.label, equals('Config Inicial'));
      expect(recovered.data['theme'], equals('light'));
      expect(recovered.data['zoom'], equals(1.0));
    });

    test('undo with multiple steps rewinds in reverse order (LIFO)', () async {
      // Limpa log para isolar o teste
      engine.db.execute('DELETE FROM events_log;');

      final now = DateTime.now();
      final n1 = NodeEntity(
          id: 'n_step_1', label: 'Step 1', createdAt: now, updatedAt: now);
      final n2 = NodeEntity(
          id: 'n_step_2', label: 'Step 2', createdAt: now, updatedAt: now);
      final n3 = NodeEntity(
          id: 'n_step_3', label: 'Step 3', createdAt: now, updatedAt: now);

      await repository.upsertNode(n1);
      await repository.upsertNode(n2);
      await repository.upsertNode(n3);

      expect((await repository.queryNodes()).length, equals(3));
      expect((await manager.getHistory()).length, equals(3));

      // Desfaz 2 passos (deve remover n3 e n2, mantendo n1)
      final success = await manager.undo(steps: 2);
      expect(success, isTrue);

      final nodes = await repository.queryNodes();
      expect(nodes.length, equals(1));
      expect(nodes.first.id, equals('n_step_1'));
      expect(await repository.getNode('n_step_2'), isNull);
      expect(await repository.getNode('n_step_3'), isNull);

      final history = await manager.getHistory();
      expect(history.length, equals(1));
      expect(history.first.affectedIds, equals(['n_step_1']));
    });

    test('undo returns false when there are no events to undo or steps <= 0',
        () async {
      expect(await manager.undo(steps: 1), isFalse);
      expect(await manager.undo(steps: 0), isFalse);
      expect(await manager.undo(steps: -2), isFalse);
    });

    test(
        'Snapshots suite: createSnapshot, listSnapshots and restoreSnapshot restore exact database state',
        () async {
      final now = DateTime.now();

      // 1. Cria dados base
      final schema = SchemaDefinition(
        id: 'sch_base',
        label: 'Schema Base',
        createdAt: now,
        updatedAt: now,
        fields: {
          'code': const FieldDefinition(
              name: 'code', type: FieldType.string, required: true),
        },
      );
      await repository.upsertSchema(schema);

      final nodeA = NodeEntity(
        id: 'base_node_a',
        schemaId: 'sch_base',
        label: 'Node Base A',
        data: const {'code': 'A1'},
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(nodeA);

      final view = ViewDefinition(
        id: 'v_base',
        name: 'View Base',
        layoutTreeJson: '{"type": "grid"}',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertView(view);

      // 2. Cria snapshot "base_state"
      final snapName = await manager.createSnapshot('base_state');
      expect(snapName, equals('base_state'));

      final snapshots = await manager.listSnapshots();
      expect(snapshots, contains('base_state'));

      // 3. Modifica o banco criando nós adicionais, arestas e novo schema
      final nodeB = NodeEntity(
        id: 'mod_node_b',
        schemaId: 'sch_base',
        label: 'Node B Novo',
        data: const {'code': 'B2'},
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(nodeB);

      final edge = EdgeEntity(
        id: 'edge_ab',
        sourceId: 'base_node_a',
        targetId: 'mod_node_b',
        relation: 'DEPENDS',
        createdAt: now,
      );
      await repository.linkEdge(edge);

      expect((await repository.queryNodes()).length, equals(2));
      expect((await repository.queryEdges()).length, equals(1));

      // 4. Restaura o snapshot "base_state"
      final restored = await manager.restoreSnapshot('base_state');
      expect(restored, isTrue);

      // 5. Verifica que o banco voltou factualmente ao estado exato inicial
      final nodesAfter = await repository.queryNodes();
      expect(nodesAfter.length, equals(1));
      expect(nodesAfter.first.id, equals('base_node_a'));

      final edgesAfter = await repository.queryEdges();
      expect(edgesAfter, isEmpty);

      final schemaAfter = await repository.getSchema('sch_base');
      expect(schemaAfter, isNotNull);
      expect(schemaAfter!.label, equals('Schema Base'));

      final activeView = await repository.getActiveView();
      expect(activeView, isNotNull);
      expect(activeView!.id, equals('v_base'));

      // 6. Tentar restaurar snapshot inexistente retorna false
      expect(await manager.restoreSnapshot('non_existent_snapshot'), isFalse);

      // 7. Nome vazio de snapshot lança ArgumentError
      expect(
          () => manager.createSnapshot('   '), throwsA(isA<ArgumentError>()));
    });

    test(
        'undo(1) after edge creation deletes the edge without deleting connected nodes',
        () async {
      final now = DateTime.now();
      final node1 = NodeEntity(
          id: 'src_node', label: 'Source', createdAt: now, updatedAt: now);
      final node2 = NodeEntity(
          id: 'tgt_node', label: 'Target', createdAt: now, updatedAt: now);
      await repository.upsertNode(node1);
      await repository.upsertNode(node2);

      engine.db.execute('DELETE FROM events_log;');

      final edge = EdgeEntity(
        id: 'e_link_1',
        sourceId: 'src_node',
        targetId: 'tgt_node',
        relation: 'FOLLOWS',
        createdAt: now,
      );
      await repository.linkEdge(edge);

      expect(await repository.queryEdges(), isNotEmpty);

      final success = await manager.undo(steps: 1);
      expect(success, isTrue);

      expect(await repository.queryEdges(), isEmpty);
      expect(await repository.getNode('src_node'), isNotNull);
      expect(await repository.getNode('tgt_node'), isNotNull);
    });

    test('undo(1) after schema update restores previous schema definition',
        () async {
      final now = DateTime.now();
      final schemaV1 = SchemaDefinition(
        id: 'sch_dyn',
        label: 'Versao 1',
        fields: {
          'title': const FieldDefinition(name: 'title', type: FieldType.string),
        },
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertSchema(schemaV1);

      final schemaV2 = SchemaDefinition(
        id: 'sch_dyn',
        label: 'Versao 2',
        fields: {
          'title': const FieldDefinition(name: 'title', type: FieldType.string),
          'extra': const FieldDefinition(name: 'extra', type: FieldType.number),
        },
        createdAt: now,
        updatedAt: DateTime.now(),
      );

      await repository.upsertSchema(schemaV2);
      engine.db.execute('DELETE FROM events_log;');
      await manager.recordEvent(
        command: 'UPSERT_SCHEMA',
        affectedIds: ['sch_dyn'],
        beforeState: schemaV1.toJson(),
        afterState: schemaV2.toJson(),
      );

      final current = await repository.getSchema('sch_dyn');
      expect(current!.label, equals('Versao 2'));
      expect(current.fields.containsKey('extra'), isTrue);

      final success = await manager.undo(steps: 1);
      expect(success, isTrue);

      final recovered = await repository.getSchema('sch_dyn');
      expect(recovered!.label, equals('Versao 1'));
      expect(recovered.fields.containsKey('extra'), isFalse);
    });

    test('undo(1) after view creation deletes view', () async {
      final now = DateTime.now();
      final view = ViewDefinition(
        id: 'temp_view',
        name: 'Temporary View',
        layoutTreeJson: '{"type": "single"}',
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertView(view);

      expect(await repository.getView('temp_view'), isNotNull);

      final success = await manager.undo(steps: 1);
      expect(success, isTrue);

      expect(await repository.getView('temp_view'), isNull);
    });
  });
}
