import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

/// Transporte simulado que emite múltiplos turnos com tool calls sequenciais
class MockMultiTurnTransport implements MultiTurnAcpTransport {
  int callCount = 0;
  final List<List<AcpToolCall>> stepToolCalls;
  final String finalReply;

  MockMultiTurnTransport({
    required this.stepToolCalls,
    this.finalReply = 'Fluxo multi-turn concluído com sucesso.',
  });

  @override
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  }) async {
    if (callCount < stepToolCalls.length) {
      final toolsForThisTurn = stepToolCalls[callCount];
      callCount++;
      return AcpTurnResponse(
        replyText: 'Executando passo $callCount...',
        commands: toolsForThisTurn
            .map((t) =>
                AcpToolsCatalog.mapToolCallToCommand(t.name, t.arguments))
            .toList(),
      );
    }

    callCount++;
    return AcpTurnResponse(
      replyText: finalReply,
      commands: const [],
    );
  }
}

class AcpToolCall {
  final String name;
  final Map<String, dynamic> arguments;

  AcpToolCall({required this.name, required this.arguments});
}

void main() {
  group('AcpToolsCatalog & Multi-Turn Agêntico', () {
    test(
        'AcpToolsCatalog define schemas nos 5 domínios fundamentais e converte formatos de provedores',
        () {
      const tools = AcpToolsCatalog.toolsDefinitions;
      expect(tools, isNotEmpty);

      final toolNames = tools.map((t) => t['name']).toSet();
      expect(
          toolNames,
          containsAll([
            'schema_upsert',
            'node_upsert',
            'node_patch',
            'node_query',
            'edge_link',
            'edge_unlink',
            'view_set_tree',
            'state_undo',
          ]));

      // Conversão OpenAI
      final openAiTools = AcpToolsCatalog.toOpenAiTools();
      expect(openAiTools.first['type'], equals('function'));
      expect(openAiTools.first['function'], isNotNull);

      // Conversão Gemini
      final geminiTools = AcpToolsCatalog.toGeminiTools();
      expect(geminiTools['functionDeclarations'], isA<List<dynamic>>());

      // Conversão Anthropic
      final anthropicTools = AcpToolsCatalog.toAnthropicTools();
      expect(anthropicTools.first['input_schema'], isNotNull);

      // Mapeamento para CommandRequest
      final cmd = AcpToolsCatalog.mapToolCallToCommand('node_upsert', {
        'id': 'char_arthur',
        'label': 'Arthur Pendragon',
        'data': {'title': 'Rei de Camelot'},
      });
      expect(cmd.domain, equals('node'));
      expect(cmd.action, equals('upsert'));
      expect(cmd.payload['id'], equals('char_arthur'));
      expect(cmd.payload['label'], equals('Arthur Pendragon'));
    });

    test(
        'AcpAgentController executa loop multi-turn real com tool calling resolvendo criação e consulta no SQLite',
        () async {
      final engine = SqliteEngine.inMemory();
      final repo = SqliteGraphRepository(engine);
      final events = EventSourcingManager(engine: engine, repository: repo);
      final dispatcher =
          IpcCommandDispatcher(repository: repo, eventSourcing: events);

      final multiTurnTransport = MockMultiTurnTransport(
        stepToolCalls: [
          // Turno 1: Insere o nó
          [
            AcpToolCall(
              name: 'node_upsert',
              arguments: {
                'id': 'node_multi_turn_1',
                'label': 'Runa de Fogo Antiga',
                'content_md': 'Encontrada no cume da montanha.',
              },
            ),
          ],
          // Turno 2: Conecta a uma segunda entidade
          [
            AcpToolCall(
              name: 'node_upsert',
              arguments: {
                'id': 'node_multi_turn_2',
                'label': 'Montanha Sagrada',
                'content_md': 'Local do santuário elemental.',
              },
            ),
            AcpToolCall(
              name: 'edge_link',
              arguments: {
                'from': 'node_multi_turn_2',
                'to': 'node_multi_turn_1',
                'rel': 'contains_rune',
              },
            ),
          ],
        ],
        finalReply:
            'Criei a Runa de Fogo Antiga e a conectei à Montanha Sagrada com sucesso.',
      );

      final controller = AcpAgentController(
        dispatcher: dispatcher,
        transport: multiTurnTransport,
        maxTurns: 5,
      );

      final assistantMessage = await controller.sendUserMessage(
        'Forje a runa elemental de fogo e situe na montanha sagrada',
      );

      // Verifica resposta final formulada
      expect(
          assistantMessage.content,
          equals(
              'Criei a Runa de Fogo Antiga e a conectei à Montanha Sagrada com sucesso.'));
      // Verifica que todas as tool calls de todos os turnos foram registradas factualmente
      expect(assistantMessage.toolCalls.length, equals(3));

      // Verifica persistência factual no SQLite
      final runeNode = await repo.getNode('node_multi_turn_1');
      expect(runeNode, isNotNull);
      expect(runeNode!.label, equals('Runa de Fogo Antiga'));

      final mountainNode = await repo.getNode('node_multi_turn_2');
      expect(mountainNode, isNotNull);

      final edges = await repo.queryEdges(sourceId: 'node_multi_turn_2');
      expect(edges, hasLength(1));
      expect(edges.first.targetId, equals('node_multi_turn_1'));
      expect(edges.first.relation, equals('contains_rune'));
    });
  });
}
