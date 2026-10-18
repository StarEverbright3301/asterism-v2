import 'dart:io';
import 'package:core_engine/core_engine.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  group('SqliteEngine & DDL Suite', () {
    test('in-memory engine initializes all 5 tables and enforces foreign keys',
        () {
      final engine = SqliteEngine.inMemory();

      // Verifica foreign_keys ligado
      final fkResult = engine.db.select('PRAGMA foreign_keys;');
      expect(fkResult.first.values.first, equals(1));

      // Verifica a existência das 5 tabelas
      final tables = engine.db
          .select(
              "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;")
          .map((row) => row['name'] as String)
          .toSet();

      expect(tables,
          containsAll(['schemas', 'nodes', 'edges', 'views', 'events_log']));

      engine.close();
    });

    test('openFile persists and closes cleanly', () {
      final tempDir = Directory.systemTemp.createTempSync('asterism_test_');
      final dbPath = '${tempDir.path}${Platform.pathSeparator}test.db';

      final engine = SqliteEngine.openFile(dbPath);
      engine.db.execute(
          "INSERT INTO schemas (id, label, fields_json, created_at, updated_at) VALUES ('s1', 'Test', '{}', 100, 100);");
      engine.close();

      // Reabre para confirmar persistência
      final reloadedEngine = SqliteEngine.openFile(dbPath);
      final rows = reloadedEngine.db
          .select('SELECT * FROM schemas WHERE id = ?;', ['s1']);
      expect(rows.length, equals(1));
      expect(rows.first['label'], equals('Test'));
      reloadedEngine.close();

      tempDir.deleteSync(recursive: true);
    });

    test('transaction commits on success and rolls back on exception', () {
      final engine = SqliteEngine.inMemory();

      // Sucesso
      engine.transaction(() {
        engine.db.execute(
            "INSERT INTO schemas (id, label, fields_json, created_at, updated_at) VALUES ('s1', 'S1', '{}', 1, 1);");
      });
      expect(
          engine.db
              .select('SELECT COUNT(*) as count FROM schemas;')
              .first['count'],
          equals(1));

      // Rollback
      expect(
        () => engine.transaction(() {
          engine.db.execute(
              "INSERT INTO schemas (id, label, fields_json, created_at, updated_at) VALUES ('s2', 'S2', '{}', 2, 2);");
          throw Exception('Simulated failure');
        }),
        throwsA(isA<Exception>()),
      );

      // s2 não deve ter sido inserido
      expect(
          engine.db
              .select('SELECT COUNT(*) as count FROM schemas;')
              .first['count'],
          equals(1));
      engine.close();
    });
  });

  group('SchemaDefinition & FieldType Validation Suite', () {
    test('validates all 9 field types successfully', () {
      final now = DateTime.now();
      final schema = SchemaDefinition(
        id: 'full_schema',
        label: 'Full Schema',
        createdAt: now,
        updatedAt: now,
        fields: {
          'title': const FieldDefinition(
              name: 'title', type: FieldType.string, required: true),
          'description':
              const FieldDefinition(name: 'description', type: FieldType.text),
          'amount': const FieldDefinition(
              name: 'amount', type: FieldType.number, required: true),
          'is_completed': const FieldDefinition(
              name: 'is_completed', type: FieldType.boolean),
          'priority': const FieldDefinition(
            name: 'priority',
            type: FieldType.enumType,
            enumOptions: ['low', 'medium', 'high'],
          ),
          'icon': const FieldDefinition(name: 'icon', type: FieldType.svgPath),
          'avatar':
              const FieldDefinition(name: 'avatar', type: FieldType.imageUri),
          'parent':
              const FieldDefinition(name: 'parent', type: FieldType.nodeRef),
          'due_date': const FieldDefinition(
              name: 'due_date', type: FieldType.timePoint),
        },
      );

      final validData = {
        'title': 'Comprar Tecido',
        'description': 'Tecido de algodão 2m',
        'amount': 42.5,
        'is_completed': false,
        'priority': 'high',
        'icon': 'M10 10 L20 20 Z',
        'avatar': 'file:///images/avatar.png',
        'parent': 'node_root_001',
        'due_date': 1700000000000,
      };

      expect(schema.validateData(validData), isTrue);
      expect(() => schema.assertValidData(validData), returnsNormally);
    });

    test('fails validation when required fields are missing', () {
      final now = DateTime.now();
      final schema = SchemaDefinition(
        id: 'req_schema',
        label: 'Required Test',
        createdAt: now,
        updatedAt: now,
        fields: {
          'code': const FieldDefinition(
              name: 'code', type: FieldType.string, required: true),
        },
      );

      expect(schema.validateData({}), isFalse);
      expect(
        () => schema.assertValidData({}),
        throwsA(isA<SchemaValidationException>()),
      );
    });

    test(
        'fails validation when field type does not match or enum value is invalid',
        () {
      final now = DateTime.now();
      final schema = SchemaDefinition(
        id: 'type_schema',
        label: 'Type Test',
        createdAt: now,
        updatedAt: now,
        fields: {
          'count': const FieldDefinition(name: 'count', type: FieldType.number),
          'status': const FieldDefinition(
            name: 'status',
            type: FieldType.enumType,
            enumOptions: ['active', 'archived'],
          ),
        },
      );

      // count com string inválida
      expect(schema.validateData({'count': 'not-a-number'}), isFalse);

      // status com valor fora do enum
      expect(schema.validateData({'status': 'pending'}), isFalse);
    });
  });

  group('SqliteGraphRepository - CRUD & Integrity Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    test('Schemas CRUD operations persist and record events', () async {
      final now = DateTime.now();
      final schema = SchemaDefinition(
        id: 'sch_task',
        label: 'Tarefa',
        createdAt: now,
        updatedAt: now,
        fields: {
          'estimate':
              const FieldDefinition(name: 'estimate', type: FieldType.number),
        },
      );

      await repository.upsertSchema(schema);

      final fetched = await repository.getSchema('sch_task');
      expect(fetched, isNotNull);
      expect(fetched!.label, equals('Tarefa'));
      expect(fetched.fields.containsKey('estimate'), isTrue);
      expect(fetched.fields['estimate']!.type, equals(FieldType.number));

      final all = await repository.listSchemas();
      expect(all.length, equals(1));

      await repository.deleteSchema('sch_task');
      final afterDelete = await repository.getSchema('sch_task');
      expect(afterDelete, isNull);

      // Verifica se o events_log registrou os comandos
      final events = engine.db.select(
          'SELECT command, affected_ids_json FROM events_log ORDER BY timestamp ASC;');
      expect(events.length, equals(2));
      expect(events[0]['command'], equals('UPSERT_SCHEMA'));
      expect(events[1]['command'], equals('DELETE_SCHEMA'));
    });

    test('Nodes CRUD, search and schema validation enforcement', () async {
      final now = DateTime.now();

      // 1. Cadastra schema com campo obrigatório
      final schema = SchemaDefinition(
        id: 'sch_item',
        label: 'Item de Inventário',
        createdAt: now,
        updatedAt: now,
        fields: {
          'sku': const FieldDefinition(
              name: 'sku', type: FieldType.string, required: true),
          'qty': const FieldDefinition(name: 'qty', type: FieldType.number),
        },
      );
      await repository.upsertSchema(schema);

      // 2. Tentar inserir nó violando o schema deve falhar
      final invalidNode = NodeEntity(
        id: 'node_invalid',
        schemaId: 'sch_item',
        label: 'Sem SKU',
        createdAt: now,
        updatedAt: now,
        data: {'qty': 10}, // falta 'sku'
      );
      expect(
        () => repository.upsertNode(invalidNode),
        throwsA(isA<SchemaValidationException>()),
      );

      // 3. Inserir nó válido
      final validNode = NodeEntity(
        id: 'node_item_1',
        schemaId: 'sch_item',
        label: 'Linha Azul 100m',
        tags: ['crochê', 'fios'],
        data: {'sku': 'LIN-AZ-100', 'qty': 5},
        contentMd: '# Detalhes do Fio\n100% algodão mercerizado.',
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(validNode);

      final fetched = await repository.getNode('node_item_1');
      expect(fetched, isNotNull);
      expect(fetched!.label, equals('Linha Azul 100m'));
      expect(fetched.tags, equals(['crochê', 'fios']));
      expect(fetched.data['sku'], equals('LIN-AZ-100'));
      expect(fetched.contentMd, contains('100% algodão'));

      // 4. Patch parcial em dados do nó
      await repository
          .patchNode('node_item_1', {'qty': 12, 'color': 'azul-escuro'});
      final patched = await repository.getNode('node_item_1');
      expect(patched!.data['qty'], equals(12));
      expect(patched.data['color'], equals('azul-escuro'));
      expect(patched.data['sku'], equals('LIN-AZ-100')); // preservado

      // 5. Query com filtros (schema, tag, search)
      final bySchema = await repository.queryNodes(schemaId: 'sch_item');
      expect(bySchema.length, equals(1));

      final byTag = await repository.queryNodes(tag: 'crochê');
      expect(byTag.length, equals(1));

      final byMissingTag = await repository.queryNodes(tag: 'agulhas');
      expect(byMissingTag, isEmpty);

      final bySearchLabel = await repository.queryNodes(search: 'Azul');
      expect(bySearchLabel.length, equals(1));

      final bySearchContent =
          await repository.queryNodes(search: 'mercerizado');
      expect(bySearchContent.length, equals(1));

      // 6. Delete
      await repository.deleteNode('node_item_1');
      expect(await repository.getNode('node_item_1'), isNull);
    });

    test('ON DELETE CASCADE deletes connected edges when a node is removed',
        () async {
      final now = DateTime.now();

      // Cria nós A, B, C
      final nodeA = NodeEntity(
          id: 'node_a', label: 'Nó A', createdAt: now, updatedAt: now);
      final nodeB = NodeEntity(
          id: 'node_b', label: 'Nó B', createdAt: now, updatedAt: now);
      final nodeC = NodeEntity(
          id: 'node_c', label: 'Nó C', createdAt: now, updatedAt: now);

      await repository.upsertNode(nodeA);
      await repository.upsertNode(nodeB);
      await repository.upsertNode(nodeC);

      // Liga arestas:
      // edge_1: A -> B
      // edge_2: C -> A
      // edge_3: B -> C
      await repository.linkEdge(EdgeEntity(
        id: 'edge_1',
        sourceId: 'node_a',
        targetId: 'node_b',
        relation: 'DEPENDS_ON',
        createdAt: now,
      ));
      await repository.linkEdge(EdgeEntity(
        id: 'edge_2',
        sourceId: 'node_c',
        targetId: 'node_a',
        relation: 'REFERENCES',
        createdAt: now,
      ));
      await repository.linkEdge(EdgeEntity(
        id: 'edge_3',
        sourceId: 'node_b',
        targetId: 'node_c',
        relation: 'LINKS_TO',
        createdAt: now,
      ));

      expect((await repository.queryEdges()).length, equals(3));

      // Deleta nó A. edge_1 (origem A) e edge_2 (destino A) DEVEM ser apagadas em cascata!
      await repository.deleteNode('node_a');

      final remainingEdges = await repository.queryEdges();
      expect(remainingEdges.length, equals(1));
      expect(remainingEdges.first.id, equals('edge_3'));
      expect(remainingEdges.first.sourceId, equals('node_b'));
      expect(remainingEdges.first.targetId, equals('node_c'));
    });

    test(
        'enforces foreign key constraint failure when linking non-existent nodes',
        () async {
      final now = DateTime.now();
      expect(
        () => repository.linkEdge(EdgeEntity(
          id: 'ghost_edge',
          sourceId: 'non_existent_1',
          targetId: 'non_existent_2',
          relation: 'INVALID',
          createdAt: now,
        )),
        throwsA(isA<SqliteException>()),
      );
    });

    test(
        'ON DELETE SET NULL sets node.schema_id to null when schema is deleted',
        () async {
      final now = DateTime.now();
      final schema = SchemaDefinition(
          id: 'sch_temp', label: 'Temp', createdAt: now, updatedAt: now);
      await repository.upsertSchema(schema);

      final node = NodeEntity(
        id: 'node_temp',
        schemaId: 'sch_temp',
        label: 'Node Com Schema',
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(node);

      expect((await repository.getNode('node_temp'))!.schemaId,
          equals('sch_temp'));

      // Deleta schema
      await repository.deleteSchema('sch_temp');

      // Nó deve existir com schema_id = null
      final updatedNode = await repository.getNode('node_temp');
      expect(updatedNode, isNotNull);
      expect(updatedNode!.schemaId, isNull);
    });

    test('Edges metadata supports coordinates, order and drillDownNode',
        () async {
      final now = DateTime.now();
      final n1 =
          NodeEntity(id: 'p1', label: 'P1', createdAt: now, updatedAt: now);
      final n2 =
          NodeEntity(id: 'p2', label: 'P2', createdAt: now, updatedAt: now);
      await repository.upsertNode(n1);
      await repository.upsertNode(n2);

      final edge = EdgeEntity(
        id: 'e_spatial',
        sourceId: 'p1',
        targetId: 'p2',
        relation: 'HIERARCHY',
        createdAt: now,
        meta: {
          'x': 250.5,
          'y': 140.0,
          'order': 3,
          'drillDownNode': 'subgraph_root_01',
        },
      );
      await repository.linkEdge(edge);

      final fetchedEdges = await repository.queryEdges(relation: 'HIERARCHY');
      expect(fetchedEdges.length, equals(1));
      final loaded = fetchedEdges.first;
      expect(loaded.x, equals(250.5));
      expect(loaded.y, equals(140.0));
      expect(loaded.order, equals(3));
      expect(loaded.drillDownNode, equals('subgraph_root_01'));

      // Desconectar aresta
      await repository.unlinkEdge('p1', 'p2', 'HIERARCHY');
      expect(await repository.queryEdges(relation: 'HIERARCHY'), isEmpty);
    });

    test('Views CRUD and single active view constraint', () async {
      final now = DateTime.now();
      final view1 = ViewDefinition(
        id: 'v1',
        name: 'Visão Padrão',
        layoutTreeJson: '{"type": "split", "ratio": 0.5}',
        isActive: false,
        createdAt: now,
        updatedAt: now,
      );
      final view2 = ViewDefinition(
        id: 'v2',
        name: 'Visão Foco',
        layoutTreeJson: '{"type": "single"}',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );

      await repository.upsertView(view1);
      await repository.upsertView(view2);

      var active = await repository.getActiveView();
      expect(active, isNotNull);
      expect(active!.id, equals('v2'));

      // Chaveia para v1
      await repository.setActiveView('v1');
      active = await repository.getActiveView();
      expect(active!.id, equals('v1'));

      // Confirma que v2 foi desativada
      final v2Reloaded = await repository.getView('v2');
      expect(v2Reloaded!.isActive, isFalse);

      final allViews = await repository.listViews();
      expect(allViews.length, equals(2));
    });

    test(
        'Reactive Streams watchNodes and watchActiveView emit updates in real time',
        () async {
      final now = DateTime.now();

      // 1. watchNodes
      final nodeStream = repository.watchNodes();
      final nodeEmissions = <List<NodeEntity>>[];
      final nodeSub = nodeStream.listen(nodeEmissions.add);

      // Aguarda primeira emissão (vazia)
      await pumpEventQueue();
      expect(nodeEmissions.length, equals(1));
      expect(nodeEmissions.first, isEmpty);

      // Inserção emite novo estado
      final n1 = NodeEntity(
          id: 'n_stream_1', label: 'Primeiro', createdAt: now, updatedAt: now);
      await repository.upsertNode(n1);
      await pumpEventQueue();

      expect(nodeEmissions.length, equals(2));
      expect(nodeEmissions.last.map((n) => n.id), contains('n_stream_1'));

      // Patch emite novo estado
      await repository.patchNode('n_stream_1', {'status': 'done'});
      await pumpEventQueue();
      expect(nodeEmissions.length, equals(3));
      expect(nodeEmissions.last.first.data['status'], equals('done'));

      // Delete emite novo estado
      await repository.deleteNode('n_stream_1');
      await pumpEventQueue();
      expect(nodeEmissions.length, equals(4));
      expect(nodeEmissions.last, isEmpty);

      await nodeSub.cancel();

      // 2. watchActiveView
      final viewStream = repository.watchActiveView();
      final viewEmissions = <ViewDefinition?>[];
      final viewSub = viewStream.listen(viewEmissions.add);

      await pumpEventQueue();
      expect(viewEmissions.length, equals(1));
      expect(viewEmissions.first, isNull);

      final vA = ViewDefinition(
        id: 'view_a',
        name: 'View A',
        layoutTreeJson: '{}',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertView(vA);
      await pumpEventQueue();

      expect(viewEmissions.length, equals(2));
      expect(viewEmissions.last!.id, equals('view_a'));

      await viewSub.cancel();
    });

    test('Filtered watchNodes only reacts to matching criteria', () async {
      final now = DateTime.now();

      final filteredStream = repository.watchNodes(tag: 'urgente');
      final emissions = <List<NodeEntity>>[];
      final sub = filteredStream.listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.length, equals(1));
      expect(emissions.first, isEmpty);

      // Inserir nó com tag não correspondente
      final nNormal = NodeEntity(
        id: 'n_normal',
        label: 'Normal',
        tags: ['baixa'],
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(nNormal);
      await pumpEventQueue();

      // Recebe notificação, mas a lista filtrada continua vazia
      expect(emissions.length, equals(2));
      expect(emissions.last, isEmpty);

      // Inserir nó com a tag 'urgente'
      final nUrgent = NodeEntity(
        id: 'n_urgente',
        label: 'Atenção Imediata',
        tags: ['urgente'],
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(nUrgent);
      await pumpEventQueue();

      expect(emissions.length, equals(3));
      expect(emissions.last.length, equals(1));
      expect(emissions.last.first.id, equals('n_urgente'));

      await sub.cancel();
    });

    test('patchNode on non-existent node throws StateError', () async {
      expect(
        () => repository.patchNode('ghost_node', {'key': 'val'}),
        throwsA(isA<StateError>()),
      );
    });

    test('events_log records audit trails with before and after states',
        () async {
      final now = DateTime.now();
      final node = NodeEntity(
        id: 'audited_node',
        label: 'Original',
        createdAt: now,
        updatedAt: now,
      );
      await repository.upsertNode(node);

      final events = engine.db.select(
        'SELECT command, affected_ids_json, after_state_json FROM events_log WHERE command = ?;',
        ['UPSERT_NODE'],
      );
      expect(events.length, equals(1));
      expect(events.first['affected_ids_json'], contains('audited_node'));
      expect(events.first['after_state_json'], contains('Original'));
    });
  });
}
