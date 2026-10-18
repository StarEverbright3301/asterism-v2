import 'dart:convert';
import 'dart:io';

import 'package:asterism_cli/asterism_cli.dart';
import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('asterism-cli view mount-html E2E Suite', () {
    late Directory tempRuntimeDir;
    late StringBuffer outputBuffer;
    late CliRunner runner;

    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late IpcServer server;

    setUp(() async {
      tempRuntimeDir =
          Directory.systemTemp.createTempSync('asterism_mount_html_test_');
      outputBuffer = StringBuffer();
      runner = CliRunner(
        stdoutSink: outputBuffer,
        defaultRuntimeDirectory: tempRuntimeDir,
      );

      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing =
          EventSourcingManager(engine: engine, repository: repository);

      server = await IpcServer.bind(
        repository: repository,
        eventSourcing: eventSourcing,
        preferredPort: 0,
        runtimeDirectory: tempRuntimeDir,
      );
    });

    tearDown(() async {
      await server.close();
      repository.close();
      engine.close();
      if (tempRuntimeDir.existsSync()) {
        tempRuntimeDir.deleteSync(recursive: true);
      }
    });

    test('1. Monta HTML inline via flag --html e --panel', () async {
      outputBuffer.clear();
      final exitCode = await runner.run([
        'view',
        'mount-html',
        '--panel',
        'calc_panel',
        '--title',
        'Calculadora de Pontos',
        '--html',
        '<div id="calc"><h3>Calculadora</h3></div>',
      ]);

      expect(exitCode, equals(CliRunner.exitSuccess));

      final output = outputBuffer.toString().trim();
      final env = CommandEnvelope.fromJson(
        jsonDecode(output) as Map<String, dynamic>,
      );

      expect(env.ok, isTrue);
      expect(env.command, equals('view.mount-html'));
      expect(env.affectedIds, contains('calc_panel'));

      final activeView = await repository.getActiveView();
      expect(activeView, isNotNull);
      final tree =
          jsonDecode(activeView!.layoutTreeJson) as Map<String, dynamic>;
      expect(tree['id'], equals('calc_panel'));
      expect(tree['type'], equals('html_sandbox'));
      expect(tree['title'], equals('Calculadora de Pontos'));
      expect(tree['props']['html_content'], contains('Calculadora'));
    });

    test('2. Monta HTML bruto via --stdin quando entrada não é JSON', () async {
      outputBuffer.clear();
      const rawHtml = '''
      <section class="tutorial">
        <h2>Passo a Passo</h2>
        <p>1. Iniciar com anel mágico.</p>
      </section>
      ''';

      final exitCode = await runner.run([
        'view',
        'mount-html',
        '--panel',
        'doc_panel',
        '--title',
        'Tutorial Anel Mágico',
        '--stdin',
      ], stdinInput: rawHtml);

      expect(exitCode, equals(CliRunner.exitSuccess));

      final output = outputBuffer.toString().trim();
      final env = CommandEnvelope.fromJson(
        jsonDecode(output) as Map<String, dynamic>,
      );
      expect(env.ok, isTrue);

      final activeView = await repository.getActiveView();
      expect(activeView, isNotNull);
      final tree =
          jsonDecode(activeView!.layoutTreeJson) as Map<String, dynamic>;
      expect(tree['id'], equals('doc_panel'));
      expect(tree['props']['html_content'], contains('Passo a Passo'));
    });

    test('3. Carrega e monta arquivo HTML local via flag --file', () async {
      final tempHtmlFile = File(
        '${tempRuntimeDir.path}${Platform.pathSeparator}widget.html',
      );
      tempHtmlFile.writeAsStringSync(
        '<div class="card"><h1>Arquivo Local HTML</h1></div>',
      );

      outputBuffer.clear();
      final exitCode = await runner.run([
        'view',
        'mount-html',
        '--panel',
        'file_view_panel',
        '--title',
        'Visualizador Local',
        '--file',
        tempHtmlFile.path,
      ]);

      expect(exitCode, equals(CliRunner.exitSuccess));

      final output = outputBuffer.toString().trim();
      final env = CommandEnvelope.fromJson(
        jsonDecode(output) as Map<String, dynamic>,
      );
      expect(env.ok, isTrue);

      final activeView = await repository.getActiveView();
      expect(activeView, isNotNull);
      final tree =
          jsonDecode(activeView!.layoutTreeJson) as Map<String, dynamic>;
      expect(tree['id'], equals('file_view_panel'));
      expect(tree['props']['html_content'], contains('Arquivo Local HTML'));
      expect(tree['props']['file_path'], equals(tempHtmlFile.path));
    });
  });
}
