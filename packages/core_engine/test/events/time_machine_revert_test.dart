import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('Time Machine Revert & FK Guard Suite (Blindagem #4)', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing = EventSourcingManager(
        engine: engine,
        repository: repository,
      );
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    test(
        'cherryPickRevertEvent blocks isolated schema revert when dependent nodes exist (FK Guard)',
        () async {
      final now = DateTime.now();

      // 1. Create schema
      await repository.upsertSchema(
        SchemaDefinition(
          id: 'character_schema',
          label: 'Personagem',
          fields: const {
            'role': FieldDefinition(name: 'role', type: FieldType.string),
          },
          createdAt: now,
          updatedAt: now,
        ),
      );
      final schemaEvents = await eventSourcing.getHistory(limit: 1);
      final schemaEventId = schemaEvents.first.eventId;

      // 2. Create node depending on character_schema
      await repository.upsertNode(
        NodeEntity(
          id: 'char_lyra',
          schemaId: 'character_schema',
          label: 'Lyra Vhal',
          data: const {'role': 'Cartógrafa'},
          contentMd: '# Lyra Vhal',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 3. Try cherry-pick reverting the schema creation while Lyra Vhal still exists
      final result = await eventSourcing.cherryPickRevertEvent(schemaEventId);

      expect(result.success, isFalse);
      expect(result.revertedCount, equals(0));
      expect(result.blockingDependencies, contains('char_lyra'));
      expect(result.message, contains('character_schema'));
      expect(result.message, contains('Reverter até este ponto'));

      // Schema and node remain intact
      expect(await repository.getSchema('character_schema'), isNotNull);
      expect(await repository.getNode('char_lyra'), isNotNull);
    });

    test(
        'revertToEvent rolls back sequentially in LIFO order up to target event and emits reactive notification',
        () async {
      final now = DateTime.now();
      var nodeStreamEmissions = 0;
      final sub = repository.watchNodes().listen((_) {
        nodeStreamEmissions++;
      });

      // 1. Create schema
      await repository.upsertSchema(
        SchemaDefinition(
          id: 'character_schema',
          label: 'Personagem',
          fields: const {
            'role': FieldDefinition(name: 'role', type: FieldType.string),
          },
          createdAt: now,
          updatedAt: now,
        ),
      );
      final schemaEventId =
          (await eventSourcing.getHistory(limit: 1)).first.eventId;

      // 2. Create node 1
      await repository.upsertNode(
        NodeEntity(
          id: 'char_lyra',
          schemaId: 'character_schema',
          label: 'Lyra Vhal',
          data: const {'role': 'Cartógrafa'},
          contentMd: '# Lyra',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 3. Create node 2
      await repository.upsertNode(
        NodeEntity(
          id: 'char_oren',
          schemaId: 'character_schema',
          label: 'Mestre Oren',
          data: const {'role': 'Arquivista'},
          contentMd: '# Oren',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 4. Link edge between them
      await repository.linkEdge(
        EdgeEntity(
          id: 'edge_1',
          sourceId: 'char_lyra',
          targetId: 'char_oren',
          relation: 'discipula_de',
          createdAt: now,
        ),
      );

      final emissionsBeforeRevert = nodeStreamEmissions;

      // 5. Rollback to schemaEventId (should revert edge_1, char_oren, char_lyra, and character_schema in LIFO order)
      final revertResult = await eventSourcing.revertToEvent(schemaEventId);

      expect(revertResult.success, isTrue);
      expect(revertResult.revertedCount, equals(4));
      expect(await repository.queryNodes(), isEmpty);
      expect(await repository.listSchemas(), isEmpty);
      expect(await repository.queryEdges(), isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(nodeStreamEmissions, greaterThan(emissionsBeforeRevert));

      await sub.cancel();
    });

    test(
        'cherryPickRevertEvent succeeds for isolated node edit or leaf node creation without dependents',
        () async {
      final now = DateTime.now();

      await repository.upsertNode(
        NodeEntity(
          id: 'node_a',
          label: 'Nó A Original',
          contentMd: 'Texto 1',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Edit node_a
      await repository.upsertNode(
        NodeEntity(
          id: 'node_a',
          label: 'Nó A Editado',
          contentMd: 'Texto 2',
          createdAt: now,
          updatedAt: now,
        ),
      );
      final editEventId =
          (await eventSourcing.getHistory(limit: 1)).first.eventId;

      // Create independent node_b after edit
      await repository.upsertNode(
        NodeEntity(
          id: 'node_b',
          label: 'Nó B Independente',
          contentMd: 'Texto B',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Cherry-pick revert the edit on node_a without losing node_b!
      final res = await eventSourcing.cherryPickRevertEvent(editEventId);
      expect(res.success, isTrue);
      expect(res.revertedCount, equals(1));

      final nodeA = await repository.getNode('node_a');
      final nodeB = await repository.getNode('node_b');
      expect(nodeA?.label, equals('Nó A Original'));
      expect(nodeB?.label, equals('Nó B Independente'));
    });
  });
}
