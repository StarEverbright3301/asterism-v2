import 'dart:async';
import 'dart:convert';

import 'package:cli_protocol/cli_protocol.dart';
import '../ipc/ipc_command_dispatcher.dart';
import 'acp_cli_config.dart';
import 'acp_credentials_store.dart';
import 'acp_models.dart';
import 'acp_runtime_scanner.dart';
import 'byok_http_acp_transport.dart';
import 'cli_subprocess_acp_transport.dart';
import 'ollama_acp_transport.dart';
import 'system_prompt.dart';

/// Contrato de transporte para geração de turnos de raciocínio do agente.
abstract class AcpTransport {
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  });
}

/// Interface marcadora para transportes que suportam múltiplos turnos sucessivos
/// de raciocínio e execução iterativa de ferramentas no mesmo ciclo de mensagem.
abstract class MultiTurnAcpTransport implements AcpTransport {}

/// Transporte ontológico padrão do Asterism 2.0.
///
/// Analisa comandos explícitos emitidos pelo usuário, executa skills de barra (`/`)
/// ou realiza a decomposição nos 4 átomos fundamentais (schemas, nodes, edges, views)
/// a partir de linguagem natural.
class OntologicalAcpTransport implements AcpTransport {
  OntologicalAcpTransport();

  @override
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  }) async {
    final trimmed = userPrompt.trim();

    // 0. Execução direta de Skills (/)
    if (trimmed.startsWith('/inspect-vision')) {
      return AcpTurnResponse(
        replyText:
            'Auditoria visual executada via /inspect-vision. Captura anotada e telemetria coletadas.',
        commands: [
          CommandRequest(
            id: 'cmd_skill_vision_${DateTime.now().microsecondsSinceEpoch}',
            domain: 'inspect',
            action: 'screenshot',
            payload: const {'annotate': true},
          ),
        ],
      );
    }

    if (trimmed.startsWith('/undo')) {
      return AcpTurnResponse(
        replyText: 'Última mutação revertida via /undo.',
        commands: [
          CommandRequest(
            id: 'cmd_skill_undo_${DateTime.now().microsecondsSinceEpoch}',
            domain: 'state',
            action: 'undo',
            payload: const {'steps': 1},
          ),
        ],
      );
    }

    if (trimmed.startsWith('/snapshot')) {
      final rest = trimmed.substring('/snapshot'.length).trim();
      final firstLine = rest.split('\n').first.trim();
      final snapName = firstLine.isNotEmpty
          ? firstLine
          : 'snap_${DateTime.now().millisecondsSinceEpoch}';
      return AcpTurnResponse(
        replyText: 'Snapshot "$snapName" registrado com sucesso.',
        commands: [
          CommandRequest(
            id: 'cmd_skill_snap_${DateTime.now().microsecondsSinceEpoch}',
            domain: 'state',
            action: 'snapshot',
            payload: {'name': snapName},
          ),
        ],
      );
    }

    if (trimmed.startsWith('/mount-html')) {
      final rest = trimmed.substring('/mount-html'.length).trim();
      final customTitle =
          rest.isNotEmpty ? rest.split('\n').first.trim() : 'HTML Sandbox';
      return AcpTurnResponse(
        replyText:
            'Widget interativo montado em html_sandbox com ciclo de visão executado.',
        commands: [
          CommandRequest(
            id: 'cmd_skill_html_${DateTime.now().microsecondsSinceEpoch}',
            domain: 'view',
            action: 'mount-html',
            payload: {
              'panel': 'html_panel_skill',
              'title': customTitle,
              'html':
                  '<div style="padding:16px;font-family:sans-serif;"><h3>$customTitle</h3><p>Interactive Asterism HTML Sandbox</p></div>',
            },
          ),
        ],
      );
    }

    if (trimmed.startsWith('/spatial-map') ||
        trimmed.startsWith('/graph-lineage') ||
        trimmed.startsWith('/timeline')) {
      return _buildKyralinDecomposition();
    }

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

    // 2. Decomposição ontológica para espaços de escrita / anotações ou /ontological-build
    if (trimmed.startsWith('/ontological-build') ||
        lower.contains('espaço de escrita') ||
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

    // 4. Decomposição ontológica para o caso de uso "Kyralin" (Mapas + Linhagem de Runas SVG + Cronologia)
    if (lower.contains('kyralin') || lower.contains('runa')) {
      return _buildKyralinDecomposition();
    }

    // Fallback conversacional simples
    return const AcpTurnResponse(
      replyText:
          'Entendido. Para estruturar um novo espaço ou entidade, você pode me pedir para criar documentos, personas, notas ou layouts divididos.',
      commands: [],
    );
  }

  AcpTurnResponse _buildKyralinDecomposition() {
    final layoutTree = {
      'id': 'split_kyralin_root',
      'type': 'split',
      'direction': 'vertical',
      'ratio': 0.65,
      'children': [
        {
          'id': 'split_kyralin_top',
          'type': 'split',
          'direction': 'horizontal',
          'ratio': 0.5,
          'children': [
            {
              'id': 'panel_kyralin_map',
              'type': 'spatial_canvas',
              'title': 'Mapa de Kyralin',
              'props': {
                'node_id': 'map_kyralin',
                'relation': 'map_pin',
              },
            },
            {
              'id': 'panel_kyralin_graph',
              'type': 'graph_canvas',
              'title': 'Linhagem das Runas',
              'props': {
                'root_node_id': 'rune_mother_ignis',
                'relation': 'rune_lineage',
              },
            },
          ],
        },
        {
          'id': 'split_kyralin_bottom',
          'type': 'split',
          'direction': 'horizontal',
          'ratio': 0.65,
          'children': [
            {
              'id': 'panel_kyralin_timeline',
              'type': 'axis_track',
              'title': 'Cronologia de Kyralin',
              'props': {
                'schema_id': 'event_schema',
                'time_property': 'time_point',
                'lane_property': 'lane',
              },
            },
            {
              'id': 'panel_kyralin_inspector',
              'type': 'property_inspector',
              'title': 'Inspeção de Runa',
              'props': {'node_id': 'rune_mother_ignis'},
            },
          ],
        },
      ],
    };

    return AcpTurnResponse(
      replyText:
          'Códice de Kyralin estruturado! Criei os esquemas de runas e eventos, o mapa com o pino da Runa Mãe, a árvore de derivação para as Runas Falsas com glifos vetoriais SVG e a linha do tempo cronológica.',
      commands: [
        // 1. Schemas
        const CommandRequest(
          id: 'cmd_kyr_sch_rune',
          domain: 'schema',
          action: 'upsert',
          payload: {
            'id': 'rune_schema',
            'label': 'Runa de Kyralin',
            'fields': {
              'tier': {'name': 'tier', 'type': 'string', 'required': true},
              'glyph_svg': {'name': 'glyph_svg', 'type': 'svg_path'},
            },
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_sch_event',
          domain: 'schema',
          action: 'upsert',
          payload: {
            'id': 'event_schema',
            'label': 'Evento Histórico de Kyralin',
            'fields': {
              'time_point': {
                'name': 'time_point',
                'type': 'number',
                'required': true,
              },
              'lane': {'name': 'lane', 'type': 'string'},
            },
          },
        ),
        // 2. Nodes: Mapa, Runa Mãe, Runas Falsas e Eventos Temporais
        const CommandRequest(
          id: 'cmd_kyr_node_map',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'map_kyralin',
            'label': 'Arquipélago de Kyralin',
            'data': {
              'svg_path':
                  'M 60 80 L 380 40 L 720 110 L 680 510 L 340 540 L 90 460 Z',
            },
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_node_mother',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'rune_mother_ignis',
            'schema_id': 'rune_schema',
            'label': 'Runa Mãe: Ignis',
            'data': {
              'tier': 'Runa Mãe',
              'glyph_svg': 'M 50 10 L 90 90 L 10 90 Z',
            },
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_node_false_1',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'rune_false_ash',
            'schema_id': 'rune_schema',
            'label': 'Runa Falsa: Cinza',
            'data': {
              'tier': 'Runa Falsa',
              'glyph_svg': 'M 20 20 H 80 V 80 H 20 Z',
            },
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_node_false_2',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'rune_false_ember',
            'schema_id': 'rune_schema',
            'label': 'Runa Falsa: Brasa',
            'data': {
              'tier': 'Runa Falsa',
              'glyph_svg': 'M 50 15 L 85 50 L 50 85 L 15 50 Z',
            },
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_evt_1',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'evt_kyralin_1',
            'schema_id': 'event_schema',
            'label': 'Despertar da Runa Mãe',
            'data': {'time_point': 100, 'lane': 'Era Primordial'},
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_evt_2',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'evt_kyralin_2',
            'schema_id': 'event_schema',
            'label': 'Forja das Runas Falsas',
            'data': {'time_point': 250, 'lane': 'Era da Corrupção'},
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_evt_3',
          domain: 'node',
          action: 'upsert',
          payload: {
            'id': 'evt_kyralin_3',
            'schema_id': 'event_schema',
            'label': 'Colapso do Santuário',
            'data': {'time_point': 400, 'lane': 'Era da Corrupção'},
          },
        ),
        // 3. Edges: Pino no Mapa e Linhagem das Runas
        const CommandRequest(
          id: 'cmd_kyr_edge_pin',
          domain: 'edge',
          action: 'link',
          payload: {
            'from': 'map_kyralin',
            'to': 'rune_mother_ignis',
            'rel': 'map_pin',
            'meta': {'x': 0.5, 'y': 0.3},
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_edge_lin_1',
          domain: 'edge',
          action: 'link',
          payload: {
            'from': 'rune_mother_ignis',
            'to': 'rune_false_ash',
            'rel': 'rune_lineage',
          },
        ),
        const CommandRequest(
          id: 'cmd_kyr_edge_lin_2',
          domain: 'edge',
          action: 'link',
          payload: {
            'from': 'rune_mother_ignis',
            'to': 'rune_false_ember',
            'rel': 'rune_lineage',
          },
        ),
        // 4. View
        CommandRequest(
          id: 'cmd_kyr_view',
          domain: 'view',
          action: 'set-tree',
          payload: {
            'id': 'view_kyralin_codex',
            'name': 'Códice de Kyralin',
            'layout': jsonEncode(layoutTree),
            'layout_tree': jsonEncode(layoutTree),
            'activate': true,
          },
        ),
      ],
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
  final String systemPrompt;
  final AcpTransport? _injectedTransport;
  final AcpCredentialsStore? _credentialsStore;
  final int maxTurns;

  AcpCliConfig _config;
  late AcpTransport _transport;
  AcpRuntimeScanResult? _lastScanResult;
  String? _streamingStatus;

  final List<AcpMessage> _messages = [];
  final StreamController<List<AcpMessage>> _messagesController =
      StreamController<List<AcpMessage>>.broadcast();
  final StreamController<AcpCliConfig> _configController =
      StreamController<AcpCliConfig>.broadcast();
  final StreamController<String?> _streamingStatusController =
      StreamController<String?>.broadcast();

  AcpAgentController({
    required this.dispatcher,
    AcpTransport? transport,
    String? systemPrompt,
    AcpCliConfig? config,
    AcpCredentialsStore? credentialsStore,
    this.maxTurns = 5,
  })  : _injectedTransport = transport,
        _credentialsStore = credentialsStore,
        _config = config ?? const AcpCliConfig.builtin(),
        systemPrompt =
            systemPrompt ?? AsterismSystemPrompt.defaultSystemPrompt {
    _transport = _resolveTransport(_config);
  }

  AcpTransport _resolveTransport(AcpCliConfig cfg) {
    if (_injectedTransport != null) {
      return _injectedTransport!;
    }
    switch (cfg.preset) {
      case AcpCliPreset.ollamaLocal:
        return OllamaAcpTransport(
          config: cfg,
          onStreamProgress: _handleStreamProgress,
        );
      case AcpCliPreset.byokApi:
        return ByokHttpAcpTransport(
          config: cfg,
          credentialsStore: _credentialsStore,
        );
      case AcpCliPreset.geminiCli:
      case AcpCliPreset.claudeCode:
      case AcpCliPreset.codexCli:
      case AcpCliPreset.customCli:
        return CliSubprocessAcpTransport(config: cfg);
      case AcpCliPreset.builtinOntological:
        return OntologicalAcpTransport();
    }
  }

  void _handleStreamProgress(String statusOrChunk) {
    _streamingStatus = statusOrChunk;
    if (!_streamingStatusController.isClosed) {
      _streamingStatusController.add(_streamingStatus);
    }
  }

  /// Transporte atualmente ativo para geração de turnos.
  AcpTransport get transport => _transport;

  /// Configuração atual de ACP CLI / Modelo / Nível de Raciocínio.
  AcpCliConfig get config => _config;

  /// Último resultado de escaneamento de runtimes locais no computador.
  AcpRuntimeScanResult? get lastScanResult => _lastScanResult;

  /// Status ou texto parcial durante o streaming ativo do modelo (ex.: Ollama).
  String? get streamingStatus => _streamingStatus;

  /// Stream reativa emitida quando [streamingStatus] muda.
  Stream<String?> get streamingStatusStream =>
      _streamingStatusController.stream;

  /// Stream reativa emitida sempre que [config] for atualizado.
  Stream<AcpCliConfig> get configStream => _configController.stream;

  /// Escaneia runtimes instalados na máquina (Ollama, CLIs no PATH, chaves BYOK).
  Future<AcpRuntimeScanResult> scanRuntimes({
    AcpRuntimeScanner? scanner,
    Map<String, String>? environment,
  }) async {
    final effectiveScanner = scanner ??
        AcpRuntimeScanner(
          credentialsStore: _credentialsStore,
        );
    final result = await effectiveScanner.scan(
      environment: environment,
      ollamaEndpoint: _config.ollamaEndpoint,
    );
    _lastScanResult = result;
    return result;
  }

  /// Atualiza a configuração ativa do ACP CLI e ajusta o transporte correspondente.
  void updateConfig(AcpCliConfig newConfig) {
    _config = newConfig;
    _transport = _resolveTransport(newConfig);
    if (!_configController.isClosed) {
      _configController.add(_config);
    }
  }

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

    final executedToolCalls = <AcpToolCallRecord>[];
    bool hasViewMutation = false;
    String finalReplyText = '';
    int currentTurn = 0;

    // Loop multi-turn com tool calling iterativo
    while (currentTurn < maxTurns) {
      currentTurn++;

      // 1. Gera o plano do turno
      final turnResponse = await _transport.generateTurn(
        userPrompt: prompt,
        history: _messages,
        systemPrompt: systemPrompt,
      );
      _streamingStatus = null;
      if (!_streamingStatusController.isClosed) {
        _streamingStatusController.add(null);
      }

      finalReplyText = turnResponse.replyText;

      // 2. Executa sequencialmente os comandos deste turno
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

      // Se o turno não gerou comandos ou o transporte não é multi-turn, encerra o loop
      if (turnResponse.commands.isEmpty ||
          _transport is! MultiTurnAcpTransport) {
        break;
      }
    }

    // 3. REGRA DO LOOP OBRIGATÓRIO DE VISÃO:
    // Sempre que a view for modificada, dispara automaticamente captura anotada
    // antes de responder ao usuário.
    String? screenshotPath;
    final uiWarnings = <String>[];

    final lastExecuted =
        executedToolCalls.isNotEmpty ? executedToolCalls.last.request : null;
    final alreadyInspected = lastExecuted != null &&
        lastExecuted.domain == 'inspect' &&
        lastExecuted.action == 'screenshot';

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
    } else if (alreadyInspected && executedToolCalls.isNotEmpty) {
      final lastEnvelope = executedToolCalls.last.envelope;
      screenshotPath = lastEnvelope.data['screenshot_path'] as String?;
      uiWarnings.addAll(lastEnvelope.uiWarnings);
    }

    final assistantMsg = AcpMessage(
      id: 'msg_assistant_${DateTime.now().microsecondsSinceEpoch}',
      role: AcpMessageRole.assistant,
      content: finalReplyText,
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
    _configController.close();
    _streamingStatusController.close();
  }
}
