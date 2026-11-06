import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('IpcServer Suite', () {
    late Directory tempDir;
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    IpcServer? server;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('asterism_ipc_test_');
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing =
          EventSourcingManager(engine: engine, repository: repository);
    });

    tearDown(() async {
      await server?.close();
      repository.close();
      engine.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
        'bind creates runtime.json, accepts WebSocket commands, handles malformed JSON and cleans up on close',
        () async {
      server = await IpcServer.bind(
        repository: repository,
        eventSourcing: eventSourcing,
        preferredPort: 49152,
        runtimeDirectory: tempDir,
      );

      // 1. Verifica runtime.json gravado no disco
      final runtimeFile =
          File('${tempDir.path}${Platform.pathSeparator}runtime.json');
      expect(runtimeFile.existsSync(), isTrue);

      final content =
          jsonDecode(runtimeFile.readAsStringSync()) as Map<String, dynamic>;
      final runtimeInfo = RuntimeInfo.fromJson(content);

      expect(runtimeInfo.port, equals(server!.port));
      expect(runtimeInfo.token, equals(server!.token));
      expect(runtimeInfo.token.length, equals(64)); // 32 bytes hex
      expect(runtimeInfo.pid, equals(pid));
      expect(runtimeInfo.startedAt, greaterThan(0));

      // 2. Testa endpoint HTTP /health
      final client = HttpClient();
      final healthReq = await client
          .getUrl(Uri.parse('http://127.0.0.1:${server!.port}/health'));
      final healthRes = await healthReq.close();
      expect(healthRes.statusCode, equals(HttpStatus.ok));
      final healthBody = await healthRes.transform(utf8.decoder).join();
      final healthJson = jsonDecode(healthBody) as Map<String, dynamic>;
      expect(healthJson['ok'], isTrue);
      expect(healthJson['port'], equals(server!.port));
      client.close();

      // 3. Conexão WebSocket real
      final socket = await WebSocket.connect(server!.wsUri.toString());
      final receivedEnvelopes = <CommandEnvelope>[];

      socket.listen((data) {
        final decoded = jsonDecode(data as String) as Map<String, dynamic>;
        receivedEnvelopes.add(CommandEnvelope.fromJson(decoded));
      });

      Future<void> waitForCount(int targetCount) async {
        final sw = Stopwatch()..start();
        while (receivedEnvelopes.length < targetCount &&
            sw.elapsedMilliseconds < 2000) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }

      // 3.1 Envia comando válido: schema.upsert
      final schemaReq = CommandRequest(
        id: 'ws_sch_1',
        domain: 'schema',
        action: 'upsert',
        token: server!.token,
        payload: {
          'id': 'note_schema',
          'label': 'Nota Simples',
          'fields': {
            'priority': {'name': 'priority', 'type': 'string'},
          },
        },
      );
      socket.add(jsonEncode(schemaReq.toJson()));
      await waitForCount(1);

      expect(receivedEnvelopes.length, equals(1));
      expect(receivedEnvelopes.last.ok, isTrue);
      expect(receivedEnvelopes.last.command, equals('schema.upsert'));
      expect(receivedEnvelopes.last.affectedIds, equals(['note_schema']));

      // 3.2 Envia comando válido: node.upsert
      final nodeReq = CommandRequest(
        id: 'ws_node_1',
        domain: 'node',
        action: 'upsert',
        token: server!.token,
        payload: {
          'id': 'note_1',
          'schema_id': 'note_schema',
          'label': 'Comprar Fios',
          'content_md': '# Lista de fios\nLã verde e azul.',
        },
      );
      socket.add(jsonEncode(nodeReq.toJson()));
      await waitForCount(2);

      expect(receivedEnvelopes.length, equals(2));
      expect(receivedEnvelopes.last.ok, isTrue);
      expect(receivedEnvelopes.last.command, equals('node.upsert'));
      expect(
          receivedEnvelopes.last.data['node']['label'], equals('Comprar Fios'));

      // 3.3 Envia comando válido: node.query
      final queryReq = CommandRequest(
        id: 'ws_node_2',
        domain: 'node',
        action: 'query',
        token: server!.token,
        payload: {'search': 'Fios'},
      );
      socket.add(jsonEncode(queryReq.toJson()));
      await waitForCount(3);

      expect(receivedEnvelopes.length, equals(3));
      expect(receivedEnvelopes.last.ok, isTrue);
      final nodes = receivedEnvelopes.last.data['nodes'] as List;
      expect(nodes.length, equals(1));

      // 3.4 Envia JSON malformado e valida resiliência sem quebra de conexão
      socket.add('{invalid_malformed_json');
      await waitForCount(4);

      expect(receivedEnvelopes.length, equals(4));
      expect(receivedEnvelopes.last.ok, isFalse);
      expect(receivedEnvelopes.last.error, contains('Invalid JSON request'));

      // 3.5 Envia comando válido em seguida na MESMA conexão WebSocket (continua viva e funcional)
      final undoReq = CommandRequest(
        id: 'ws_undo_1',
        domain: 'state',
        action: 'undo',
        token: server!.token,
        payload: {'steps': 1},
      );
      socket.add(jsonEncode(undoReq.toJson()));
      await waitForCount(5);

      expect(receivedEnvelopes.length, equals(5));
      expect(receivedEnvelopes.last.ok, isTrue);
      expect(receivedEnvelopes.last.command, equals('state.undo'));

      await socket.close();

      // 4. Fecha o servidor e verifica que runtime.json foi deletado
      await server!.close();
      server = null;
      expect(runtimeFile.existsSync(), isFalse);
    });

    test('fallback to ephemeral port when preferredPort is already bound',
        () async {
      // 1. Sobe o primeiro servidor na porta preferencial (ou porta efêmera fixa)
      server = await IpcServer.bind(
        repository: repository,
        eventSourcing: eventSourcing,
        preferredPort: 49152,
        runtimeDirectory: tempDir,
      );
      final firstPort = server!.port;

      // 2. Tenta subir um segundo servidor com a mesma preferredPort
      final secondTempDir =
          Directory.systemTemp.createTempSync('asterism_second_ipc_');
      final secondServer = await IpcServer.bind(
        repository: repository,
        eventSourcing: eventSourcing,
        preferredPort: firstPort, // força colisão com a porta em uso
        runtimeDirectory: secondTempDir,
      );

      try {
        expect(secondServer.port, isNot(equals(firstPort)));
        expect(secondServer.port, greaterThan(0));

        final secondRuntimeFile =
            File('${secondTempDir.path}${Platform.pathSeparator}runtime.json');
        expect(secondRuntimeFile.existsSync(), isTrue);
      } finally {
        await secondServer.close();
        if (secondTempDir.existsSync()) {
          secondTempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
