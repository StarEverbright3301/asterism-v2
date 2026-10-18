import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/rich_buffer_primitive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RichBufferPrimitive Suite', () {
    late SqliteEngine engine;
    late SqliteGraphRepository repository;

    setUp(() {
      engine = SqliteEngine.inMemory();
      repository = SqliteGraphRepository(engine);
    });

    tearDown(() {
      repository.close();
      engine.close();
    });

    testWidgets(
        '1. Digitação contínua persiste no nó após debounce sem perda de foco',
        (tester) async {
      final initialNode = NodeEntity(
        id: 'node_doc_1',
        label: 'Documento 1',
        contentMd: '# Rascunho Inicial',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(initialNode);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RichBufferPrimitive(
              nodeId: 'node_doc_1',
              repository: repository,
              debounceDuration: const Duration(milliseconds: 50),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final inputFinder = find.byKey(const Key('rich_buffer_input_node_doc_1'));
      expect(inputFinder, findsOneWidget);
      expect(find.text('# Rascunho Inicial'), findsOneWidget);

      // Foca e digita novo texto
      await tester.tap(inputFinder);
      await tester.pumpAndSettle();

      await tester.enterText(
        inputFinder,
        '# Documento Atualizado\nTexto com escrita contínua.',
      );
      // Pump imediato: ainda dentro do debounce
      await tester.pump(const Duration(milliseconds: 20));

      var current = await repository.getNode('node_doc_1');
      expect(current!.contentMd, equals('# Rascunho Inicial'));

      // Aguarda o término do debounce
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpAndSettle();

      current = await repository.getNode('node_doc_1');
      expect(
        current!.contentMd,
        equals('# Documento Atualizado\nTexto com escrita contínua.'),
      );
    });

    testWidgets(
        '2. Atualização externa reflete no editor quando não há conflito local',
        (tester) async {
      final initialNode = NodeEntity(
        id: 'node_doc_2',
        label: 'Documento 2',
        contentMd: 'Conteúdo original',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repository.upsertNode(initialNode);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RichBufferPrimitive(
              nodeId: 'node_doc_2',
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Conteúdo original'), findsOneWidget);

      // Simula alteração externa (ex: via asterism-cli write-body)
      await repository.upsertNode(
        initialNode.copyWith(
          contentMd: 'Atualizado externamente via CLI',
          updatedAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Atualizado externamente via CLI'), findsOneWidget);
    });

    testWidgets(
        '3. Menções @ exibem sugestões e substituem token com persistência',
        (tester) async {
      final docNode = NodeEntity(
        id: 'node_main',
        label: 'Projeto Crochê',
        contentMd: 'Receita:',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      final itemNode1 = NodeEntity(
        id: 'item_novelo',
        label: 'Novelo de Lã Vermelha',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      final itemNode2 = NodeEntity(
        id: 'item_agulha',
        label: 'Agulha 3.5mm',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await repository.upsertNode(docNode);
      await repository.upsertNode(itemNode1);
      await repository.upsertNode(itemNode2);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RichBufferPrimitive(
              nodeId: 'node_main',
              repository: repository,
              debounceDuration: const Duration(milliseconds: 50),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final inputFinder = find.byKey(const Key('rich_buffer_input_node_main'));

      // Digita um token de menção '@Nov'
      await tester.tap(inputFinder);
      await tester.pumpAndSettle();

      await tester.enterText(inputFinder, 'Receita: usar @Nov');
      await tester.pumpAndSettle();

      // Menu de menções deve aparecer com sugestão para Novelo
      expect(
        find.byKey(const Key('rich_buffer_mentions_node_main')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('mention_option_item_novelo')),
        findsOneWidget,
      );

      // Clica na sugestão
      await tester.tap(find.byKey(const Key('mention_option_item_novelo')));
      await tester.pumpAndSettle();

      // Menu deve fechar
      expect(
        find.byKey(const Key('rich_buffer_mentions_node_main')),
        findsNothing,
      );

      // Texto deve conter a menção formatada
      expect(
        find.textContaining('@Novelo de Lã Vermelha (item_novelo)'),
        findsOneWidget,
      );

      // Verifica persistência no banco
      final savedNode = await repository.getNode('node_main');
      expect(
        savedNode!.contentMd,
        contains('@Novelo de Lã Vermelha (item_novelo)'),
      );
    });
  });
}
