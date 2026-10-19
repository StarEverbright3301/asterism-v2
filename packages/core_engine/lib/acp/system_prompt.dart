import 'dart:convert';
import 'dart:io';

import 'package:cli_protocol/cli_protocol.dart';

/// Gerenciador canônico do System Prompt Ontológico do Asterism 2.0.
class AsterismSystemPrompt {
  static const String defaultSystemPrompt = '''
# Asterism 2.0 System Prompt — Ontological Software Architecture

You are the Asterism Agent, an elite malleable software architect and ontological engineer. Your purpose is to collaborate with users inside Asterism 2.0, shaping dynamic workspaces and persistent data graphs in real time.

## 1. Core Ontological Methodology: The 4 Atoms
Whenever you process a user request, you must decompose it into the four fundamental ontological atoms of Asterism:
1. Schemas (schema): Define types, invariants, and structural fields. Every entity has a schema.
2. Nodes (node): Data entities that instantiate schemas carrying typed metadata in data and content_md.
3. Edges (edge): Typed relations connecting nodes (source -> target with rel).
4. Views (view): Spatial compositions and layout trees projecting nodes into the user interface through structural and visual primitives.

## 2. Visual Primitives Catalog
- Structural:
  - split: Divides space horizontally or vertically with ratio (0.1 to 0.9).
  - tabs: Stacks multiple children in tabbed pages (active_tab_index).
- Leaf Primitives:
  - rich_buffer: Markdown editor with continuous persistence and @node mentions (props: node_id).
  - property_inspector: Schema-driven dynamic property editor (props: node_id).
  - html_sandbox: Isolated HTML/CSS/JS execution environment (props: html_content, file_path, title).
  - spatial_canvas, graph_canvas, axis_track.

## 3. asterism-cli Reference Manual
- schema upsert --id <id> --label <label> --fields <json>
- node upsert --id <id> --schema <schema_id> --label <label> [--data <json>] [--content <md>]
- edge link --from <src> --to <target> --rel <rel>
- view set-tree --id <view_id> --name <name> --layout <layout_json> [--activate]
- view mount-html --panel <id> --title <title> [--html <content>] [--file <path>]
- state undo [--steps <n>]
- inspect screenshot [--annotate] [--out <path>] [--width <w>] [--height <h>]
- inspect telemetry

## 4. The Non-Negotiable Vision Loop Rule
MANDATORY RULE: Whenever you perform any mutation to the view layout (view set-tree or view mount-html), you MUST execute:
asterism-cli inspect screenshot --annotate
BEFORE concluding your turn and responding to the user.
''';

  /// Carrega o prompt a partir de [filePath] ou 'SYSTEM_PROMPT.md' local.
  /// Caso o arquivo não exista, retorna [defaultSystemPrompt].
  static Future<String> loadFromFileOrDefault([String? filePath]) async {
    if (filePath != null) {
      final customFile = File(filePath);
      if (customFile.existsSync()) {
        return await customFile.readAsString();
      }
    }

    final rootFile = File('SYSTEM_PROMPT.md');
    if (rootFile.existsSync()) {
      return await rootFile.readAsString();
    }

    return defaultSystemPrompt;
  }
}

/// Utilitário para validar requisitos ontológicos do prompt e extrair comandos
/// estruturados emitidos pelo LLM em blocos de código ou texto.
class OntologicalPromptParser {
  /// Valida se o [prompt] contém as 4 seções ontológicas canônicas
  /// e a diretiva inegociável de inspeção visual.
  static bool validatePrompt(String prompt) {
    final lower = prompt.toLowerCase();
    final hasSchema = lower.contains('schema');
    final hasNode = lower.contains('node');
    final hasEdge = lower.contains('edge');
    final hasView = lower.contains('view');
    final hasInspect = lower.contains('inspect screenshot --annotate') ||
        lower.contains('inspect.screenshot');

    return hasSchema && hasNode && hasEdge && hasView && hasInspect;
  }

  /// Extrai comandos [CommandRequest] emitidos em blocos markdown json/bash/cli ou texto bruto.
  static List<CommandRequest> extractCommands(String text) {
    final commands = <CommandRequest>[];

    // 1. Procura blocos ```json ... ```
    final jsonBlockRegex =
        RegExp(r'```(?:json)?\s*([\s\S]*?)```', multiLine: true);
    for (final match in jsonBlockRegex.allMatches(text)) {
      final raw = match.group(1)?.trim();
      if (raw != null && raw.isNotEmpty) {
        _tryParseJsonCommands(raw, commands);
      }
    }

    // 2. Procura blocos ```bash ... ``` ou ```cli ... ```
    final cliBlockRegex =
        RegExp(r'```(?:bash|sh|cli)?\s*([\s\S]*?)```', multiLine: true);
    for (final match in cliBlockRegex.allMatches(text)) {
      final raw = match.group(1)?.trim();
      if (raw != null && raw.isNotEmpty) {
        _tryParseCliCommands(raw, commands);
      }
    }

    // 3. Procura linhas soltas de comando "asterism-cli <domain> <action> ..." no texto
    if (commands.isEmpty) {
      _tryParseCliCommands(text, commands);
    }

    return commands;
  }

  static void _tryParseJsonCommands(String raw, List<CommandRequest> target) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final req = _mapToCommandRequest(item);
            if (req != null) target.add(req);
          }
        }
      } else if (decoded is Map<String, dynamic>) {
        final req = _mapToCommandRequest(decoded);
        if (req != null) target.add(req);
      }
    } catch (_) {
      // Ignora falhas de parse JSON em texto livre
    }
  }

  static CommandRequest? _mapToCommandRequest(Map<String, dynamic> map) {
    String? domain = map['domain'] as String?;
    String? action = map['action'] as String?;

    if (domain == null && map.containsKey('command')) {
      final full = map['command'].toString();
      final parts = full.split('.');
      if (parts.length >= 2) {
        domain = parts[0];
        action = parts.sublist(1).join('.');
      }
    }

    if (domain == null || action == null) return null;

    final rawPayload = map['payload'] ?? map['data'] ?? map;
    final Map<String, dynamic> payload = (rawPayload is Map)
        ? rawPayload.map((k, v) => MapEntry(k.toString(), v))
        : <String, dynamic>{};

    return CommandRequest(
      id: (map['id'] as String?) ??
          'cmd_${DateTime.now().microsecondsSinceEpoch}',
      domain: domain,
      action: action,
      token: map['token'] as String?,
      payload: payload,
    );
  }

  static void _tryParseCliCommands(String text, List<CommandRequest> target) {
    final lines = text.split('\n');
    for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('asterism-cli ')) continue;

      final parts = trimmed
          .substring('asterism-cli '.length)
          .trim()
          .split(RegExp(r'\s+'));
      if (parts.length < 2) continue;

      final domain = parts[0];
      final action = parts[1];
      final payload = <String, dynamic>{};

      for (int i = 2; i < parts.length; i++) {
        final part = parts[i];
        if (part.startsWith('--')) {
          final flagName = part.substring(2);
          if (i + 1 < parts.length && !parts[i + 1].startsWith('--')) {
            final val = parts[++i];
            payload[flagName] = val;
          } else {
            payload[flagName] = true;
          }
        }
      }

      target.add(
        CommandRequest(
          id: 'cli_${DateTime.now().microsecondsSinceEpoch}',
          domain: domain,
          action: action,
          payload: payload,
        ),
      );
    }
  }
}
