import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/html_sandbox_bridge.dart';
import 'package:desktop_app/ui/primitives/html_sandbox_primitive.dart';
import 'package:desktop_app/ui/primitives/property_inspector_primitive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HtmlSandbox & AsterismJsBridge Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;
    late AsterismJsBridge bridge;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
      bridge = AsterismJsBridge.fromRepository(repository);
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    testWidgets('1. Query de nós via JS Bridge retorna nós reais do SQLite',
        (tester) async {
      final node1 = NodeEntity(
        id: 'n1',
        label: 'Novelo de Lã Vermelha',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      final node2 = NodeEntity(
        id: 'n2',
        label: 'Agulha de Bambu 4.0mm',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(node1);
      await repository.upsertNode(node2);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HtmlSandboxPrimitive(
              panelId: 'sandbox_query',
              title: 'Sandbox Consulta',
              repository: repository,
              bridge: bridge,
              htmlContent: '<h1>Consulta de Dados</h1>',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Simula requisição vinda do script JS: window.asterism.nodes.query({ search: 'Novelo' })
      final response = await bridge.handleJsMessage(
        jsonEncode({
          'request_id': 'req_1',
          'domain': 'node',
          'action': 'query',
          'payload': {'search': 'Novelo'},
        }),
      );

      expect(response['ok'], isTrue);
      expect(response['request_id'], equals('req_1'));
      final nodes = response['data']['nodes'] as List;
      expect(nodes.length, equals(1));
      expect(nodes.first['id'], equals('n1'));
      expect(nodes.first['label'], equals('Novelo de Lã Vermelha'));
    });

    testWidgets(
        '2. Mutação via JS Bridge reflete imediatamente em outro painel Flutter',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final schema = SchemaDefinition(
        id: 'item_schema',
        label: 'Item',
        fields: {
          'price': const FieldDefinition(
            name: 'price',
            type: FieldType.number,
          ),
        },
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertSchema(schema);

      final node = NodeEntity(
        id: 'item_1',
        schemaId: 'item_schema',
        label: 'Item Teste',
        data: const {'price': 25.0},
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(node);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                Expanded(
                  child: HtmlSandboxPrimitive(
                    panelId: 'sandbox_mutator',
                    repository: repository,
                    bridge: bridge,
                    htmlContent: '<button id="btn">Atualizar</button>',
                  ),
                ),
                Expanded(
                  child: PropertyInspectorPrimitive(
                    nodeId: 'item_1',
                    repository: repository,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica valor inicial de 25.0 no painel Flutter vizinho
      expect(find.text('25.0'), findsOneWidget);

      // Simula chamada JS: window.asterism.nodes.patch('item_1', { price: 88.0 })
      final response = await bridge.handleJsMessage(
        jsonEncode({
          'request_id': 'req_patch',
          'domain': 'node',
          'action': 'patch',
          'payload': {
            'id': 'item_1',
            'data': {'price': 88.0},
          },
        }),
      );
      expect(response['ok'], isTrue);

      await tester.pumpAndSettle();

      // O painel do PropertyInspectorPrimitive ao lado DEVE refletir 88.0 na tela!
      expect(find.text('88.0'), findsOneWidget);
    });

    testWidgets(
        '3. Erros de JS ficam contidos no banner do painel sem derrubar o host',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HtmlSandboxPrimitive(
              panelId: 'sandbox_faulty',
              title: 'Sandbox com Falha',
              repository: repository,
              bridge: bridge,
              htmlContent:
                  '<script>throw new Error("Simulated JS Failure");</script>',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Inicialmente sem banner de erro
      expect(
        find.byKey(const Key('html_sandbox_error_banner_sandbox_faulty')),
        findsNothing,
      );

      // Simula evento de erro capturado por window.onerror
      await bridge.handleJsMessage(
        jsonEncode({
          'type': 'js_error',
          'message':
              'ReferenceError: invalidFunction is not defined (linha 42)',
        }),
      );
      await tester.pumpAndSettle();

      // O banner de erro deve ser exibido isoladamente dentro do painel
      final bannerFinder =
          find.byKey(const Key('html_sandbox_error_banner_sandbox_faulty'));
      expect(bannerFinder, findsOneWidget);
      expect(
        find.textContaining('invalidFunction is not defined'),
        findsOneWidget,
      );

      // Fecha o banner clicando no botão 'close'
      await tester.tap(find.descendant(
        of: bannerFinder,
        matching: find.byIcon(Icons.close),
      ));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('html_sandbox_error_banner_sandbox_faulty')),
        findsNothing,
      );
    });
  });
}
