import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli_protocol/cli_protocol.dart';

import 'acp_agent_controller.dart';
import 'acp_cli_config.dart';
import 'acp_models.dart';
import 'system_prompt.dart';

/// Assinatura de handler HTTP em stream (NDJSON linha por linha) para testes do Ollama.
typedef OllamaStreamHandler = Stream<String> Function(
  Uri uri,
  Map<String, dynamic> requestBody,
);

/// Transporte nativo para o daemon local do Ollama (`/api/chat`) com JSON Schema
/// estruturado (`format`) e leitura assíncrona em streaming NDJSON não-bloqueante.
class OllamaAcpTransport implements AcpTransport {
  final AcpCliConfig config;
  final OntologicalAcpTransport fallbackTransport;
  final void Function(String statusOrChunk)? onStreamProgress;
  final OllamaStreamHandler? streamHandler;

  OllamaAcpTransport({
    required this.config,
    OntologicalAcpTransport? fallbackTransport,
    this.onStreamProgress,
    this.streamHandler,
  }) : fallbackTransport = fallbackTransport ?? OntologicalAcpTransport();

  /// JSON Schema estruturado exigido pelo endpoint `/api/chat` do Ollama.
  static const Map<String, dynamic> structuredOutputFormat = {
    'type': 'object',
    'properties': {
      'reply_text': {'type': 'string'},
      'commands': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'id': {'type': 'string'},
            'domain': {'type': 'string'},
            'action': {'type': 'string'},
            'payload': {'type': 'object'},
          },
          'required': ['domain', 'action', 'payload'],
        },
      },
    },
    'required': ['reply_text', 'commands'],
  };

  @override
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  }) async {
    final trimmedPrompt = userPrompt.trim();
    // Preserva atalhos de barra rápidos caso o usuário invoque skills determinísticas diretas
    if (trimmedPrompt.startsWith('/inspect-vision') ||
        trimmedPrompt.startsWith('/undo') ||
        trimmedPrompt.startsWith('/snapshot') ||
        trimmedPrompt.startsWith('/mount-html') ||
        trimmedPrompt.startsWith('/spatial-map') ||
        trimmedPrompt.startsWith('/graph-lineage') ||
        trimmedPrompt.startsWith('/timeline')) {
      return fallbackTransport.generateTurn(
        userPrompt: userPrompt,
        history: history,
        systemPrompt: systemPrompt,
      );
    }

    final baseEndpoint = config.ollamaEndpoint.trim().isNotEmpty
        ? config.ollamaEndpoint.trim()
        : 'http://127.0.0.1:11434';
    final normalizedBase = baseEndpoint.endsWith('/')
        ? baseEndpoint.substring(0, baseEndpoint.length - 1)
        : baseEndpoint;
    final uri = Uri.parse('$normalizedBase/api/chat');

    final messagesPayload = <Map<String, String>>[
      {
        'role': 'system',
        'content': _buildStructuredSystemPrompt(systemPrompt),
      },
    ];

    final recentHistory =
        history.length > 6 ? history.sublist(history.length - 6) : history;
    for (final msg in recentHistory) {
      if (msg.content == userPrompt && msg == recentHistory.last) continue;
      messagesPayload.add({
        'role': msg.role == AcpMessageRole.user ? 'user' : 'assistant',
        'content': msg.content,
      });
    }
    messagesPayload.add({
      'role': 'user',
      'content': userPrompt,
    });

    final requestBody = <String, dynamic>{
      'model': config.selectedModel.isNotEmpty
          ? config.selectedModel
          : AcpCliPreset.ollamaLocal.defaultModels.first,
      'stream': true,
      'format': structuredOutputFormat,
      'messages': messagesPayload,
    };

    try {
      onStreamProgress?.call('Carregando modelo na VRAM...');

      final contentBuffer = StringBuffer();
      final Stream<String> lineStream = streamHandler != null
          ? streamHandler!(uri, requestBody)
          : _openHttpNdjsonStream(uri, requestBody);

      var receivedFirstChunk = false;
      await for (final line in lineStream) {
        final trimmedLine = line.trim();
        if (trimmedLine.isEmpty) continue;

        try {
          final decodedLine = jsonDecode(trimmedLine);
          if (decodedLine is Map<String, dynamic>) {
            final msgObj = decodedLine['message'];
            String? chunkContent;
            if (msgObj is Map) {
              chunkContent = msgObj['content']?.toString();
            } else if (decodedLine['response'] != null) {
              chunkContent = decodedLine['response']?.toString();
            }

            if (chunkContent != null && chunkContent.isNotEmpty) {
              receivedFirstChunk = true;
              contentBuffer.write(chunkContent);
              onStreamProgress?.call(contentBuffer.toString());
            }
          }
        } catch (_) {
          // Caso a linha já seja conteúdo bruto em testes customizados
          contentBuffer.write(trimmedLine);
          onStreamProgress?.call(contentBuffer.toString());
        }
      }

      if (!receivedFirstChunk && contentBuffer.isEmpty) {
        throw const SocketException('Empty stream from Ollama /api/chat');
      }

      final fullContent = contentBuffer.toString().trim();
      return parseStructuredOrFallbackResponse(fullContent);
    } catch (e) {
      final fallback = await fallbackTransport.generateTurn(
        userPrompt: userPrompt,
        history: history,
        systemPrompt: systemPrompt,
      );
      return AcpTurnResponse(
        replyText:
            '[Ollama (${config.selectedModel}) indisponível em $normalizedBase — Fallback Local Ativado]\n${fallback.replyText}',
        commands: fallback.commands,
      );
    }
  }

  /// Faz parse do JSON estruturado (`reply_text` + `commands`) ou utiliza
  /// `OntologicalPromptParser.extractCommands` como fallback resiliente.
  static AcpTurnResponse parseStructuredOrFallbackResponse(String rawContent) {
    final trimmed = rawContent.trim();
    if (trimmed.isEmpty) {
      return const AcpTurnResponse(
        replyText: 'Resposta vazia recebida do modelo.',
        commands: [],
      );
    }

    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        final replyText = (decoded['reply_text'] as String?)?.trim() ?? '';
        final rawCommands = decoded['commands'];
        final parsedCommands = <CommandRequest>[];

        if (rawCommands is List) {
          for (var i = 0; i < rawCommands.length; i++) {
            final item = rawCommands[i];
            if (item is Map) {
              final mapItem = item.map((k, v) => MapEntry(k.toString(), v));
              final domain = mapItem['domain']?.toString().trim();
              final action = mapItem['action']?.toString().trim();
              if (domain != null &&
                  domain.isNotEmpty &&
                  action != null &&
                  action.isNotEmpty) {
                final rawPayload = mapItem['payload'];
                final payload = rawPayload is Map
                    ? rawPayload.map((k, v) => MapEntry(k.toString(), v))
                    : <String, dynamic>{};
                parsedCommands.add(
                  CommandRequest(
                    id: (mapItem['id'] as String?) ??
                        'cmd_llm_${DateTime.now().microsecondsSinceEpoch}_$i',
                    domain: domain,
                    action: action,
                    payload: payload,
                  ),
                );
              }
            }
          }
        }

        return AcpTurnResponse(
          replyText: replyText.isNotEmpty
              ? replyText
              : 'Comandos estruturados processados com sucesso.',
          commands: parsedCommands,
        );
      }
    } catch (_) {
      // Fallback para extração de blocos markdown ou linhas asterism-cli
    }

    final extracted = OntologicalPromptParser.extractCommands(trimmed);
    return AcpTurnResponse(
      replyText: trimmed,
      commands: extracted,
    );
  }

  Stream<String> _openHttpNdjsonStream(
    Uri uri,
    Map<String, dynamic> requestBody,
  ) async* {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(requestBody));
      final response = await request.close();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Ollama HTTP ${response.statusCode}',
          uri: uri,
        );
      }

      await for (final line
          in response.transform(utf8.decoder).transform(const LineSplitter())) {
        yield line;
      }
    } finally {
      client.close(force: true);
    }
  }

  String _buildStructuredSystemPrompt(String basePrompt) {
    return '''
${basePrompt.trim()}

## Mandatory JSON Output Contract
Respond strictly with a valid JSON object matching the schema:
{
  "reply_text": "Human-friendly explanation in Portuguese",
  "commands": [
    {
      "id": "cmd_1",
      "domain": "schema | node | edge | view | state | inspect",
      "action": "upsert | link | set-tree | mount-html | undo | screenshot",
      "payload": {}
    }
  ]
}
''';
  }
}
