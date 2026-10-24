import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('AcpCliConfig, Presets, ReasoningLevel & Store', () {
    test('presets provide expected defaults and available models', () {
      final gemini = AcpCliConfig.forPreset(AcpCliPreset.geminiCli);
      expect(gemini.preset, equals(AcpCliPreset.geminiCli));
      expect(gemini.executable, equals('gemini'));
      expect(gemini.arguments, equals(['-p']));
      expect(gemini.selectedModel, equals('gemini-2.5-pro'));
      expect(gemini.availableModels, contains('gemini-2.5-flash'));

      final claude = AcpCliConfig.forPreset(AcpCliPreset.claudeCode);
      expect(claude.executable, equals('claude'));
      expect(claude.selectedModel, equals('claude-3-7-sonnet'));

      final codex = AcpCliConfig.forPreset(
        AcpCliPreset.codexCli,
        reasoningLevel: AcpReasoningLevel.max,
      );
      expect(codex.executable, equals('codex'));
      expect(codex.arguments, equals(['--quiet']));
      expect(codex.reasoningLevel, equals(AcpReasoningLevel.max));

      final custom = AcpCliConfig.forPreset(AcpCliPreset.customCli).copyWith(
        selectedModel: 'custom-model-v1',
      );
      expect(custom.availableModels.first, equals('custom-model-v1'));

      const builtin = AcpCliConfig.builtin();
      expect(builtin.preset, equals(AcpCliPreset.builtinOntological));
      expect(builtin.executable, equals('builtin'));
      expect(builtin.selectedModel, equals('ontological-v2'));
      expect(builtin.reasoningLevel, equals(AcpReasoningLevel.high));
    });

    test('serializes and deserializes JSON with full fidelity', () {
      const config = AcpCliConfig(
        preset: AcpCliPreset.geminiCli,
        executable: '/usr/local/bin/gemini',
        arguments: ['-p', '--sandbox'],
        selectedModel: 'gemini-2.5-pro',
        reasoningLevel: AcpReasoningLevel.max,
        passPromptViaStdin: true,
        asterismCliPath: '/opt/asterism/asterism-cli',
        workingDirectory: '/tmp/workspace',
      );

      final json = config.toJson();
      final restored = AcpCliConfig.fromJson(json);

      expect(restored, equals(config));
      expect(restored.hashCode, equals(config.hashCode));
    });

    test('AcpCliConfigStore saves, loads, and checks executables synchronously',
        () {
      final tempDir = Directory.systemTemp.createTempSync('acp_cfg_test_');
      try {
        final cfgPath =
            '${tempDir.path}${Platform.pathSeparator}acp_config.json';
        final store = AcpCliConfigStore(configFilePath: cfgPath);

        // Before saving, returns builtin default
        expect(store.loadSync(), equals(const AcpCliConfig.builtin()));

        final savedConfig = AcpCliConfig.forPreset(AcpCliPreset.claudeCode)
            .copyWith(reasoningLevel: AcpReasoningLevel.low);
        store.saveSync(savedConfig);

        final loaded = store.loadSync();
        expect(loaded, equals(savedConfig));

        // Verify checkExecutableAvailable for 'builtin', existing file, PATH, and missing binary
        expect(AcpCliConfigStore.checkExecutableAvailable('builtin'), isTrue);

        final fakeBin = File(
          '${tempDir.path}${Platform.pathSeparator}${Platform.isWindows ? 'my_fake_acp.cmd' : 'my_fake_acp'}',
        )..writeAsStringSync('echo ok');

        expect(
          AcpCliConfigStore.checkExecutableAvailable(fakeBin.path),
          isTrue,
        );
        expect(
          AcpCliConfigStore.checkExecutableAvailable(
            'my_fake_acp',
            environment: {'PATH': tempDir.path},
          ),
          isTrue,
        );
        expect(
          AcpCliConfigStore.checkExecutableAvailable(
            'non_existent_binary_xyz_999',
            environment: {'PATH': tempDir.path},
          ),
          isFalse,
        );
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('CliSubprocessAcpTransport & AcpAgentController Skills', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late IpcCommandDispatcher dispatcher;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing =
          EventSourcingManager(engine: engine, repository: repository);
      dispatcher = IpcCommandDispatcher(
        repository: repository,
        eventSourcing: eventSourcing,
      );
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    test(
        'CliSubprocessAcpTransport passes model, reasoning level, and SYSTEM_PROMPT to CLI process and triggers auto-vision on view mutation',
        () async {
      String? capturedExec;
      List<String>? capturedArgs;
      Map<String, String>? capturedEnv;

      const config = AcpCliConfig(
        preset: AcpCliPreset.geminiCli,
        executable: 'gemini',
        arguments: ['-p'],
        selectedModel: 'gemini-2.5-pro',
        reasoningLevel: AcpReasoningLevel.max,
        asterismCliPath: 'asterism-cli',
      );

      final transport = CliSubprocessAcpTransport(
        config: config,
        processRunner: (
          executable,
          args, {
          environment,
          workingDirectory,
        }) async {
          capturedExec = executable;
          capturedArgs = args;
          capturedEnv = environment;

          const cliStdout = '''
Criei o nó e a vista solicitada via Gemini CLI.
```json
[
  {
    "domain": "node",
    "action": "upsert",
    "payload": {
      "id": "node_from_cli",
      "label": "Nó Gerado pela CLI",
      "content_md": "# Conteúdo CLI"
    }
  },
  {
    "domain": "view",
    "action": "set-tree",
    "payload": {
      "id": "view_from_cli",
      "name": "Vista CLI",
      "layout": {"id": "p1", "type": "rich_buffer", "props": {"node_id": "node_from_cli"}},
      "activate": true
    }
  }
]
```
''';
          return ProcessResult(101, 0, cliStdout, '');
        },
      );

      final controller = AcpAgentController(
        dispatcher: dispatcher,
        transport: transport,
        config: config,
      );

      final responseMsg =
          await controller.sendUserMessage('Monte uma nota pela Gemini CLI');

      expect(capturedExec, equals('gemini'));
      expect(capturedArgs, isNotNull);
      expect(capturedArgs!.first, equals('-p'));
      final fullPrompt = capturedArgs!.last;
      expect(fullPrompt, contains('Core Ontological Methodology: The 4 Atoms'));
      expect(fullPrompt, contains('gemini-2.5-pro'));
      expect(fullPrompt, contains('max'));
      expect(fullPrompt, contains('Monte uma nota pela Gemini CLI'));
      expect(capturedEnv?['ASTERISM_ACP_MODEL'], equals('gemini-2.5-pro'));
      expect(capturedEnv?['ASTERISM_ACP_REASONING_LEVEL'], equals('max'));

      // Verify commands were dispatched AND mandatory auto-vision screenshot ran
      expect(responseMsg.toolCalls.length, equals(3));
      expect(
          responseMsg.toolCalls[0].request.fullCommand, equals('node.upsert'));
      expect(responseMsg.toolCalls[1].request.fullCommand,
          equals('view.set-tree'));
      expect(responseMsg.toolCalls[2].request.fullCommand,
          equals('inspect.screenshot'));
      expect(responseMsg.toolCalls[2].isAutoVision, isTrue);
      expect(responseMsg.screenshotPath, isNotNull);

      final createdNode = await repository.getNode('node_from_cli');
      expect(createdNode?.label, equals('Nó Gerado pela CLI'));

      controller.dispose();
    });

    test(
        'AcpAgentController executes slash skills (/inspect-vision, /snapshot, /undo, /mount-html)',
        () async {
      final controller = AcpAgentController(dispatcher: dispatcher);

      // 1. /inspect-vision
      final visionMsg = await controller.sendUserMessage('/inspect-vision');
      expect(visionMsg.toolCalls, hasLength(1));
      expect(visionMsg.toolCalls.first.request.fullCommand,
          equals('inspect.screenshot'));
      expect(visionMsg.screenshotPath, isNotNull);

      // 2. /mount-html
      final htmlMsg =
          await controller.sendUserMessage('/mount-html Painel de Teste');
      expect(
        htmlMsg.toolCalls.map((c) => c.request.fullCommand),
        containsAll(['view.mount-html', 'inspect.screenshot']),
      );
      final activeView = await repository.getActiveView();
      expect(activeView?.layoutTreeJson, contains('html_sandbox'));

      // 3. /snapshot
      final snapMsg =
          await controller.sendUserMessage('/snapshot marco_inicial');
      expect(snapMsg.toolCalls.first.request.fullCommand,
          equals('state.snapshot'));
      expect(snapMsg.toolCalls.first.envelope.ok, isTrue);

      // 4. /undo
      final undoMsg = await controller.sendUserMessage('/undo');
      expect(undoMsg.toolCalls.first.request.fullCommand, equals('state.undo'));
      expect(undoMsg.toolCalls.first.envelope.ok, isTrue);

      controller.dispose();
    });
  });
}
