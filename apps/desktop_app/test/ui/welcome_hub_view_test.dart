import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/main.dart';
import 'package:desktop_app/theme/asterism_tokens.dart';
import 'package:desktop_app/ui/acp_settings_dialog.dart';
import 'package:desktop_app/ui/welcome/welcome_hub_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WelcomeHubView & AsterismTokens Suite (Fatia 6.3 - #21)', () {
    late Directory tempDir;
    late WorkspaceManager workspaceManager;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('welcome_hub_test_');
      workspaceManager = WorkspaceManager(baseConfigDir: tempDir.path);
    });

    tearDown(() async {
      await workspaceManager.dispose();
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    testWidgets(
      '1. Renderiza WelcomeHubView dentro de workspace_zero_state com tokens Dark e Light sem overflow',
      (tester) async {
        for (final brightness in [Brightness.dark, Brightness.light]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AsterismTokens.buildTheme(brightness),
              home: Scaffold(
                body: WelcomeHubView(workspaceManager: workspaceManager),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(WelcomeHubView), findsOneWidget);
          expect(find.text('Bem-vindo de volta'), findsOneWidget);
          expect(
            find.byKey(const Key('welcome_new_blank_world_button')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('welcome_open_local_workspace_button')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('welcome_import_json_button')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('welcome_preset_fantasy_writer')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('welcome_preset_rpg_master')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('welcome_preset_lore_researcher')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('welcome_preset_magic_system')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      '2. Clicar no Starter Preset Escritor de Fantasia cria Crônicas de Vhal (.asterism.db) e projeta a View dividida via hot-swap',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          AsterismApp(
            workspaceManager: workspaceManager,
          ),
        );
        await tester.pumpAndSettle();

        // Zero state com WelcomeHubView está visível inicialmente
        expect(find.byKey(const Key('workspace_zero_state')), findsOneWidget);
        expect(find.byType(WelcomeHubView), findsOneWidget);

        // Clica no preset Escritor de Fantasia
        await tester.tap(
          find.byKey(const Key('welcome_preset_fantasy_writer')),
        );
        await tester.pumpAndSettle();

        // Verifica que a sessão Crônicas de Vhal foi ativada e o arquivo .asterism.db existe
        final session = workspaceManager.currentSession;
        expect(session, isNotNull);
        expect(session!.name, equals('Crônicas de Vhal'));
        expect(File(session.dbPath).existsSync(), isTrue);

        // Verifica que o hot-swap substituiu o WelcomeHubView pela View dividida de Crônicas de Vhal
        expect(
          find.byKey(const ValueKey('canvas_root_split_vhal_root')),
          findsOneWidget,
        );
        expect(find.textContaining('Capítulo 01'), findsWidgets);
        expect(find.textContaining('Lyra Vhal'), findsWidgets);
      },
    );

    testWidgets(
      '3. Clicar em Novo mundo em branco abre modal, cria .asterism.db customizado e abre editor',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          AsterismApp(
            workspaceManager: workspaceManager,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('welcome_new_blank_world_button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('welcome_world_name_input')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('welcome_world_name_input')),
          'Reino de Solaria',
        );
        await tester.tap(
          find.byKey(const Key('welcome_confirm_create_button')),
        );
        await tester.pumpAndSettle();

        final session = workspaceManager.currentSession;
        expect(session, isNotNull);
        expect(session!.name, equals('Reino de Solaria'));
        expect(File(session.dbPath).existsSync(), isTrue);
        expect(
          find.byKey(const ValueKey('canvas_root_view_blank_root')),
          findsOneWidget,
        );
        expect(find.textContaining('Reino de Solaria'), findsWidgets);
      },
    );

    testWidgets(
      '4. Exibe mundos na coluna RECENTES e realiza troca de mundo ao clicar num item recente',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // Pré-popula dois mundos e fecha a sessão atual para iniciar no WelcomeHubView
        await workspaceManager.createFromPreset(StarterPresetType.rpgMaster);
        await workspaceManager.createFromPreset(StarterPresetType.magicSystem);
        await workspaceManager.closeCurrentSession();

        await tester.pumpWidget(
          AsterismApp(
            workspaceManager: workspaceManager,
          ),
        );
        await tester.pumpAndSettle();

        // Verifica que os 2 mundos aparecem na coluna RECENTES
        expect(
          find.byKey(const Key('welcome_recent_item_Campanha de Valdoria')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('welcome_recent_item_Sistema de Magia Runa')),
          findsOneWidget,
        );

        // Clica no mundo recente "Campanha de Valdoria"
        await tester.tap(
          find.byKey(const Key('welcome_recent_item_Campanha de Valdoria')),
        );
        await tester.pumpAndSettle();

        expect(workspaceManager.currentSession?.name, 'Campanha de Valdoria');
        expect(
          find.byKey(const ValueKey('canvas_root_split_rpg_root')),
          findsOneWidget,
        );
        expect(find.textContaining('Sessão 01'), findsWidgets);
      },
    );

    testWidgets(
      '5. AcpSettingsDialog possui botão Auto-Detectar no PC e aplica o melhor runtime escaneado',
      (tester) async {
        final engine = SqliteEngine.inMemory();
        final repo = SqliteGraphRepository(engine);
        final eventSourcing =
            EventSourcingManager(engine: engine, repository: repo);
        final dispatcher = IpcCommandDispatcher(
          repository: repo,
          eventSourcing: eventSourcing,
        );
        final controller = AcpAgentController(dispatcher: dispatcher);

        final mockScanner = AcpRuntimeScanner(
          httpGetTags: (_) async =>
              '{"models":[{"name":"qwen2.5-coder:7b"},{"name":"llama3.2:latest"}]}',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AsterismTokens.buildTheme(Brightness.dark),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open_acp_dialog_btn'),
                  onPressed: () {
                    showDialog<AcpCliConfig>(
                      context: context,
                      builder: (_) => AcpSettingsDialog(
                        controller: controller,
                        runtimeScanner: mockScanner,
                      ),
                    );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_acp_dialog_btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('acp_scan_runtimes_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('acp_scan_runtimes_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('acp_scan_result_banner')),
          findsOneWidget,
        );
        expect(find.textContaining('qwen2.5-coder:7b'), findsWidgets);

        await tester.tap(find.byKey(const Key('acp_save_settings_button')));
        await tester.pumpAndSettle();

        expect(controller.config.preset, equals(AcpCliPreset.ollamaLocal));
        expect(controller.config.selectedModel, equals('qwen2.5-coder:7b'));

        controller.dispose();
        repo.close();
        engine.close();
      },
    );
  });
}
