import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('ACP Agent Controller & Ontological System Prompt Suite', () {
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
          VisualInspectorService(viewportWidth: 1000, viewportHeight: 600);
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

    test(
        '1. AsterismSystemPrompt e OntologicalPromptParser validam as 4 seções e extraem comandos',
        () async {
      final prompt = await AsterismSystemPrompt.loadFromFileOrDefault();

      // Validação das 4 seções obrigatórias + loop de inspeção visual
      expect(OntologicalPromptParser.validatePrompt(prompt), isTrue);

      // Extração de comandos embutidos em markdown JSON
      const sampleLlmOutput = '''
Com certeza! Aqui está o comando estruturado para montar a tela:
```json
[
  {
    "domain": "schema",
    "action": "upsert",
    "payload": {
      "id": "todo_schema",
      "label": "Tarefa"
    }
  },
  {
    "domain": "view",
    "action": "set-tree",
    "payload": {
      "id": "view_todos",
      "name": "Lista de Tarefas",
      "layout": "{\\"id\\":\\"panel_1\\",\\"type\\":\\"rich_buffer\\"}"
    }
  }
]
```
      ''';

      final extracted =
          OntologicalPromptParser.extractCommands(sampleLlmOutput);
      expect(extracted.length, equals(2));
      expect(extracted[0].domain, equals('schema'));
      expect(extracted[0].action, equals('upsert'));
      expect(extracted[1].domain, equals('view'));
      expect(extracted[1].action, equals('set-tree'));
    });

    test(
        '2. sendUserMessage decompõe ontologicamente nos 4 átomos e executa o loop obrigatório de visão',
        () async {
      final messagesEmitted = <List<AcpMessage>>[];
      final sub = controller.messagesStream.listen(messagesEmitted.add);

      final assistantMessage = await controller.sendUserMessage(
        'monte um espaço de escrita com notas ao lado',
      );

      await sub.cancel();

      // 1. Validação do fluxo de mensagens
      expect(controller.messages.length, equals(2));
      expect(controller.messages[0].role, equals(AcpMessageRole.user));
      expect(controller.messages[1].role, equals(AcpMessageRole.assistant));
      expect(assistantMessage, equals(controller.messages[1]));

      // 2. Comprova execução dos 4 átomos no SQLite/GraphRepository
      // Átomo 1: Schema criado
      final docSchema = await repository.getSchema('document_schema');
      expect(docSchema, isNotNull);
      expect(docSchema!.label, equals('Documento'));

      // Átomo 2: Nós criados (Doc principal e Notas)
      final nodes = await repository.queryNodes(schemaId: 'document_schema');
      expect(nodes.length, equals(2));
      final docNode = nodes.firstWhere((n) => n.label == 'Texto Principal');
      final notesNode = nodes.firstWhere((n) => n.label == 'Notas de Apoio');
      expect(docNode.contentMd, contains('# Espaço de Escrita'));

      // Átomo 3: Edges conectando os nós
      final edges = await repository.queryEdges(
          sourceId: docNode.id, targetId: notesNode.id);
      expect(edges.length, equals(1));
      expect(edges.first.relation, equals('references'));

      // Átomo 4: View ativa configurada no repositório
      final activeView = await repository.getActiveView();
      expect(activeView, isNotNull);
      expect(activeView!.name, equals('Espaço de Escrita'));
      expect(activeView.layoutTreeJson, contains('split_root'));

      // 3. Validação INEGOCIÁVEL do Loop Obrigatório de Visão:
      // O assistente executou 5 comandos ontológicos iniciais + 1 comando automático inspect.screenshot
      expect(assistantMessage.toolCalls.length, equals(6));

      final autoVisionCall = assistantMessage.toolCalls.last;
      expect(autoVisionCall.isAutoVision, isTrue);
      expect(autoVisionCall.request.domain, equals('inspect'));
      expect(autoVisionCall.request.action, equals('screenshot'));
      expect(autoVisionCall.request.payload['annotate'], isTrue);

      // Comprova que o screenshot anotado foi gerado no disco
      expect(assistantMessage.screenshotPath, isNotNull);
      final screenshotFile = File(assistantMessage.screenshotPath!);
      expect(screenshotFile.existsSync(), isTrue);

      // Comprova cabeçalho PNG válido RFC 2083
      final pngBytes = await screenshotFile.readAsBytes();
      expect(
        pngBytes.take(8).toList(),
        equals([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      );

      // Limpa arquivo temporário
      screenshotFile.deleteSync();
    });
  });
}
