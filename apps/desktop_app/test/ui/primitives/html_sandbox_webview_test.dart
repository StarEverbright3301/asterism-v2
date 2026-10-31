import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/html_sandbox_primitive.dart';
import 'package:desktop_app/ui/primitives/webview_adapter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'HtmlSandboxPrimitive inicializa com adaptador nativo e processa mensagens da bridge',
      (tester) async {
    final engine = SqliteEngine.inMemory();
    final repo = SqliteGraphRepository(engine);

    final adapter = HeadlessWebviewAdapter();

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HtmlSandboxPrimitive(
          panelId: 'sandbox_test',
          title: 'Simulador Rúnico',
          htmlContent: '<h1>Widget Interativo</h1>',
          repository: repo,
          webviewAdapter: adapter,
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('html_sandbox_viewport_sandbox_test')),
        findsOneWidget);
    expect(find.byKey(const Key('html_sandbox_webview_host_sandbox_test')),
        findsOneWidget);
    expect(find.text('window.asterism'), findsOneWidget);

    // Simula mensagem enviada do JS: inserção de um nó via window.asterism.nodes.upsert
    adapter.simulateWebMessage('''{
      "request_id": "js_test_1",
      "domain": "node",
      "action": "upsert",
      "payload": {
        "id": "node_from_js",
        "label": "Runa Forjada no JS",
        "content_md": "Criada pelo Edge WebView2"
      }
    }''');

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Verifica se o nó foi persistido de verdade no SQLite
    final createdNode = await repo.getNode('node_from_js');
    expect(createdNode, isNotNull);
    expect(createdNode!.label, equals('Runa Forjada no JS'));
  });
}
