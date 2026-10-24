import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/main.dart';
import 'package:desktop_app/ui/chat_drawer.dart';
import 'package:desktop_app/ui/layout/workspace_selection_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Chat Composer & ACP CLI Settings Suite (#19)', () {
    testWidgets(
        'const AsterismApp() auto-initializes runtime and renders interactive chat input and toolbar',
        (tester) async {
      await tester.pumpWidget(const AsterismApp());
      await tester.pumpAndSettle();

      // Zero-state indicator and interactive composer are both visible immediately
      expect(find.text('Zero-State Agent Session'), findsOneWidget);
      expect(find.byKey(const Key('chat_input_field')), findsOneWidget);
      expect(find.byKey(const Key('chat_send_button')), findsOneWidget);
      expect(find.byKey(const Key('chat_acp_settings_button')), findsOneWidget);

      // Composer action toolbar & selectors
      expect(
          find.byKey(const Key('chat_action_import_button')), findsOneWidget);
      expect(
          find.byKey(const Key('chat_action_mention_button')), findsOneWidget);
      expect(find.byKey(const Key('chat_action_skill_button')), findsOneWidget);
      expect(find.byKey(const Key('chat_action_query_button')), findsOneWidget);
      expect(find.byKey(const Key('chat_model_selector')), findsOneWidget);
      expect(find.byKey(const Key('chat_level_selector')), findsOneWidget);
    });

    testWidgets(
        'AcpSettingsDialog opens, switches preset to Gemini CLI, verifies CLI, and saves to AcpAgentController',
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

      await tester.pumpWidget(
        AsterismApp(
          repository: repo,
          dispatcher: dispatcher,
          acpController: controller,
        ),
      );
      await tester.pumpAndSettle();

      // Open ACP settings dialog
      await tester.tap(find.byKey(const Key('chat_acp_settings_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('acp_settings_dialog')), findsOneWidget);

      // Switch preset to Gemini CLI
      await tester.tap(find.byKey(const Key('acp_preset_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gemini CLI').last);
      await tester.pumpAndSettle();

      // Edit executable and arguments
      await tester.enterText(
        find.byKey(const Key('acp_executable_input')),
        'builtin',
      );
      await tester.enterText(
        find.byKey(const Key('acp_args_input')),
        '-p --sandbox',
      );
      await tester.pump();

      // Verify CLI button
      await tester.tap(find.byKey(const Key('acp_verify_cli_button')));
      await tester.pump();
      expect(
        find.byKey(const Key('acp_verify_status_banner')),
        findsOneWidget,
      );

      // Save settings
      await tester.tap(find.byKey(const Key('acp_save_settings_button')));
      await tester.pumpAndSettle();

      expect(controller.config.preset, equals(AcpCliPreset.geminiCli));
      expect(controller.config.executable, equals('builtin'));
      expect(controller.config.arguments, equals(['-p', '--sandbox']));
      expect(find.text('Gemini CLI'), findsOneWidget);
    });

    testWidgets(
        '@ Mention button and / Skill button open pickers, insert tokens, and execute /inspect-vision',
        (tester) async {
      final engine = SqliteEngine.inMemory();
      final repo = SqliteGraphRepository(engine);
      await repo.upsertNode(
        NodeEntity(
          id: 'node_lore_1',
          label: 'Crônicas de Aethel',
          contentMd: '# Lore Central',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      final eventSourcing =
          EventSourcingManager(engine: engine, repository: repo);
      final dispatcher = IpcCommandDispatcher(
        repository: repo,
        eventSourcing: eventSourcing,
      );
      final controller = AcpAgentController(dispatcher: dispatcher);

      await tester.pumpWidget(
        AsterismApp(
          repository: repo,
          dispatcher: dispatcher,
          acpController: controller,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open '@' mention picker and select node
      await tester.tap(find.byKey(const Key('chat_action_mention_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_mention_picker')), findsOneWidget);
      expect(
        find.byKey(const Key('chat_mention_item_node_lore_1')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('chat_mention_item_node_lore_1')));
      await tester.pumpAndSettle();

      final inputField =
          tester.widget<TextField>(find.byKey(const Key('chat_input_field')));
      expect(
        inputField.controller?.text,
        contains('@Crônicas de Aethel (node_lore_1)'),
      );

      // Clear input and test '/' skill picker -> /inspect-vision
      inputField.controller?.clear();
      await tester.pump();

      await tester.tap(find.byKey(const Key('chat_action_skill_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_skill_picker')), findsOneWidget);
      expect(
        find.byKey(const Key('chat_skill_item_/inspect-vision')),
        findsOneWidget,
      );

      await tester
          .tap(find.byKey(const Key('chat_skill_item_/inspect-vision')));
      await tester.pumpAndSettle();

      expect(inputField.controller?.text, startsWith('/inspect-vision'));

      // Send skill message
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(controller.messages.length, equals(2));
      expect(
        find.byKey(const Key('chat_tool_chip_inspect.screenshot')),
        findsOneWidget,
      );
    });

    testWidgets(
        'Query panel filters nodes, updates WorkspaceSelectionScope, Import attaches chip, and Model/Level selectors update config',
        (tester) async {
      final engine = SqliteEngine.inMemory();
      final repo = SqliteGraphRepository(engine);
      await repo.upsertNode(
        NodeEntity(
          id: 'node_alpha',
          label: 'Alpha Node',
          contentMd: 'First node',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      await repo.upsertNode(
        NodeEntity(
          id: 'node_beta',
          label: 'Beta Target',
          contentMd: 'Second node',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      final eventSourcing =
          EventSourcingManager(engine: engine, repository: repo);
      final dispatcher = IpcCommandDispatcher(
        repository: repo,
        eventSourcing: eventSourcing,
      );
      final controller = AcpAgentController(dispatcher: dispatcher);
      final selectionController = WorkspaceSelectionController();

      await tester.pumpWidget(
        WorkspaceSelectionScope(
          notifier: selectionController,
          child: AsterismApp(
            repository: repo,
            dispatcher: dispatcher,
            acpController: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open Query panel and filter for 'Beta'
      await tester.tap(find.byKey(const Key('chat_action_query_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_query_panel')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('chat_query_input')),
        'Beta',
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('chat_query_result_node_beta')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('chat_query_result_node_alpha')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('chat_query_result_node_beta')));
      await tester.pumpAndSettle();

      final drawerContext = tester.element(find.byType(ChatDrawer));
      expect(
        WorkspaceSelectionScope.readOf(drawerContext)?.selectedNodeId,
        equals('node_beta'),
      );

      // Clear any auto-attached mention chip before testing explicit Import dialog
      while (find
          .byKey(const Key('chat_attachment_chip_0'))
          .evaluate()
          .isNotEmpty) {
        final chip = tester.widget<InputChip>(
          find.byKey(const Key('chat_attachment_chip_0')),
        );
        chip.onDeleted?.call();
        await tester.pump();
      }

      // 2. Test Import dialog attaching context chip
      await tester.tap(find.byKey(const Key('chat_action_import_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_import_dialog')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('chat_import_path_input')),
        'Especificação de Arquitetura Ontológica',
      );
      await tester.tap(find.byKey(const Key('chat_import_attach_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_attachment_chip_0')), findsOneWidget);

      // 3. Test Model and Level selectors in toolbar
      await tester.tap(find.byKey(const Key('chat_model_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ontological-fast').last);
      await tester.pumpAndSettle();
      expect(controller.config.selectedModel, equals('ontological-fast'));

      await tester.tap(find.byKey(const Key('chat_level_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Max').last);
      await tester.pumpAndSettle();
      expect(controller.config.reasoningLevel, equals(AcpReasoningLevel.max));

      selectionController.dispose();
    });
  });
}
