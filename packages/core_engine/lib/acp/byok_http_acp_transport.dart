import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli_protocol/cli_protocol.dart';

import 'acp_agent_controller.dart';
import 'acp_cli_config.dart';
import 'acp_credentials_store.dart';
import 'acp_models.dart';
import 'acp_tools_catalog.dart';
import 'ollama_acp_transport.dart';

/// Assinatura de handler HTTP injetável para testes unitários de chamadas BYOK.
typedef ByokHttpHandler = Future<String> Function(
  Uri uri,
  Map<String, String> headers,
  Map<String, dynamic> body,
);

/// Transporte HTTP nativo para provedores BYOK (Gemini, OpenAI, Anthropic)
/// utilizando chaves isoladas em [AcpCredentialsStore].
class ByokHttpAcpTransport implements AcpTransport {
  final AcpCliConfig config;
  final AcpCredentialsStore credentialsStore;
  final OntologicalAcpTransport fallbackTransport;
  final ByokHttpHandler? httpHandler;

  ByokHttpAcpTransport({
    required this.config,
    AcpCredentialsStore? credentialsStore,
    OntologicalAcpTransport? fallbackTransport,
    this.httpHandler,
  })  : credentialsStore = credentialsStore ?? AcpCredentialsStore(),
        fallbackTransport = fallbackTransport ?? OntologicalAcpTransport();

  /// Identifica o provedor (`'gemini'`, `'openai'`, `'anthropic'`) a partir do nome do modelo.
  static String inferProviderFromModel(String model) {
    final lower = model.trim().toLowerCase();
    if (lower.contains('claude') || lower.contains('anthropic')) {
      return 'anthropic';
    }
    if (lower.contains('gpt') ||
        lower.startsWith('o1') ||
        lower.startsWith('o3') ||
        lower.contains('openai')) {
      return 'openai';
    }
    return 'gemini';
  }

  @override
  Future<AcpTurnResponse> generateTurn({
    required String userPrompt,
    required List<AcpMessage> history,
    required String systemPrompt,
  }) async {
    final trimmedPrompt = userPrompt.trim();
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

    final model = config.selectedModel.trim().isNotEmpty
        ? config.selectedModel.trim()
        : 'gemini-2.5-flash';
    final provider = inferProviderFromModel(model);
    final apiKey = credentialsStore.resolveEffectiveKey(provider);

    if (apiKey.isEmpty) {
      final fallback = await fallbackTransport.generateTurn(
        userPrompt: userPrompt,
        history: history,
        systemPrompt: systemPrompt,
      );
      return AcpTurnResponse(
        replyText:
            '[Chave BYOK para $provider ausente em credentials.json — Fallback Local Ativado]\n${fallback.replyText}',
        commands: fallback.commands,
      );
    }

    final enrichedSystem = '''
${systemPrompt.trim()}

Respond with a JSON object containing "reply_text" (string) and "commands" (array of {id, domain, action, payload}).
''';

    try {
      if (provider == 'openai') {
        final uri = Uri.parse('https://api.openai.com/v1/chat/completions');
        final headers = <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $apiKey',
        };
        final body = <String, dynamic>{
          'model': model,
          'tools': AcpToolsCatalog.toOpenAiTools(),
          'messages': [
            {'role': 'system', 'content': enrichedSystem},
            {'role': 'user', 'content': userPrompt},
          ],
        };
        final rawResp = await _executePost(uri, headers, body);
        final decoded = jsonDecode(rawResp) as Map<String, dynamic>;
        final choices = decoded['choices'] as List?;
        final firstMsg = choices != null && choices.isNotEmpty
            ? (choices.first as Map)['message'] as Map?
            : null;

        // Suporte formal a Tool Calling nativo da OpenAI
        final rawToolCalls = firstMsg?['tool_calls'] as List?;
        if (rawToolCalls != null && rawToolCalls.isNotEmpty) {
          final commands = <CommandRequest>[];
          for (final tc in rawToolCalls) {
            final fn = (tc as Map)['function'] as Map?;
            if (fn != null) {
              final name = fn['name']?.toString() ?? '';
              Map<String, dynamic> args = const {};
              try {
                args = (jsonDecode(fn['arguments']?.toString() ?? '{}') as Map)
                    .cast<String, dynamic>();
              } catch (_) {}
              commands.add(AcpToolsCatalog.mapToolCallToCommand(name, args,
                  requestId: tc['id']?.toString()));
            }
          }
          final replyText = firstMsg?['content']?.toString();
          return AcpTurnResponse(
            replyText: (replyText != null && replyText.isNotEmpty)
                ? replyText
                : 'Executando ferramentas...',
            commands: commands,
          );
        }

        final content = firstMsg?['content']?.toString() ?? '';
        return OllamaAcpTransport.parseStructuredOrFallbackResponse(content);
      }

      if (provider == 'anthropic') {
        final uri = Uri.parse('https://api.anthropic.com/v1/messages');
        final headers = <String, String>{
          'Content-Type': 'application/json',
          'x-api-key': apiKey,
          'anthropic-version': '2023-06-01',
        };
        final body = <String, dynamic>{
          'model': model,
          'max_tokens': 4096,
          'system': enrichedSystem,
          'tools': AcpToolsCatalog.toAnthropicTools(),
          'messages': [
            {'role': 'user', 'content': userPrompt},
          ],
        };
        final rawResp = await _executePost(uri, headers, body);
        final decoded = jsonDecode(rawResp) as Map<String, dynamic>;
        final contentBlocks = decoded['content'] as List?;

        // Suporte formal a Tool Calling nativo da Anthropic
        final toolUseBlocks = contentBlocks
            ?.where((b) => (b as Map)['type'] == 'tool_use')
            .toList();
        if (toolUseBlocks != null && toolUseBlocks.isNotEmpty) {
          final commands = <CommandRequest>[];
          for (final b in toolUseBlocks) {
            final m = b as Map;
            final name = m['name']?.toString() ?? '';
            final input = (m['input'] as Map?)?.cast<String, dynamic>() ??
                <String, dynamic>{};
            commands.add(AcpToolsCatalog.mapToolCallToCommand(name, input,
                requestId: m['id']?.toString()));
          }
          final textBlocks = contentBlocks
              ?.where((b) => (b as Map)['type'] == 'text')
              .toList();
          final text = (textBlocks != null && textBlocks.isNotEmpty)
              ? (textBlocks.first as Map)['text']?.toString()
              : null;
          return AcpTurnResponse(
            replyText: (text != null && text.isNotEmpty)
                ? text
                : 'Executando ferramentas...',
            commands: commands,
          );
        }

        final textContent = contentBlocks != null && contentBlocks.isNotEmpty
            ? (contentBlocks.first as Map)['text']?.toString() ?? ''
            : '';
        return OllamaAcpTransport.parseStructuredOrFallbackResponse(
          textContent,
        );
      }

      // Default: Google Gemini API
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
      );
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };
      final body = <String, dynamic>{
        'systemInstruction': {
          'parts': [
            {'text': enrichedSystem},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': userPrompt},
            ],
          },
        ],
        'tools': [AcpToolsCatalog.toGeminiTools()],
        'generationConfig': {
          'responseMimeType': 'application/json',
        },
      };
      final rawResp = await _executePost(uri, headers, body);
      final decoded = jsonDecode(rawResp) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List?;
      final firstContent = candidates != null && candidates.isNotEmpty
          ? (candidates.first as Map)['content'] as Map?
          : null;
      final parts = firstContent?['parts'] as List?;

      // Suporte formal a Tool Calling nativo do Google Gemini
      final fnCalls =
          parts?.where((p) => (p as Map).containsKey('functionCall')).toList();
      if (fnCalls != null && fnCalls.isNotEmpty) {
        final commands = <CommandRequest>[];
        for (final p in fnCalls) {
          final fn = (p as Map)['functionCall'] as Map;
          final name = fn['name']?.toString() ?? '';
          final args = (fn['args'] as Map?)?.cast<String, dynamic>() ??
              <String, dynamic>{};
          commands.add(AcpToolsCatalog.mapToolCallToCommand(name, args));
        }
        final textParts =
            parts?.where((p) => (p as Map).containsKey('text')).toList();
        final text = (textParts != null && textParts.isNotEmpty)
            ? (textParts.first as Map)['text']?.toString()
            : null;
        return AcpTurnResponse(
          replyText: (text != null && text.isNotEmpty)
              ? text
              : 'Executando ferramentas...',
          commands: commands,
        );
      }

      final textContent = parts != null && parts.isNotEmpty
          ? (parts.first as Map)['text']?.toString() ?? ''
          : '';
      return OllamaAcpTransport.parseStructuredOrFallbackResponse(textContent);
    } catch (e) {
      final fallback = await fallbackTransport.generateTurn(
        userPrompt: userPrompt,
        history: history,
        systemPrompt: systemPrompt,
      );
      return AcpTurnResponse(
        replyText:
            '[BYOK API ($provider / $model) indisponível — Fallback Local Ativado]\n${fallback.replyText}',
        commands: fallback.commands,
      );
    }
  }

  Future<String> _executePost(
    Uri uri,
    Map<String, String> headers,
    Map<String, dynamic> body,
  ) async {
    if (httpHandler != null) {
      return httpHandler!(uri, headers, body);
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(uri);
      headers.forEach(request.headers.set);
      request.write(jsonEncode(body));
      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'BYOK HTTP ${response.statusCode}: $responseBody',
          uri: uri,
        );
      }
      return responseBody;
    } finally {
      client.close(force: true);
    }
  }
}
