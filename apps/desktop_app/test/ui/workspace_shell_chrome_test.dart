import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/main.dart';
import 'package:desktop_app/ui/layout/workspace_selection_scope.dart';
import 'package:desktop_app/ui/shell/asterism_top_bar.dart';
import 'package:desktop_app/ui/shell/floating_utility_dock.dart';
import 'package:desktop_app/ui/shell/node_explorer_sidebar.dart';
import 'package:desktop_app/ui/shell/workspace_status_bar.dart';
import 'package:desktop_app/ui/shell/workspace_taskbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Workspace Shell Chrome & Time Machine Suite (#22)', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late IpcCommandDispatcher dispatcher;
    late AcpAgentController controller;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing = EventSourcingManager(
        engine: engine,
        repository: repository,
      );
      dispatcher = IpcCommandDispatcher(
        repository: repository,
        eventSourcing: eventSourcing,
      );
      controller = AcpAgentController(dispatcher: dispatcher);
    });

    tearDown(() {
      controller.dispose();
      repository.close();
      engine.close();
    });

    testWidgets(
        'Renders AsterismTopBar, NodeExplorerSidebar, WorkspaceTaskbar, WorkspaceStatusBar, and FloatingUtilityDock on desktop viewport',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        AsterismApp(
          repository: repository,
          dispatcher: dispatcher,
          acpController: controller,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AsterismTopBar), findsOneWidget);
      expect(find.byType(NodeExplorerSidebar), findsOneWidget);
      expect(find.byType(WorkspaceTaskbar), findsOneWidget);
      expect(find.byType(WorkspaceStatusBar), findsOneWidget);
      expect(find.byType(FloatingUtilityDock), findsOneWidget);

      expect(find.byKey(const Key('topbar_ipc_status_pill')), findsOneWidget);
      expect(find.byKey(const Key('statusbar_active_model')), findsOneWidget);
      expect(find.byKey(const Key('statusbar_node_count')), findsOneWidget);
    });

    testWidgets(
        'Direct Manipulation: creates Schema and Node via NodeExplorerSidebar without Agent and opens split view with Graph PREVIEW card',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        AsterismApp(
          repository: repository,
          dispatcher: dispatcher,
          acpController: controller,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Click '＋ Schema' in NodeExplorerSidebar
      await tester.tap(find.byKey(const Key('explorer_add_schema_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('quick_schema_dialog')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('quick_schema_label_input')),
        'Personagem',
      );
      await tester.enterText(
        find.byKey(const Key('quick_schema_id_input')),
        'character_schema',
      );
      await tester.enterText(
        find.byKey(const Key('quick_schema_fields_input')),
        'role:string, affinity:string',
      );
      await tester.tap(find.byKey(const Key('quick_schema_save_button')));
      await tester.pumpAndSettle();

      final savedSchema = await repository.getSchema('character_schema');
      expect(savedSchema, isNotNull);
      expect(savedSchema!.label, equals('Personagem'));

      // 2. Click '＋ Nó' in NodeExplorerSidebar
      await tester.tap(find.byKey(const Key('explorer_add_node_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('quick_node_dialog')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('quick_node_label_input')),
        'Lyra Vhal',
      );
      await tester.enterText(
        find.byKey(const Key('quick_node_folder_input')),
        'Personagens',
      );
      await tester.enterText(
        find.byKey(const Key('quick_node_content_input')),
        '# Lyra Vhal\nCartógrafa de Runas da Ilha Serrana.',
      );
      await tester.tap(find.byKey(const Key('quick_node_save_button')));
      await tester.pumpAndSettle();

      // Node should appear immediately in NodeExplorerSidebar under folder 'Personagens'
      expect(
          find.byKey(const Key('explorer_folder_Personagens')), findsOneWidget);
      expect(find.text('Lyra Vhal'), findsWidgets);

      // GraphCanvas should be active and display the floating PREVIEW card for the selected node
      expect(find.byKey(const Key('graph_node_preview_card')), findsOneWidget);
      expect(
          find.byKey(const Key('graph_preview_open_button')), findsOneWidget);
      expect(find.byKey(const Key('graph_preview_connect_button')),
          findsOneWidget);
      expect(find.text('1 nós'), findsOneWidget);
    });

    testWidgets(
        'Global Command Palette (Ctrl+K / topbar button) filters nodes in real time and selects target node',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.now();
      await repository.upsertNode(
        NodeEntity(
          id: 'char_lyra',
          label: 'Lyra Vhal',
          tags: const ['folder:Personagens'],
          contentMd: '# Lyra',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repository.upsertNode(
        NodeEntity(
          id: 'loc_ilha',
          label: 'Ilha Serrana',
          tags: const ['folder:Locais'],
          contentMd: '# Ilha',
          createdAt: now,
          updatedAt: now,
        ),
      );

      final selectionController = WorkspaceSelectionController();

      await tester.pumpWidget(
        WorkspaceSelectionScope(
          notifier: selectionController,
          child: AsterismApp(
            repository: repository,
            dispatcher: dispatcher,
            acpController: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Trigger via Ctrl+K keyboard shortcut
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('command_palette_dialog')), findsOneWidget);
      expect(find.byKey(const Key('command_palette_search_input')),
          findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('command_palette_search_input')),
        'Ilha',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('command_palette_node_loc_ilha')),
          findsOneWidget);
      expect(find.byKey(const Key('command_palette_node_char_lyra')),
          findsNothing);

      await tester.tap(find.byKey(const Key('command_palette_node_loc_ilha')));
      await tester.pumpAndSettle();

      expect(selectionController.selectedNodeId, equals('loc_ilha'));
      selectionController.dispose();
    });

    testWidgets(
        'Time Machine Popover enforces FK Guard on Cherry-Pick and rolls back sequentially on Rollback-to-Point',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.now();
      // 1. Create Schema
      await repository.upsertSchema(
        SchemaDefinition(
          id: 'character_schema',
          label: 'Personagem',
          fields: const {
            'role': FieldDefinition(name: 'role', type: FieldType.string),
          },
          createdAt: now,
          updatedAt: now,
        ),
      );
      final schemaEventId =
          (await eventSourcing.getHistory(limit: 1)).first.eventId;

      // 2. Create dependent Node
      await repository.upsertNode(
        NodeEntity(
          id: 'char_lyra',
          schemaId: 'character_schema',
          label: 'Lyra Vhal',
          tags: const ['folder:Personagens'],
          data: const {'role': 'Cartógrafa'},
          contentMd: '# Lyra Vhal',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Activate a graph view so GraphCanvas is mounted
      await repository.upsertView(
        ViewDefinition(
          id: 'v_graph',
          name: 'Grafo',
          layoutTreeJson: jsonEncode({
            'id': 'root_g',
            'type': 'graph_canvas',
            'title': 'Grafo',
            'props': <String, dynamic>{},
          }),
          isActive: true,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await tester.pumpWidget(
        AsterismApp(
          repository: repository,
          dispatcher: dispatcher,
          acpController: controller,
        ),
      );
      await tester.pumpAndSettle();

      // Open Time Machine popover from FloatingUtilityDock
      await tester.tap(find.byKey(const Key('dock_time_machine_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('time_machine_popover')), findsOneWidget);
      expect(
        find.byKey(Key('time_machine_event_$schemaEventId')),
        findsOneWidget,
      );

      // Try Cherry-Pick reverting the schema while Lyra Vhal depends on it
      await tester.tap(
        find.byKey(Key('time_machine_revert_btn_$schemaEventId')),
      );
      await tester.pumpAndSettle();

      // Expect FK Guard feedback banner blocking the isolated revert
      expect(find.byKey(const Key('time_machine_feedback_banner')),
          findsOneWidget);
      expect(find.textContaining('Não é possível reverter isoladamente'),
          findsOneWidget);
      expect(await repository.getNode('char_lyra'), isNotNull);

      // Switch to 'Reverter até este ponto' (Rollback-to-Point)
      await tester.tap(find.byKey(const Key('time_machine_mode_rollback_to')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(Key('time_machine_revert_btn_$schemaEventId')),
      );
      await tester.pumpAndSettle();

      // Both node and schema are rolled back and UI updates reactively
      expect(await repository.getNode('char_lyra'), isNull);
      expect(await repository.getSchema('character_schema'), isNull);
      expect(find.text('0 nós'), findsOneWidget);
    });
  });
}
