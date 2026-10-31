import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/main.dart';
import 'package:desktop_app/ui/settings/settings_workspace_view.dart';
import 'package:desktop_app/ui/shell/workspace_taskbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SettingsWorkspaceView, BYOK Isolation & DB Maintenance Suite (#23)',
      () {
    late Directory tempDir;
    late String dbFilePath;
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late IpcCommandDispatcher dispatcher;
    late AcpCliConfigStore configStore;
    late AcpCredentialsStore credentialsStore;
    late AcpAgentController controller;
    late WorkspaceManager workspaceManager;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('settings_view_test_');
      dbFilePath = '${tempDir.path}${Platform.pathSeparator}.asterism.db';
      engine = SqliteEngine.openFile(dbFilePath);
      repository = SqliteGraphRepository(engine);
      eventSourcing = EventSourcingManager(
        engine: engine,
        repository: repository,
      );
      dispatcher = IpcCommandDispatcher(
        repository: repository,
        eventSourcing: eventSourcing,
      );
      configStore = AcpCliConfigStore(
        configFilePath:
            '${tempDir.path}${Platform.pathSeparator}acp_config.json',
      );
      credentialsStore = AcpCredentialsStore(
        credentialsFilePath:
            '${tempDir.path}${Platform.pathSeparator}credentials.json',
      );
      controller = AcpAgentController(
        dispatcher: dispatcher,
        credentialsStore: credentialsStore,
      );
      workspaceManager = WorkspaceManager(baseConfigDir: tempDir.path);
    });

    tearDown(() async {
      controller.dispose();
      await workspaceManager.dispose();
      repository.close();
      engine.checkpointAndClose();
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    testWidgets(
      '1. Abre SettingsWorkspaceView pelo botão explorer_settings_profile_button na Sidebar, navega pelas 4 abas e retorna ao workspace',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          AsterismApp(
            repository: repository,
            dispatcher: dispatcher,
            acpController: controller,
            workspaceManager: workspaceManager,
            configStore: configStore,
            credentialsStore: credentialsStore,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SettingsWorkspaceView), findsNothing);

        // Clica no rodapé Configurações & Perfil da NodeExplorerSidebar
        await tester.tap(
          find.byKey(const Key('explorer_settings_profile_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SettingsWorkspaceView), findsOneWidget);
        expect(find.byKey(const Key('settings_search_input')), findsOneWidget);
        expect(find.byKey(const Key('settings_nav_general')), findsOneWidget);
        expect(
            find.byKey(const Key('settings_nav_appearance')), findsOneWidget);
        expect(find.byKey(const Key('settings_nav_byok')), findsOneWidget);
        expect(find.byKey(const Key('settings_nav_database')), findsOneWidget);

        // Aba 1 ativa por padrão: Geral e Agente
        expect(find.text('NOVAS THREADS DO AGENTE'), findsOneWidget);
        expect(find.text('ORGANIZAÇÃO'), findsOneWidget);

        // Navega para Aba 2: Aparência
        await tester.tap(find.byKey(const Key('settings_nav_appearance')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_theme_dark_button')),
            findsOneWidget);
        expect(find.byKey(const Key('settings_theme_light_button')),
            findsOneWidget);

        // Navega para Aba 3: Modelos BYOK
        await tester.tap(find.byKey(const Key('settings_nav_byok')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_byok_openai_input')),
            findsOneWidget);

        // Navega para Aba 4: Banco e armazenamento
        await tester.tap(find.byKey(const Key('settings_nav_database')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_compact_db_button')),
            findsOneWidget);

        // Clica em '← Voltar ao workspace'
        await tester.tap(
          find.byKey(const Key('settings_back_to_workspace_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SettingsWorkspaceView), findsNothing);
      },
    );

    testWidgets(
      '2. Aba Geral e Agente: altera Confirmar antes de salvar e Janelas acopladas à barra, persistindo em AcpCliConfig e ocultando/exibindo WorkspaceTaskbar',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          AsterismApp(
            repository: repository,
            dispatcher: dispatcher,
            acpController: controller,
            workspaceManager: workspaceManager,
            configStore: configStore,
            credentialsStore: credentialsStore,
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.config.confirmBeforeSave, isFalse);
        expect(controller.config.dockedWindowsInBar, isTrue);
        expect(find.byType(WorkspaceTaskbar), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('explorer_settings_profile_button')),
        );
        await tester.pumpAndSettle();

        // Altera Confirmar antes de salvar
        final confirmSwitch =
            find.byKey(const Key('settings_confirm_before_save_switch'));
        await tester.ensureVisible(confirmSwitch);
        await tester.pumpAndSettle();
        await tester.tap(confirmSwitch);
        await tester.pumpAndSettle();
        expect(controller.config.confirmBeforeSave, isTrue);
        expect(configStore.loadSync().confirmBeforeSave, isTrue);

        // Altera Janelas acopladas à barra
        final dockedSwitch =
            find.byKey(const Key('settings_docked_windows_switch'));
        await tester.ensureVisible(dockedSwitch);
        await tester.pumpAndSettle();
        await tester.tap(dockedSwitch);
        await tester.pumpAndSettle();
        expect(controller.config.dockedWindowsInBar, isFalse);
        expect(configStore.loadSync().dockedWindowsInBar, isFalse);
        expect(find.byType(WorkspaceTaskbar), findsNothing);
      },
    );

    testWidgets(
      '3. Aba Aparência: alterna entre Escuro (#09090B) e Claro (#FAFAFA) atualizando o ThemeMode do AsterismApp em tempo real',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          AsterismApp(
            repository: repository,
            dispatcher: dispatcher,
            acpController: controller,
            workspaceManager: workspaceManager,
            configStore: configStore,
            credentialsStore: credentialsStore,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('explorer_settings_profile_button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('settings_nav_appearance')));
        await tester.pumpAndSettle();

        var materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.themeMode, equals(ThemeMode.dark));

        // Alterna para tema Claro
        await tester.tap(find.byKey(const Key('settings_theme_light_button')));
        await tester.pumpAndSettle();

        materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.themeMode, equals(ThemeMode.light));

        // Alterna de volta para tema Escuro
        await tester.tap(find.byKey(const Key('settings_theme_dark_button')));
        await tester.pumpAndSettle();

        materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.themeMode, equals(ThemeMode.dark));
      },
    );

    testWidgets(
      '4. Aba Modelos BYOK (Blindagem #5): persiste chave exclusivamente em credentials.json com máscara sk-...cdef e NUNCA em acp_config.json',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          AsterismApp(
            repository: repository,
            dispatcher: dispatcher,
            acpController: controller,
            workspaceManager: workspaceManager,
            configStore: configStore,
            credentialsStore: credentialsStore,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('explorer_settings_profile_button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('settings_nav_byok')));
        await tester.pumpAndSettle();

        const rawOpenAiKey = 'sk-proj-1234567890abcdef';
        await tester.enterText(
          find.byKey(const Key('settings_byok_openai_input')),
          rawOpenAiKey,
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('settings_save_byok_button')));
        await tester.pumpAndSettle();

        // Verifica confirmação e máscara na UI
        expect(
          find.byKey(const Key('settings_byok_saved_banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('settings_masked_openai_key')),
          findsOneWidget,
        );
        expect(find.text('sk-...cdef'), findsOneWidget);

        // Verifica que credentials.json contém a chave
        final credsFile = File(credentialsStore.credentialsFilePath);
        expect(credsFile.existsSync(), isTrue);
        expect(credsFile.readAsStringSync(), contains(rawOpenAiKey));

        // Garante que acp_config.json NÃO contém a chave secreta
        configStore.saveSync(controller.config);
        final configFile = File(configStore.configFilePath);
        expect(configFile.existsSync(), isTrue);
        expect(configFile.readAsStringSync(), isNot(contains(rawOpenAiKey)));
      },
    );

    testWidgets(
      '5. Aba Banco e armazenamento (Blindagem #1): executa Compactar Banco (VACUUM com streams ativas) sem SQLITE_BUSY e cria/restaura Snapshot',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime.now();
        await repository.upsertNode(
          NodeEntity(
            id: 'node_db_test',
            label: 'Nó de Teste DB',
            contentMd: '# Conteúdo de Teste',
            createdAt: now,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(
          AsterismApp(
            repository: repository,
            dispatcher: dispatcher,
            acpController: controller,
            workspaceManager: workspaceManager,
            configStore: configStore,
            credentialsStore: credentialsStore,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('explorer_settings_profile_button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('settings_nav_database')));
        await tester.pumpAndSettle();

        // 1. Compactar Banco com watchers da UI ativos
        await tester.tap(find.byKey(const Key('settings_compact_db_button')));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('settings_db_maintenance_banner')),
          findsOneWidget,
        );

        // 2. Criar Snapshot Agora
        await tester.tap(
          find.byKey(const Key('settings_create_snapshot_button')),
        );
        await tester.pumpAndSettle();

        final snapshots = await eventSourcing.listSnapshots();
        expect(snapshots, isNotEmpty);
        final createdSnap = snapshots.first;

        expect(
          find.byKey(Key('settings_restore_snapshot_$createdSnap')),
          findsOneWidget,
        );

        // Remove o nó e restaura pelo botão do snapshot
        await repository.deleteNode('node_db_test');
        expect(await repository.getNode('node_db_test'), isNull);

        await tester.tap(
          find.byKey(Key('settings_restore_snapshot_$createdSnap')),
        );
        await tester.pumpAndSettle();

        expect(await repository.getNode('node_db_test'), isNotNull);
      },
    );
  });
}
