import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/rich_buffer_primitive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'RichBuffer alterna entre Modo Edicao e Modo Leitura com Markdown renderizado',
      (tester) async {
    final engine = SqliteEngine.inMemory();
    final repo = SqliteGraphRepository(engine);
    await repo.upsertNode(NodeEntity(
      id: 'doc_test',
      label: 'Capítulo 01',
      contentMd: '# A Chama Fractal\n\nA luz dobrou-se sobre si mesma.',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RichBufferPrimitive(nodeId: 'doc_test', repository: repo),
      ),
    ));
    await tester.pumpAndSettle();

    // Toggle button deve existir
    expect(
        find.byKey(const Key('rich_buffer_view_mode_toggle')), findsOneWidget);

    // Inicialmente no modo edição
    expect(find.byKey(const Key('rich_buffer_input_doc_test')), findsOneWidget);
    expect(find.byKey(const Key('rich_buffer_markdown_view')), findsNothing);

    // Alterna para modo leitura
    await tester.tap(find.byKey(const Key('rich_buffer_view_mode_toggle')));
    await tester.pumpAndSettle();

    // No modo leitura, o Markdown é renderizado e o campo de texto de edição é ocultado
    expect(find.byKey(const Key('rich_buffer_markdown_view')), findsOneWidget);
    expect(find.text('A Chama Fractal'), findsOneWidget);
    expect(
        find.textContaining('A luz dobrou-se sobre si mesma.'), findsOneWidget);

    // Alterna de volta para modo edição
    await tester.tap(find.byKey(const Key('rich_buffer_view_mode_toggle')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rich_buffer_input_doc_test')), findsOneWidget);
    expect(find.byKey(const Key('rich_buffer_markdown_view')), findsNothing);
  });
}
