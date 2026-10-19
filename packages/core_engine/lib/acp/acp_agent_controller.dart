import 'dart:async';
import 'dart:convert';

import 'package:cli_protocol/cli_protocol.dart';
import '../ipc/ipc_command_dispatcher.dart';
import 'acp_models.dart';
import 'system_prompt.dart';

/// Contrato de transporte para geração de turnos de raciocínio do agente.
abstract class AcpTransport {
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  });
}

/// Transporte ontológico padrão do Asterism 2.0.
///
/// Analisa comandos explícitos emitidos pelo usuário ou realiza a decomposição
/// nos 4 átomos fundamentais (schemas, nodes, edges, views) a partir de linguagem natural.
class OntologicalAcpTransport implements AcpTransport {
  @override
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  }) async {
    // 1. Tenta extrair comandos estruturados explícitos
    final explicitCommands =
        OntologicalPromptParser.extractCommands(userPrompt);
    if (explicitCommands.isNotEmpty) {
      return AcpTurnResponse(
        replyText: 'Comandos executados com sucesso.',
        commands: explicitCommands,
      );
    }

    final lower = userPrompt.toLowerCase();

    // 2. Decomposição ontológica para espaços de escrita / anotações
    if (lower.contains('espaço de escrita') ||
        lower.contains('escrita') ||
        lower.contains('notas ao lado') ||
        lower.contains('redação')) {
      const docId = 'doc_writing';
      const notesId = 'notes_support';
      const viewId = 'view_writing_space';

      final layoutTree = {
        'id': 'split_root',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.65,
        'children': [
          {
            'id': 'panel_editor',
            'type': 'rich_buffer',
            'title': 'Documento Principal',
            'props': {'node_id': docId},
          },
          {
            'id': 'panel_notes',
            'type': 'rich_buffer',
            'title': 'Notas & Referências',
            'props': {'node_id': notesId},
          },
        ],
      };

      return AcpTurnResponse(
        replyText:
            'Espaço de trabalho ontológico criado! Estruturei o esquema de documento, os nós de escrita e notas com suas relações, e projetei a visualização dividida em split horizontal com o loop visual executado.',
        commands: [
          // 1. Schema
          const CommandRequest(
            id: 'cmd_sch_1',
            domain: 'schema',
            action: 'upsert',
            payload: {
              'id': 'document_schema',
              'label': 'Documento',
              'fields': {
                'title': {'name': 'title', 'type': 'string'},
                'tags': {'name': 'tags', 'type': 'string'},
              },
            },
          ),
          // 2. Nodes
          const CommandRequest(
            id: 'cmd_node_1',
            domain: 'node',
            action: 'upsert',
            payload: {
              'id': docId,
              'schema_id': 'document_schema',
              'label': 'Texto Principal',
              'content_md':
                  '# Espaço de Escrita\n\nComece a rascunhar suas ideias aqui...',
            },
          ),
          const CommandRequest(
            id: 'cmd_node_2',
            domain: 'node',
            action: 'upsert',
            payload: {
              'id': notesId,
              'schema_id': 'document_schema',
              'label': 'Notas de Apoio',
              'content_md':
                  '# Notas de Apoio\n\n- Referência 1\n- Ideia central',
            },
          ),
          // 3. Edge
          const CommandRequest(
            id: 'cmd_edge_1',
            domain: 'edge',
            action: 'link',
            payload: {
              'from': docId,
              'to': notesId,
              'rel': 'references',
            },
          ),
          // 4. View
          CommandRequest(
            id: 'cmd_view_1',
            domain: 'view',
            action: 'set-tree',
            payload: {
              'id': viewId,
              'name': 'Espaço de Escrita',
              'layout': jsonEncode(layoutTree),
              'layout_tree': jsonEncode(layoutTree),
              'activate': true,
            },
          ),
        ],
      );
    }

    // 3. Decomposição ontológica para personagens / RPG
    if (lower.contains('personagem') || lower.contains('ficha')) {
      final charId = 'char_${DateTime.now().millisecondsSinceEpoch}';
      final notesId = 'bio_${DateTime.now().millisecondsSinceEpoch}';
      final viewId = 'view_char_${DateTime.now().millisecondsSinceEpoch}';

      final layoutTree = {
        'id': 'split_char',
        'type': 'split',
        'direction': 'horizontal',
        'ratio': 0.5,
        'children': [
          {
            'id': 'panel_char_props',
            'type': 'property_inspector',
            'title': 'Ficha do Personagem',
            'props': {'node_id': charId},
          },
          {
            'id': 'panel_char_bio',
            'type': 'rich_buffer',
            'title': 'Biografia & Lore',
            'props': {'node_id': notesId},
          },
        ],
      };

      return AcpTurnResponse(
        replyText:
            'Personagem estruturado ontologicamente! Criei o schema de personagem, os nós de ficha e biografia, e projetei o painel de propriedades ao lado do editor.',
        commands: [
          const CommandRequest(
            id: 'cmd_sch_char',
            domain: 'schema',
            action: 'upsert',
            payload: {
              'id': 'character_schema',
              'label': 'Personagem',
              'fields': {
                'class': {'name': 'class', 'type': 'string'},
                'level': {'name': 'level', 'type': 'number'},
              },
            },
          ),
          CommandRequest(
            id: 'cmd_node_char',
            domain: 'node',
            action: 'upsert',
            payload: {
              'id': charId,
              'schema_id': 'character_schema',
              'label': 'Kael',
              'data': {'class': 'Guerreiro', 'level': 5},
            },
          ),
          CommandRequest(
            id: 'cmd_node_bio',
            domain: 'node',
            action: 'upsert',
            payload: {
              'id': notesId,
              'schema_id': 'character_schema',
              'label': 'Histórico',
              'content_md': '# História de Kael\n\nNascido nas colinas...',
            },
          ),
          CommandRequest(
            id: 'cmd_edge_char',
            domain: 'edge',
            action: 'link',
            payload: {'from': charId, 'to': notesId, 'rel': 'lore'},
          ),
          CommandRequest(
            id: 'cmd_view_char',
            domain: 'view',
            action: 'set-tree',
            payload: {
              'id': viewId,
              'name': 'Ficha de Personagem',
              'layout': jsonEncode(layoutTree),
              'layout_tree': jsonEncode(layoutTree),
              'activate': true,
            },
          ),
        ],
      );
    }

    // Fallback conversacional simples
    return const AcpTurnResponse(
      replyText:
          'Entendido. Para estruturar um novo espaço ou entidade, você pode me pedir para criar documentos, personas, notas ou layouts divididos.',
      commands: [],
    );
  }
}

/// Controlador central do agente ACP no Asterism Core Engine.
///
/// Orquestra a conversação, executa chamadas IPC via [IpcCommandDispatcher]
/// e garante a execução estrita e inegociável do Loop de Visão (`inspect.screenshot`)
/// sempre que houver mutações na árvore de layout (`view.set-tree` ou `view.mount-html`).
class AcpAgentController {
  final IpcCommandDispatcher dispatcher;
  final AcpTransport transport;
  final String systemPrompt;

  final List<AcpMessage> _messages = [];
  final StreamController<List<AcpMessage>> _messagesController =
      StreamController<List<AcpMessage>>.broadcast();

  AcpAgentController({
    required this.dispatcher,
    AcpTransport? transport,
    String? systemPrompt,
  })  : transport = transport ?? OntologicalAcpTransport(),
        systemPrompt = systemPrompt ?? AsterismSystemPrompt.defaultSystemPrompt;

  /// Lista imutável das mensagens do histórico da sessão ativa.
  List<AcpMessage> get messages => List.unmodifiable(_messages);

  /// Stream reativa emitida a cada nova mensagem recebida ou enviada.
  Stream<List<AcpMessage>> get messagesStream => _messagesController.stream;

  /// Envia uma instrução do usuário ao agente e processa a resposta completa.
  Future<AcpMessage> sendUserMessage(String prompt) async {
    final userMsg = AcpMessage(
      id: 'msg_user_${DateTime.now().microsecondsSinceEpoch}',
      role: AcpMessageRole.user,
      content: prompt,
      timestamp: DateTime.now(),
    );

    _messages.add(userMsg);
    _messagesController.add(List.unmodifiable(_messages));

    // 1. Gera o plano de turno via transporte ontológico
    final turnResponse = await transport.generateTurn(
      userPrompt: prompt,
      history: _messages,
      systemPrompt: systemPrompt,
    );

    final executedToolCalls = <AcpToolCallRecord>[];
    bool hasViewMutation = false;

    // 2. Executa sequencialmente os comandos planejados
    for (final cmd in turnResponse.commands) {
      final envelope = await dispatcher.dispatch(cmd);
      executedToolCalls.add(
        AcpToolCallRecord(
          request: cmd,
          envelope: envelope,
          isAutoVision: false,
        ),
      );

      if (cmd.domain == 'view' &&
          (cmd.action == 'set-tree' || cmd.action == 'mount-html')) {
        hasViewMutation = true;
      }
    }

    // 3. REGRA DO LOOP OBRIGATÓRIO DE VISÃO:
    // Sempre que a view for modificada, dispara automaticamente captura anotada
    // antes de responder ao usuário.
    String? screenshotPath;
    final uiWarnings = <String>[];

    final lastCmd =
        turnResponse.commands.isNotEmpty ? turnResponse.commands.last : null;
    final alreadyInspected = lastCmd != null &&
        lastCmd.domain == 'inspect' &&
        lastCmd.action == 'screenshot';

    if (hasViewMutation && !alreadyInspected) {
      final visionCmd = CommandRequest(
        id: 'auto_vision_${DateTime.now().microsecondsSinceEpoch}',
        domain: 'inspect',
        action: 'screenshot',
        payload: {'annotate': true},
      );

      final visionEnvelope = await dispatcher.dispatch(visionCmd);
      executedToolCalls.add(
        AcpToolCallRecord(
          request: visionCmd,
          envelope: visionEnvelope,
          isAutoVision: true,
        ),
      );

      screenshotPath = visionEnvelope.data['screenshot_path'] as String?;
      uiWarnings.addAll(visionEnvelope.uiWarnings);
    }

    final assistantMsg = AcpMessage(
      id: 'msg_assistant_${DateTime.now().microsecondsSinceEpoch}',
      role: AcpMessageRole.assistant,
      content: turnResponse.replyText,
      timestamp: DateTime.now(),
      toolCalls: executedToolCalls,
      screenshotPath: screenshotPath,
      uiWarnings: uiWarnings,
    );

    _messages.add(assistantMsg);
    _messagesController.add(List.unmodifiable(_messages));

    return assistantMsg;
  }

  void dispose() {
    _messagesController.close();
  }
}
