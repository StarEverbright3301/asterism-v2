import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('IpcCommandDispatcher Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late IpcCommandDispatcher dispatcher;
    late IpcCommandDispatcher secureDispatcher;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing =
          EventSourcingManager(engine: engine, repository: repository);
      dispatcher = IpcCommandDispatcher(
        repository: repository,
        eventSourcing: eventSourcing,
      );
      secureDispatcher = IpcCommandDispatcher(
        repository: repository,
        eventSourcing: eventSourcing,
        expectedToken: 'secret_token_123',
      );
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    group('Token Authentication', () {
      test('rejects request when expectedToken does not match', () async {
        const req = CommandRequest(
          id: 'req_auth_1',
          domain: 'node',
          action: 'list',
          token: 'wrong_token',
        );

        final res = await secureDispatcher.dispatch(req);
        expect(res.ok, isFalse);
        expect(res.error, contains('Unauthorized IPC token'));
        expect(res.command, equals('node.list'));
      });

      test('allows request when expectedToken matches', () async {
        const req = CommandRequest(
          id: 'req_auth_2',
          domain: 'view',
          action: 'list',
          token: 'secret_token_123',
        );

        final res = await secureDispatcher.dispatch(req);
        expect(res.ok, isTrue);
        expect(res.error, isNull);
      });

      test('allows any request when expectedToken is null', () async {
        const req = CommandRequest(
          id: 'req_auth_3',
          domain: 'view',
          action: 'list',
        );

        final res = await dispatcher.dispatch(req);
        expect(res.ok, isTrue);
      });
    });

    group('Schema Domain', () {
      test('upsert, get, list and delete schema', () async {
        // 1. upsert
        const upsertReq = CommandRequest(
          id: 'sch_1',
          domain: 'schema',
          action: 'upsert',
          payload: {
            'id': 'task_schema',
            'label': 'Task',
            'fields': {
              'priority': {
                'name': 'priority',
                'type': 'string',
                'required': true
              },
            },
          },
        );

        final upsertRes = await dispatcher.dispatch(upsertReq);
        expect(upsertRes.ok, isTrue);
        expect(upsertRes.command, equals('schema.upsert'));
        expect(upsertRes.affectedIds, equals(['task_schema']));
        expect(upsertRes.data['schema']['label'], equals('Task'));

        // 2. get
        const getReq = CommandRequest(
          id: 'sch_2',
          domain: 'schema',
          action: 'get',
          payload: {'id': 'task_schema'},
        );
        final getRes = await dispatcher.dispatch(getReq);
        expect(getRes.ok, isTrue);
        expect(getRes.data['schema']['id'], equals('task_schema'));

        // 3. list
        const listReq = CommandRequest(
          id: 'sch_3',
          domain: 'schema',
          action: 'list',
        );
        final listRes = await dispatcher.dispatch(listReq);
        expect(listRes.ok, isTrue);
        final schemas = listRes.data['schemas'] as List;
        expect(schemas.length, equals(1));

        // 4. delete
        const delReq = CommandRequest(
          id: 'sch_4',
          domain: 'schema',
          action: 'delete',
          payload: {'id': 'task_schema'},
        );
        final delRes = await dispatcher.dispatch(delReq);
        expect(delRes.ok, isTrue);

        final getAfter = await dispatcher.dispatch(getReq);
        expect(getAfter.ok, isFalse);
      });
    });

    group('Node Domain', () {
      test('upsert, patch, write-body, get, query and delete node', () async {
        // 1. upsert
        const upsertReq = CommandRequest(
          id: 'node_cmd_1',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'n_task_1',
            'label': 'Comprar Agulha',
            'tags': ['croche', 'compras'],
            'data': {'qty': 2},
            'content_md': '# Descrição Inicial\nComprar agulha 3mm.',
          },
        );

        final upsertRes = await dispatcher.dispatch(upsertReq);
        expect(upsertRes.ok, isTrue);
        expect(upsertRes.command, equals('node.upsert'));
        expect(upsertRes.affectedIds, equals(['n_task_1']));
        expect(upsertRes.data['node']['label'], equals('Comprar Agulha'));
        expect(upsertRes.eventId, isNotNull);

        // 2. patch
        const patchReq = CommandRequest(
          id: 'node_cmd_2',
          domain: 'node',
          action: 'patch',
          payload: {
            'id': 'n_task_1',
            'data': {'qty': 5, 'brand': 'Círculo'},
          },
        );

        final patchRes = await dispatcher.dispatch(patchReq);
        expect(patchRes.ok, isTrue);
        expect(patchRes.data['node']['data']['qty'], equals(5));
        expect(patchRes.data['node']['data']['brand'], equals('Círculo'));

        // 3. write-body (append & overwrite)
        const appendReq = CommandRequest(
          id: 'node_cmd_3',
          domain: 'node',
          action: 'write-body',
          payload: {
            'id': 'n_task_1',
            'content': '\nNota adicional.',
            'mode': 'append',
          },
        );
        final appendRes = await dispatcher.dispatch(appendReq);
        expect(appendRes.ok, isTrue);
        expect(
            appendRes.data['node']['content_md'], contains('Nota adicional.'));

        const overwriteReq = CommandRequest(
          id: 'node_cmd_4',
          domain: 'node',
          action: 'write-body',
          payload: {
            'id': 'n_task_1',
            'content': '# Nova Descrição',
            'mode': 'overwrite',
          },
        );
        final overwriteRes = await dispatcher.dispatch(overwriteReq);
        expect(overwriteRes.ok, isTrue);
        expect(overwriteRes.data['node']['content_md'],
            equals('# Nova Descrição'));

        // 4. get
        const getReq = CommandRequest(
          id: 'node_cmd_5',
          domain: 'node',
          action: 'get',
          payload: {'id': 'n_task_1'},
        );
        final getRes = await dispatcher.dispatch(getReq);
        expect(getRes.ok, isTrue);
        expect(getRes.data['node']['id'], equals('n_task_1'));

        // 5. query
        const queryReq = CommandRequest(
          id: 'node_cmd_6',
          domain: 'node',
          action: 'query',
          payload: {'search': 'Agulha'},
        );
        final queryRes = await dispatcher.dispatch(queryReq);
        expect(queryRes.ok, isTrue);
        final nodes = queryRes.data['nodes'] as List;
        expect(nodes.length, equals(1));

        // 6. delete
        const delReq = CommandRequest(
          id: 'node_cmd_7',
          domain: 'node',
          action: 'delete',
          payload: {'id': 'n_task_1'},
        );
        final delRes = await dispatcher.dispatch(delReq);
        expect(delRes.ok, isTrue);
        expect(delRes.affectedIds, equals(['n_task_1']));

        final getAfter = await dispatcher.dispatch(getReq);
        expect(getAfter.ok, isFalse);
      });
    });

    group('Edge Domain', () {
      test('link, query and unlink edge between nodes', () async {
        // Cria dois nós
        await dispatcher.dispatch(const CommandRequest(
          id: 'n_a',
          domain: 'node',
          action: 'upsert',
          payload: {'id': 'node_src', 'label': 'Fonte'},
        ));
        await dispatcher.dispatch(const CommandRequest(
          id: 'n_b',
          domain: 'node',
          action: 'upsert',
          payload: {'id': 'node_tgt', 'label': 'Alvo'},
        ));

        // 1. link
        const linkReq = CommandRequest(
          id: 'edge_cmd_1',
          domain: 'edge',
          action: 'link',
          payload: {
            'from': 'node_src',
            'to': 'node_tgt',
            'rel': 'DEPENDS_ON',
            'meta': {'order': 1},
          },
        );

        final linkRes = await dispatcher.dispatch(linkReq);
        expect(linkRes.ok, isTrue);
        expect(linkRes.command, equals('edge.link'));
        expect(linkRes.data['edge']['relation'], equals('DEPENDS_ON'));

        // 2. query
        const queryReq = CommandRequest(
          id: 'edge_cmd_2',
          domain: 'edge',
          action: 'query',
          payload: {'rel': 'DEPENDS_ON'},
        );
        final queryRes = await dispatcher.dispatch(queryReq);
        expect(queryRes.ok, isTrue);
        final edges = queryRes.data['edges'] as List;
        expect(edges.length, equals(1));

        // 3. unlink
        const unlinkReq = CommandRequest(
          id: 'edge_cmd_3',
          domain: 'edge',
          action: 'unlink',
          payload: {
            'from': 'node_src',
            'to': 'node_tgt',
            'rel': 'DEPENDS_ON',
          },
        );
        final unlinkRes = await dispatcher.dispatch(unlinkReq);
        expect(unlinkRes.ok, isTrue);

        final queryAfter = await dispatcher.dispatch(queryReq);
        expect((queryAfter.data['edges'] as List), isEmpty);
      });
    });

    group('View Domain', () {
      test('set-tree, get-active and list views', () async {
        const setReq = CommandRequest(
          id: 'v_cmd_1',
          domain: 'view',
          action: 'set-tree',
          payload: {
            'id': 'custom_view',
            'name': 'Custom View',
            'layout_tree': {'type': 'split', 'ratio': 0.6},
            'activate': true,
          },
        );

        final setRes = await dispatcher.dispatch(setReq);
        expect(setRes.ok, isTrue);
        expect(setRes.command, equals('view.set-tree'));
        expect(setRes.data['view']['name'], equals('Custom View'));

        const activeReq = CommandRequest(
          id: 'v_cmd_2',
          domain: 'view',
          action: 'get-active',
        );
        final activeRes = await dispatcher.dispatch(activeReq);
        expect(activeRes.ok, isTrue);
        expect(activeRes.data['view']['id'], equals('custom_view'));

        const listReq = CommandRequest(
          id: 'v_cmd_3',
          domain: 'view',
          action: 'list',
        );
        final listRes = await dispatcher.dispatch(listReq);
        expect(listRes.ok, isTrue);
        expect((listRes.data['views'] as List).length, equals(1));
      });
    });

    group('State Domain', () {
      test('undo, snapshots, snapshot, restore and history', () async {
        // Cria nó
        await dispatcher.dispatch(const CommandRequest(
          id: 'st_1',
          domain: 'node',
          action: 'upsert',
          payload: {'id': 'n_state_1', 'label': 'State Node 1'},
        ));

        // Cria snapshot
        const snapReq = CommandRequest(
          id: 'st_2',
          domain: 'state',
          action: 'snapshot',
          payload: {'name': 'snap_base'},
        );
        final snapRes = await dispatcher.dispatch(snapReq);
        expect(snapRes.ok, isTrue);
        expect(snapRes.data['snapshot'], equals('snap_base'));

        // Lista snapshots
        const listSnapsReq = CommandRequest(
          id: 'st_3',
          domain: 'state',
          action: 'snapshots',
        );
        final listSnapsRes = await dispatcher.dispatch(listSnapsReq);
        expect(listSnapsRes.ok, isTrue);
        expect((listSnapsRes.data['snapshots'] as List), contains('snap_base'));

        // Modifica nó
        await dispatcher.dispatch(const CommandRequest(
          id: 'st_4',
          domain: 'node',
          action: 'upsert',
          payload: {'id': 'n_state_2', 'label': 'State Node 2'},
        ));

        // Histórico
        const histReq = CommandRequest(
          id: 'st_5',
          domain: 'state',
          action: 'history',
        );
        final histRes = await dispatcher.dispatch(histReq);
        expect(histRes.ok, isTrue);
        expect(
            (histRes.data['history'] as List).length, greaterThanOrEqualTo(2));

        // Restaura snapshot
        const restReq = CommandRequest(
          id: 'st_6',
          domain: 'state',
          action: 'restore',
          payload: {'name': 'snap_base'},
        );
        final restRes = await dispatcher.dispatch(restReq);
        expect(restRes.ok, isTrue);

        final getNode2 = await dispatcher.dispatch(const CommandRequest(
          id: 'st_7',
          domain: 'node',
          action: 'get',
          payload: {'id': 'n_state_2'},
        ));
        expect(getNode2.ok, isFalse); // n_state_2 não existia no snap_base

        // Testa undo
        await dispatcher.dispatch(const CommandRequest(
          id: 'st_8',
          domain: 'node',
          action: 'upsert',
          payload: {'id': 'n_to_undo', 'label': 'To Undo'},
        ));
        const undoReq = CommandRequest(
          id: 'st_9',
          domain: 'state',
          action: 'undo',
          payload: {'steps': 1},
        );
        final undoRes = await dispatcher.dispatch(undoReq);
        expect(undoRes.ok, isTrue);

        final getUndone = await dispatcher.dispatch(const CommandRequest(
          id: 'st_10',
          domain: 'node',
          action: 'get',
          payload: {'id': 'n_to_undo'},
        ));
        expect(getUndone.ok, isFalse);
      });
    });

    group('Error Handling', () {
      test(
          'unknown domain or action returns failure envelope cleanly without throwing',
          () async {
        const req = CommandRequest(
          id: 'err_1',
          domain: 'magic',
          action: 'teleport',
        );

        final res = await dispatcher.dispatch(req);
        expect(res.ok, isFalse);
        expect(res.error, contains('Unknown command'));
      });

      test(
          'database or validation error is captured into CommandEnvelope.failure',
          () async {
        // Tenta linkar aresta entre nós inexistentes (violação de foreign key)
        const req = CommandRequest(
          id: 'err_2',
          domain: 'edge',
          action: 'link',
          payload: {
            'from': 'ghost_a',
            'to': 'ghost_b',
            'rel': 'GHOST_REL',
          },
        );

        final res = await dispatcher.dispatch(req);
        expect(res.ok, isFalse);
        expect(res.error, isNotEmpty);
      });
    });
  });
}
