import 'dart:convert';
import 'dart:io';

import 'package:asterism_cli/asterism_cli.dart';
import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('CliRunner Suite', () {
    late Directory tempRuntimeDir;
    late StringBuffer outputBuffer;
    late CliRunner runner;

    setUp(() {
      tempRuntimeDir =
          Directory.systemTemp.createTempSync('asterism_cli_test_dir_');
      outputBuffer = StringBuffer();
      runner = CliRunner(
        stdoutSink: outputBuffer,
        defaultRuntimeDirectory: tempRuntimeDir,
      );
    });

    tearDown(() {
      if (tempRuntimeDir.existsSync()) {
        tempRuntimeDir.deleteSync(recursive: true);
      }
    });

    test(
        'Exit code 2: returns IpcError when runtime.json does not exist or connection fails',
        () async {
      final exitCode = await runner.run(['node', 'list']);

      expect(exitCode, equals(CliRunner.exitIpcError));

      final output = outputBuffer.toString().trim();
      expect(output, isNotEmpty);

      final envelope =
          CommandEnvelope.fromJson(jsonDecode(output) as Map<String, dynamic>);
      expect(envelope.ok, isFalse);
      expect(envelope.error, contains('runtime.json not found'));
      expect(envelope.command, equals('node.list'));
    });

    test(
        'Exit code 1: returns ValidationError when arguments are missing or invalid',
        () async {
      // Sem argumentos
      var exitCode = await runner.run([]);
      expect(exitCode, equals(CliRunner.exitValidationError));

      var envelope = CommandEnvelope.fromJson(
          jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
      expect(envelope.ok, isFalse);
      expect(envelope.error, contains('Usage:'));

      // Sem action
      outputBuffer.clear();
      exitCode = await runner.run(['node']);
      expect(exitCode, equals(CliRunner.exitValidationError));
      envelope = CommandEnvelope.fromJson(
          jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
      expect(envelope.ok, isFalse);
      expect(envelope.error, contains('Missing action'));
    });

    test(
        'Exit code 0: full E2E flow covering 5 domains, --stdin and JSON output',
        () async {
      // 1. Inicia IpcServer real acoplado a um banco SQLite em memória
      final engine = SqliteEngine.inMemory();
      final repository = SqliteGraphRepository(engine);
      final eventSourcing =
          EventSourcingManager(engine: engine, repository: repository);

      final server = await IpcServer.bind(
        repository: repository,
        eventSourcing: eventSourcing,
        preferredPort: 0,
        runtimeDirectory: tempRuntimeDir,
      );

      try {
        // 2. schema upsert via --stdin
        outputBuffer.clear();
        const schemaJson = '''
        {
          "id": "item_schema",
          "label": "Item Schema",
          "fields": {
            "sku": {"name": "sku", "type": "string", "required": true},
            "price": {"name": "price", "type": "number"}
          }
        }
        ''';
        var code = await runner
            .run(['schema', 'upsert', '--stdin'], stdinInput: schemaJson);
        expect(code, equals(CliRunner.exitSuccess));
        var env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(env.command, equals('schema.upsert'));
        expect(env.affectedIds, equals(['item_schema']));

        // 3. node upsert via --stdin com caracteres especiais e markdown
        outputBuffer.clear();
        const nodeJson = '''
        {
          "id": "node_item_1",
          "schema_id": "item_schema",
          "label": "Novelo de Lã #01",
          "tags": ["crochê", "inverno"],
          "data": {"sku": "LÃ-001", "price": 25.5},
          "content_md": "# Novelo de Lã\\n100% acrílico macio."
        }
        ''';
        code = await runner
            .run(['node', 'upsert', '--stdin'], stdinInput: nodeJson);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(env.command, equals('node.upsert'));
        expect(env.data['node']['label'], equals('Novelo de Lã #01'));

        // 4. node patch via flags de conveniência
        outputBuffer.clear();
        code = await runner.run([
          'node',
          'patch',
          '--id',
          'node_item_1',
          '--data',
          '{"price": 30.0, "color": "azul"}'
        ]);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(env.data['node']['data']['price'], equals(30.0));
        expect(env.data['node']['data']['color'], equals('azul'));

        // 5. node write-body via --stdin em modo append
        outputBuffer.clear();
        const extraText = '\n\n## Observação\nEstoque em reposição.';
        code = await runner.run([
          'node',
          'write-body',
          '--id',
          'node_item_1',
          '--mode',
          'append',
          '--stdin'
        ], stdinInput: extraText);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(
            env.data['node']['content_md'], contains('Estoque em reposição.'));

        // 6. node query
        outputBuffer.clear();
        code = await runner.run(['node', 'query', '--search', 'Novelo']);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        final nodes = env.data['nodes'] as List;
        expect(nodes.length, equals(1));

        // 7. Cria segundo nó e liga via edge link
        outputBuffer.clear();
        await runner.run(
            ['node', 'upsert', '--id', 'node_item_2', '--label', 'Agulha 4mm']);

        outputBuffer.clear();
        code = await runner.run([
          'edge',
          'link',
          '--from',
          'node_item_1',
          '--to',
          'node_item_2',
          '--rel',
          'REQUIRES',
          '--meta',
          '{"order": 1}'
        ]);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(env.data['edge']['relation'], equals('REQUIRES'));

        // 8. view set-tree via --stdin
        outputBuffer.clear();
        const layoutJson = '''
        {
          "type": "split",
          "orientation": "horizontal",
          "ratio": 0.4
        }
        ''';
        code = await runner.run([
          'view',
          'set-tree',
          '--id',
          'main_view',
          '--name',
          'Principal',
          '--stdin'
        ], stdinInput: layoutJson);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(env.data['view']['name'], equals('Principal'));

        // 9. state snapshot, undo e restore
        outputBuffer.clear();
        code = await runner.run(['state', 'snapshot', '--name', 'point_alpha']);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(env.data['snapshot'], equals('point_alpha'));

        // Adiciona nó temporário para testar undo
        outputBuffer.clear();
        await runner
            .run(['node', 'upsert', '--id', 'temp_node', '--label', 'Temp']);

        outputBuffer.clear();
        code = await runner.run(['state', 'undo', '--steps', '1']);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);

        outputBuffer.clear();
        code = await runner.run(['state', 'restore', '--name', 'point_alpha']);
        expect(code, equals(CliRunner.exitSuccess));
        env = CommandEnvelope.fromJson(
            jsonDecode(outputBuffer.toString().trim()) as Map<String, dynamic>);
        expect(env.ok, isTrue);
        expect(env.data['snapshot'], equals('point_alpha'));
      } finally {
        await server.close();
        repository.close();
        engine.close();
      }
    });
  });
}
