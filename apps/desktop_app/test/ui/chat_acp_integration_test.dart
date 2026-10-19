import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/main.dart';
import 'package:desktop_app/ui/chat_drawer.dart';
import 'package:desktop_app/ui/shell_scaffold.dart';
import 'package:desktop_app/ui/workspace_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Chat Drawer & ACP Protocol E2E Integration Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late EventSourcingManager eventSourcing;
    late VisualInspectorService inspector;
    late IpcCommandDispatcher dispatcher;
    late AcpAgentController controller;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      eventSourcing =
          EventSourcingManager(engine: engine, repository: repository);
      inspector =
          VisualInspectorService(viewportWidth: 1200, viewportHeight: 800);
      dispatcher = IpcCommandDispatcher(
        repository: repository,
        eventSourcing: eventSourcing,
        visualInspector: inspector,
      );
      controller = AcpAgentController(
        dispatcher: dispatcher,
        transport: OntologicalAcpTransport(),
      );
    });

    tearDown(() {
      controller.dispose();
      repository.close();
      engine.close();
    });

    testWidgets(
      '1. Fluxo E2E: comando em linguagem natural decompõe nos 4 átomos, atualiza o canvas e executa o loop de visão',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: ShellScaffold(
              initialDrawerOpen: true,
              repository: repository,
              dispatcher: dispatcher,
              acpController: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verifica estado inicial
        expect(find.byType(ShellScaffold), findsOneWidget);
        expect(find.byType(WorkspaceCanvas), findsOneWidget);
        expect(find.byType(ChatDrawer), findsOneWidget);
        expect(find.text('Zero-State Agent Session'), findsOneWidget);
        expect(find.byKey(const Key('chat_input_field')), findsOneWidget);
        expect(find.byKey(const Key('chat_send_button')), findsOneWidget);

        // 2. Digita instrução em linguagem natural
        const userInput = 'monte um espaço de escrita com notas ao lado';
        await tester.enterText(
          find.byKey(const Key('chat_input_field')),
          userInput,
        );
        await tester.pump();

        // 3. Clica no botão de enviar
        await tester.tap(find.byKey(const Key('chat_send_button')));
        await tester.pump();

        // Aguarda a resposta assíncrona do agente chegar
        while (controller.messages.length < 2) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();

        // 4. Verifica chat: input limpo, mensagem do usuário e resposta do assistente
        final inputField =
            tester.widget<TextField>(find.byKey(const Key('chat_input_field')));
        expect(inputField.controller?.text, isEmpty);
        expect(find.text(userInput), findsOneWidget);
        expect(
          find.textContaining('Espaço de trabalho ontológico criado!'),
          findsOneWidget,
        );

        // 5. Verifica chips de tool calls dos 4 átomos ontológicos + loop visual
        expect(
          find.byKey(const Key('chat_tool_chip_schema.upsert')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat_tool_chip_node.upsert')),
          findsAtLeastNWidgets(1),
        );
        expect(
          find.byKey(const Key('chat_tool_chip_edge.link')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat_tool_chip_view.set-tree')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat_tool_chip_inspect.screenshot')),
          findsOneWidget,
        );

        // 6. Verifica badge de visão inspecionada e anotada
        expect(find.text('[Tela Inspecionada & Anotada]'), findsOneWidget);

        // 7. Verifica projeção visual no WorkspaceCanvas (Split com dois painéis)
        expect(
          find.byKey(const Key('split_divider_split_root')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('primitive_rich_buffer_panel_editor')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('primitive_rich_buffer_panel_notes')),
          findsOneWidget,
        );
        expect(find.textContaining('# Espaço de Escrita'), findsOneWidget);
        expect(find.textContaining('# Notas de Apoio'), findsOneWidget);

        // 8. Validação do Repositório de Grafo
        final activeView = await repository.getActiveView();
        expect(activeView, isNotNull);
        expect(activeView!.id, equals('view_writing_space'));
        final activeTree =
            jsonDecode(activeView.layoutTreeJson) as Map<String, dynamic>;
        expect(activeTree['type'], equals('split'));
        expect(activeTree['direction'], equals('horizontal'));

        final schema = await repository.getSchema('document_schema');
        expect(schema, isNotNull);
        expect(schema!.label, equals('Documento'));

        final docNode = await repository.getNode('doc_writing');
        expect(docNode, isNotNull);
        expect(docNode!.label, equals('Texto Principal'));

        final notesNode = await repository.getNode('notes_support');
        expect(notesNode, isNotNull);
        expect(notesNode!.label, equals('Notas de Apoio'));

        final edges = await repository.queryEdges(
          sourceId: 'doc_writing',
          targetId: 'notes_support',
        );
        expect(edges.length, equals(1));
        expect(edges.first.relation, equals('references'));
      },
    );

    testWidgets(
      '2. Input vazio ou apenas com espaços não envia mensagem nem executa comandos',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: ShellScaffold(
              initialDrawerOpen: true,
              repository: repository,
              dispatcher: dispatcher,
              acpController: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('chat_input_field')),
          '     ',
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('chat_send_button')));
        await tester.pumpAndSettle();

        expect(controller.messages, isEmpty);
        expect(find.text('Zero-State Agent Session'), findsOneWidget);
      },
    );

    testWidgets(
      '3. Retração e expansão do drawer preservam o histórico de mensagens e chips ontológicos',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: ShellScaffold(
              initialDrawerOpen: true,
              repository: repository,
              dispatcher: dispatcher,
              acpController: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Envia mensagem
        await tester.enterText(
          find.byKey(const Key('chat_input_field')),
          'monte um espaço de escrita com notas ao lado',
        );
        await tester.tap(find.byKey(const Key('chat_send_button')));
        await tester.pump();

        while (controller.messages.length < 2) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();

        expect(find.text('[Tela Inspecionada & Anotada]'), findsOneWidget);

        // Fecha drawer
        await tester.tap(find.byTooltip('Collapse Chat'));
        await tester.pumpAndSettle();

        final collapsedSize = tester.getSize(find.byType(ChatDrawer));
        expect(collapsedSize.width, equals(48.0));

        // Reabre drawer
        await tester.tap(find.byTooltip('Open Chat'));
        await tester.pumpAndSettle();

        final expandedSize = tester.getSize(find.byType(ChatDrawer));
        expect(expandedSize.width, equals(360.0));

        // Histórico permanece intacto
        expect(
          find.text('monte um espaço de escrita com notas ao lado'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat_tool_chip_inspect.screenshot')),
          findsOneWidget,
        );
        expect(find.text('[Tela Inspecionada & Anotada]'), findsOneWidget);
      },
    );

    testWidgets(
      '4. Injeção direta via AsterismApp propaga AcpAgentController para ShellScaffold',
      (tester) async {
        await tester.pumpWidget(
          AsterismDesktopApp(
            repository: repository,
            dispatcher: dispatcher,
            acpController: controller,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AsterismApp), findsOneWidget);
        expect(find.byType(ShellScaffold), findsOneWidget);
        expect(find.byType(ChatDrawer), findsOneWidget);
        expect(find.byKey(const Key('chat_input_field')), findsOneWidget);
      },
    );
  });
}
