import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('1. AsterismPaths.resolveConfigDir', () {
    test(
        'prioritizes USERPROFILE, then APPDATA, then HOME on Windows/custom env',
        () {
      final dir1 = AsterismPaths.resolveConfigDir(
        environment: {
          'USERPROFILE': r'C:\Users\Alice',
          'APPDATA': r'C:\Users\Alice\AppData\Roaming',
          'HOME': '/home/alice',
        },
        isWindowsOverride: true,
      );
      expect(
          dir1, equals('C:\\Users\\Alice${Platform.pathSeparator}.asterism'));

      final dir2 = AsterismPaths.resolveConfigDir(
        environment: {
          'APPDATA': r'C:\Users\Bob\AppData\Roaming',
          'HOME': '/home/bob',
        },
        isWindowsOverride: true,
      );
      expect(
        dir2,
        equals(
            'C:\\Users\\Bob\\AppData\\Roaming${Platform.pathSeparator}.asterism'),
      );

      final dir3 = AsterismPaths.resolveConfigDir(
        environment: {'HOME': '/home/charlie'},
        isWindowsOverride: false,
      );
      expect(dir3, equals('/home/charlie${Platform.pathSeparator}.asterism'));
    });
  });

  group('2. AcpCredentialsStore & BYOK Isolation', () {
    test(
        'saves and loads credentials in credentials.json isolated from acp_config.json and masks keys',
        () {
      final tempDir =
          Directory.systemTemp.createTempSync('asterism_creds_test_');
      try {
        final env = {'USERPROFILE': tempDir.path, 'HOME': tempDir.path};
        final configStore = AcpCliConfigStore(environment: env);
        final credsStore = AcpCredentialsStore(environment: env);

        expect(
          AcpCredentials.maskKey('sk-proj-1234567890abcdef'),
          equals('sk-...cdef'),
        );
        expect(AcpCredentials.maskKey('short'), equals('••••••••'));
        expect(AcpCredentials.maskKey(''), equals(''));

        const creds = AcpCredentials(
          geminiApiKey: 'AIzaSyTestKey123456789',
          openaiApiKey: 'sk-proj-1234567890abcdef',
          anthropicApiKey: 'sk-ant-api03-9876543210fedcba',
        );
        credsStore.saveSync(creds);
        configStore.saveSync(AcpCliConfig.forPreset(AcpCliPreset.byokApi));

        final loadedCreds = credsStore.loadSync();
        expect(loadedCreds, equals(creds));
        expect(loadedCreds.hasAnyKey, isTrue);

        // Ensure acp_config.json never contains API keys
        final rawConfigContent =
            File(configStore.configFilePath).readAsStringSync();
        expect(rawConfigContent, isNot(contains('AIzaSyTestKey123456789')));
        expect(rawConfigContent, isNot(contains('sk-proj-1234567890abcdef')));
        expect(rawConfigContent, isNot(contains('gemini_api_key')));

        // Effective key resolution with env fallback
        expect(
          credsStore.resolveEffectiveKey('openai', environment: {}),
          equals('sk-proj-1234567890abcdef'),
        );

        final emptyCredsStore = AcpCredentialsStore(
          credentialsFilePath:
              '${tempDir.path}${Platform.pathSeparator}empty_creds.json',
        );
        expect(
          emptyCredsStore.resolveEffectiveKey(
            'gemini',
            environment: {'GEMINI_API_KEY': 'env-gemini-key-999'},
          ),
          equals('env-gemini-key-999'),
        );
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('3. AcpCliPreset, AcpCliConfig & resolveExecutablePath', () {
    test(
        'new presets ollamaLocal and byokApi, badges, and extended config fields',
        () {
      expect(AcpCliPreset.ollamaLocal.badge, equals('OLLAMA'));
      expect(AcpCliPreset.byokApi.badge, equals('BYOK'));
      expect(AcpCliPreset.geminiCli.badge, equals('GEMINI'));
      expect(AcpCliPreset.claudeCode.badge, equals('CLAUDE'));
      expect(AcpCliPreset.codexCli.badge, equals('CODEX'));
      expect(AcpCliPreset.customCli.badge, equals('CLI'));
      expect(AcpCliPreset.builtinOntological.badge, equals('LOCAL'));

      final ollamaCfg = AcpCliConfig.forPreset(AcpCliPreset.ollamaLocal);
      expect(ollamaCfg.executable, equals('ollama'));
      expect(ollamaCfg.selectedModel, equals('llama3'));
      expect(ollamaCfg.ollamaEndpoint, equals('http://127.0.0.1:11434'));
      expect(ollamaCfg.confirmBeforeSave, isFalse);
      expect(ollamaCfg.groupNodesByFolder, isTrue);
      expect(ollamaCfg.dockedWindowsInBar, isTrue);
      expect(ollamaCfg.reopenLayoutOnStart, isTrue);

      final modified = ollamaCfg.copyWith(
        ollamaEndpoint: 'http://127.0.0.1:11435',
        confirmBeforeSave: true,
        groupNodesByFolder: false,
        dockedWindowsInBar: false,
        reopenLayoutOnStart: false,
      );
      final restored = AcpCliConfig.fromJson(modified.toJson());
      expect(restored, equals(modified));
      expect(restored.hashCode, equals(modified.hashCode));
    });

    test(
        'resolveExecutablePath resolves full path on Windows/POSIX without spawning shell',
        () {
      final tempDir = Directory.systemTemp.createTempSync('acp_resolve_bin_');
      try {
        final ext = Platform.isWindows ? '.exe' : '';
        final fakeOllama =
            File('${tempDir.path}${Platform.pathSeparator}ollama$ext')
              ..writeAsStringSync('binary');

        final resolved = AcpCliConfigStore.resolveExecutablePath(
          'ollama',
          environment: {'PATH': tempDir.path},
        );
        expect(resolved, equals(fakeOllama.path));
        expect(
          AcpCliConfigStore.checkExecutableAvailable(
            'ollama',
            environment: {'PATH': tempDir.path},
          ),
          isTrue,
        );
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('4. AcpRuntimeScanner & Smart Default Selection', () {
    test(
        'detects Ollama models via HTTP /api/tags, binaries in PATH, and selects ollamaLocal first',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('acp_scanner_test_');
      try {
        final ext = Platform.isWindows ? '.exe' : '';
        final fakeGemini =
            File('${tempDir.path}${Platform.pathSeparator}gemini$ext')
              ..writeAsStringSync('gemini-bin');

        final scanner = AcpRuntimeScanner(
          httpGetTags: (endpoint) async {
            return jsonEncode({
              'models': [
                {'name': 'qwen2.5-coder:7b'},
                {'name': 'llama3:latest'},
              ],
            });
          },
        );

        final scanResult = await scanner.scan(
          environment: {'PATH': tempDir.path},
          credentials:
              const AcpCredentials(openaiApiKey: 'sk-proj-1234567890abcdef'),
        );

        expect(scanResult.isOllamaRunning, isTrue);
        expect(scanResult.ollamaModels,
            equals(['qwen2.5-coder:7b', 'llama3:latest']));
        expect(scanResult.detectedExecutables[AcpCliPreset.geminiCli],
            equals(fakeGemini.path));
        expect(scanResult.availableByokProviders, contains('openai'));
        expect(
          scanResult.availablePresets,
          containsAll([
            AcpCliPreset.ollamaLocal,
            AcpCliPreset.geminiCli,
            AcpCliPreset.byokApi,
            AcpCliPreset.builtinOntological,
          ]),
        );

        final bestConfig = scanResult.selectBestDefaultConfig();
        expect(bestConfig.preset, equals(AcpCliPreset.ollamaLocal));
        expect(bestConfig.selectedModel, equals('qwen2.5-coder:7b'));
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group(
      '5 & 6. OllamaAcpTransport, ByokHttpAcpTransport & AcpAgentController Routing',
      () {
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
        'OllamaAcpTransport sends structured JSON schema, streams NDJSON chunks without blocking, emits progress, and executes commands',
        () async {
      Map<String, dynamic>? capturedRequestBody;
      final progressEvents = <String>[];

      final ollamaConfig =
          AcpCliConfig.forPreset(AcpCliPreset.ollamaLocal).copyWith(
        selectedModel: 'qwen2.5-coder:7b',
      );

      final structuredResponse = jsonEncode({
        'reply_text': 'Criei o nó via Ollama com schema estruturado.',
        'commands': [
          {
            'id': 'cmd_ollama_1',
            'domain': 'node',
            'action': 'upsert',
            'payload': {
              'id': 'node_ollama_test',
              'label': 'Nó Ollama',
              'content_md': '# Criado pelo Ollama',
            },
          },
        ],
      });

      // Split into two streaming NDJSON chunks
      final half = structuredResponse.length ~/ 2;
      final part1 = structuredResponse.substring(0, half);
      final part2 = structuredResponse.substring(half);

      final transport = OllamaAcpTransport(
        config: ollamaConfig,
        onStreamProgress: progressEvents.add,
        streamHandler: (uri, bodyMap) async* {
          capturedRequestBody = bodyMap;
          yield jsonEncode({
            'model': 'qwen2.5-coder:7b',
            'message': {'role': 'assistant', 'content': part1},
            'done': false,
          });
          yield jsonEncode({
            'model': 'qwen2.5-coder:7b',
            'message': {'role': 'assistant', 'content': part2},
            'done': true,
          });
        },
      );

      final turn = await transport.generateTurn(
        userPrompt: 'Crie um nó pelo Ollama',
        history: const [],
        systemPrompt: AsterismSystemPrompt.defaultSystemPrompt,
      );

      expect(capturedRequestBody, isNotNull);
      expect(capturedRequestBody!['model'], equals('qwen2.5-coder:7b'));
      expect(capturedRequestBody!['stream'], isTrue);
      expect(capturedRequestBody!['format'], isA<Map<String, dynamic>>());
      final formatSchema =
          capturedRequestBody!['format'] as Map<String, dynamic>;
      expect(formatSchema['required'], containsAll(['reply_text', 'commands']));

      expect(progressEvents.first, equals('Carregando modelo na VRAM...'));
      expect(progressEvents.length, greaterThanOrEqualTo(2));

      expect(turn.replyText,
          equals('Criei o nó via Ollama com schema estruturado.'));
      expect(turn.commands, hasLength(1));
      expect(turn.commands.first.fullCommand, equals('node.upsert'));
      expect(turn.commands.first.payload['id'], equals('node_ollama_test'));
    });

    test(
        'ByokHttpAcpTransport calls provider HTTP API and AcpAgentController routes presets automatically',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('acp_byok_ctrl_');
      try {
        final credsStore = AcpCredentialsStore(
          credentialsFilePath:
              '${tempDir.path}${Platform.pathSeparator}credentials.json',
        );
        credsStore.saveSync(
          const AcpCredentials(openaiApiKey: 'sk-proj-testkey123456'),
        );

        final byokConfig =
            AcpCliConfig.forPreset(AcpCliPreset.byokApi).copyWith(
          selectedModel: 'gpt-4o-mini',
        );

        Uri? capturedUri;
        Map<String, String>? capturedHeaders;

        final byokTransport = ByokHttpAcpTransport(
          config: byokConfig,
          credentialsStore: credsStore,
          httpHandler: (uri, headers, body) async {
            capturedUri = uri;
            capturedHeaders = headers;
            return jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'reply_text': 'Resposta via OpenAI BYOK.',
                      'commands': [
                        {
                          'id': 'cmd_byok_1',
                          'domain': 'node',
                          'action': 'upsert',
                          'payload': {
                            'id': 'node_byok',
                            'label': 'Nó BYOK',
                          },
                        },
                      ],
                    }),
                  },
                },
              ],
            });
          },
        );

        final turn = await byokTransport.generateTurn(
          userPrompt: 'Teste BYOK',
          history: const [],
          systemPrompt: AsterismSystemPrompt.defaultSystemPrompt,
        );

        expect(capturedUri.toString(),
            contains('api.openai.com/v1/chat/completions'));
        expect(capturedHeaders?['Authorization'],
            equals('Bearer sk-proj-testkey123456'));
        expect(turn.replyText, equals('Resposta via OpenAI BYOK.'));
        expect(turn.commands.first.payload['id'], equals('node_byok'));

        // Verify AcpAgentController automatic transport routing
        final controller = AcpAgentController(dispatcher: dispatcher);
        expect(controller.transport, isA<OntologicalAcpTransport>());

        controller
            .updateConfig(AcpCliConfig.forPreset(AcpCliPreset.ollamaLocal));
        expect(controller.transport, isA<OllamaAcpTransport>());

        controller.updateConfig(AcpCliConfig.forPreset(AcpCliPreset.byokApi));
        expect(controller.transport, isA<ByokHttpAcpTransport>());

        controller.updateConfig(AcpCliConfig.forPreset(AcpCliPreset.geminiCli));
        expect(controller.transport, isA<CliSubprocessAcpTransport>());

        controller.dispose();
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
