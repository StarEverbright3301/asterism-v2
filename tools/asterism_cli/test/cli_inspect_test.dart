import 'dart:convert';
import 'dart:io';

import 'package:asterism_cli/asterism_cli.dart';
import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('asterism-cli inspect E2E Suite', () {
    late Directory tempRuntimeDir;
    late Directory tempOutputDir;
    late StringBuffer outputBuffer;
    late CliRunner runner;

    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late IpcServer server;

    setUp(() async {
      tempRuntimeDir =
          Directory.systemTemp.createTempSync('asterism_cli_inspect_test_');
      tempOutputDir =
          Directory.systemTemp.createTempSync('asterism_cli_output_');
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
      if (tempOutputDir.existsSync()) {
        tempOutputDir.deleteSync(recursive: true);
      }
    });

    test(
        '1. Executa inspect screenshot --annotate gerando PNG e report com alertas de painel espremido',
        () async {
      // 1. Configura uma View ativa com 1 painel normal (900px) e 1 painel espremido (100px < 180px)
      final layoutTree = {
        'id': 'main_split',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.1, // 100px | 900px em janela de 1000px
        'children': [
          {
            'id': 'panel_sidebar_squeezed',
            'type': 'property_inspector',
            'title': 'Propriedades Compactas',
          },
          {
            'id': 'panel_editor_normal',
            'type': 'rich_buffer',
            'title': 'Editor Principal',
          },
        ],
      };

      final view = ViewDefinition(
        id: 'view_main',
        name: 'Main Workflow',
        layoutTreeJson: jsonEncode(layoutTree),
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertView(view);
      await repository.setActiveView('view_main');

      // 2. Executa a CLI: inspect screenshot --annotate --out <path> --width 1000 --height 600
      final outPngPath =
          '${tempOutputDir.path}${Platform.pathSeparator}test_screenshot.png';

      outputBuffer.clear();
      final exitCode = await runner.run([
        'inspect',
        'screenshot',
        '--annotate',
        '--out',
        outPngPath,
        '--width',
        '1000',
        '--height',
        '600',
      ]);

      expect(exitCode, equals(CliRunner.exitSuccess));

      final lines = outputBuffer.toString().trim().split('\n');
      final lastLine = lines.last;
      final envelopeJson = jsonDecode(lastLine) as Map<String, dynamic>;
      final envelope = CommandEnvelope.fromJson(envelopeJson);

      // Validações do envelope
      expect(envelope.ok, isTrue);
      expect(envelope.command, equals('inspect.screenshot'));
      expect(envelope.affectedIds, contains('panel_sidebar_squeezed'));
      expect(envelope.affectedIds, contains('panel_editor_normal'));

      // Validações do TelemetryReport no envelope
      final data = envelope.data;
      expect(data['annotated'], isTrue);
      expect(data['viewport_width'], equals(1000.0));
      expect(data['viewport_height'], equals(600.0));

      final panels = (data['panels'] as List)
          .map((p) => PanelTelemetry.fromJson(p as Map<String, dynamic>))
          .toList();
      expect(panels.length, equals(2));

      final squeezed =
          panels.firstWhere((p) => p.viewId == 'panel_sidebar_squeezed');
      expect(squeezed.width, equals(100.0));
      expect(squeezed.isSqueezed, isTrue);
      expect(
          squeezed.badgeLabel, equals('[#panel_sidebar_squeezed | 100x600]'));

      final normal =
          panels.firstWhere((p) => p.viewId == 'panel_editor_normal');
      expect(normal.width, equals(900.0));
      expect(normal.isSqueezed, isFalse);
      expect(normal.badgeLabel, equals('[#panel_editor_normal | 900x600]'));

      // Validações de avisos de usabilidade em ui_warnings
      expect(
        envelope.uiWarnings,
        contains(
            'Painel #panel_sidebar_squeezed está espremido (100x600px < 180px)'),
      );

      // Validações do arquivo PNG gerado fisicamente no disco
      final pngFile = File(outPngPath);
      expect(pngFile.existsSync(), isTrue);

      final pngBytes = pngFile.readAsBytesSync();
      expect(pngBytes.length, greaterThan(100));
      // Assinatura PNG RFC 2083
      expect(
        pngBytes.take(8).toList(),
        equals([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      );
    });

    test('2. Executa inspect telemetry retornando analise estrutural e alertas',
        () async {
      final layoutTree = {
        'id': 'split_tabs',
        'type': 'tabs',
        'active_tab_index': 0,
        'children': [
          {
            'id': 'tab_active',
            'type': 'rich_buffer',
            'props': {'text_overflow': true},
          },
          {
            'id': 'tab_inactive',
            'type': 'html_sandbox',
          },
        ],
      };

      final view = ViewDefinition(
        id: 'view_tabs',
        name: 'Tabs View',
        layoutTreeJson: jsonEncode(layoutTree),
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertView(view);
      await repository.setActiveView('view_tabs');

      outputBuffer.clear();
      final exitCode = await runner.run([
        'inspect',
        'telemetry',
        '--width',
        '1200',
        '--height',
        '800',
      ]);

      expect(exitCode, equals(CliRunner.exitSuccess));

      final lines = outputBuffer.toString().trim().split('\n');
      final envelopeJson = jsonDecode(lines.last) as Map<String, dynamic>;
      final envelope = CommandEnvelope.fromJson(envelopeJson);

      expect(envelope.ok, isTrue);
      expect(envelope.command, equals('inspect.telemetry'));
      expect(envelope.affectedIds, equals(['tab_active']));
      expect(envelope.uiWarnings,
          contains('Painel #tab_active apresenta text_overflow'));
    });
  });
}
