import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:cli_protocol/cli_protocol.dart';

import 'ipc_client.dart';

/// Executor principal da CLI do Asterism.
///
/// Processa argumentos de linha de comando, lê dados de `--stdin` ou flags,
/// empacota requisições IPC, comunica-se com o servidor local e imprime
/// estritamente [CommandEnvelope] serializado em JSON com códigos de saída POSIX.
class CliRunner {
  static const int exitSuccess = 0;
  static const int exitValidationError = 1;
  static const int exitIpcError = 2;

  final StringSink stdoutSink;
  final Directory? defaultRuntimeDirectory;

  CliRunner({
    StringSink? stdoutSink,
    this.defaultRuntimeDirectory,
  }) : stdoutSink = stdoutSink ?? stdout;

  /// Executa o comando CLI com a lista de argumentos fornecidos.
  Future<int> run(List<String> args, {String? stdinInput}) async {
    if (args.isEmpty) {
      final envelope = CommandEnvelope.failure(
        'Usage: asterism-cli <domain> <action> [flags]\n'
        'Domains: schema, node, edge, view, state, inspect',
        command: 'cli.help',
      );
      stdoutSink.writeln(jsonEncode(envelope.toJson()));
      return exitValidationError;
    }

    final domain = args[0];
    if (args.length < 2 || args[1].startsWith('-')) {
      final envelope = CommandEnvelope.failure(
        'Missing action for domain "$domain".',
        command: domain,
      );
      stdoutSink.writeln(jsonEncode(envelope.toJson()));
      return exitValidationError;
    }

    final action = args[1];
    final commandName = '$domain.$action';
    final flagsArgs = args.sublist(2);

    final parser = _buildArgParser();
    ArgResults results;
    try {
      results = parser.parse(flagsArgs);
    } on ArgParserException catch (e) {
      final envelope = CommandEnvelope.failure(
        'Argument parsing error: ${e.message}',
        command: commandName,
      );
      stdoutSink.writeln(jsonEncode(envelope.toJson()));
      return exitValidationError;
    }

    final payload = <String, dynamic>{};

    // 1. Processa --json se presente
    if (results.wasParsed('json')) {
      final rawJson = results['json'] as String;
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) {
          payload.addAll(decoded);
        } else if (decoded is Map) {
          payload.addAll(decoded.map((k, v) => MapEntry(k.toString(), v)));
        } else {
          final envelope = CommandEnvelope.failure(
            'Invalid --json payload: must be a JSON object.',
            command: commandName,
          );
          stdoutSink.writeln(jsonEncode(envelope.toJson()));
          return exitValidationError;
        }
      } catch (e) {
        final envelope = CommandEnvelope.failure(
          'Failed to decode --json payload: $e',
          command: commandName,
        );
        stdoutSink.writeln(jsonEncode(envelope.toJson()));
        return exitValidationError;
      }
    }

    // 2. Processa --stdin se presente
    if (results.wasParsed('stdin') && (results['stdin'] as bool)) {
      String rawInput;
      try {
        rawInput = await _readStdinContent(stdinInput);
      } catch (e) {
        final envelope = CommandEnvelope.failure(
          'Failed to read stdin: $e',
          command: commandName,
        );
        stdoutSink.writeln(jsonEncode(envelope.toJson()));
        return exitValidationError;
      }

      final trimmed = rawInput.trim();
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map<String, dynamic>) {
            payload.addAll(decoded);
          } else if (decoded is Map) {
            payload.addAll(decoded.map((k, v) => MapEntry(k.toString(), v)));
          }
        } catch (_) {
          // Se falhar o parse de JSON, trata como texto puro
          payload['content'] = rawInput;
          payload['content_md'] = rawInput;
          if (domain == 'view' && action == 'mount-html') {
            payload['html'] = rawInput;
            payload['html_content'] = rawInput;
          }
        }
      } else {
        payload['content'] = rawInput;
        payload['content_md'] = rawInput;
        if (domain == 'view' && action == 'mount-html') {
          payload['html'] = rawInput;
          payload['html_content'] = rawInput;
        }
      }
    }

    // 3. Mescla flags individuais de conveniência
    try {
      _applyConvenienceFlags(results, payload);
    } catch (e) {
      final envelope = CommandEnvelope.failure(
        'Flag formatting error: $e',
        command: commandName,
      );
      stdoutSink.writeln(jsonEncode(envelope.toJson()));
      return exitValidationError;
    }

    // 4. Resolve o runtimeDirectory
    Directory? runtimeDir;
    if (results.wasParsed('runtime-dir')) {
      runtimeDir = Directory(results['runtime-dir'] as String);
    } else {
      runtimeDir = defaultRuntimeDirectory;
    }

    final client = AsterismIpcClient(runtimeDirectory: runtimeDir);
    final request = CommandRequest(
      id: 'cli_${DateTime.now().microsecondsSinceEpoch}',
      domain: domain,
      action: action,
      payload: payload,
    );

    try {
      final envelope = await client.send(request);
      stdoutSink.writeln(jsonEncode(envelope.toJson()));
      return envelope.ok ? exitSuccess : exitValidationError;
    } on IpcConnectionException catch (e) {
      final envelope = CommandEnvelope.failure(
        e.message,
        command: commandName,
      );
      stdoutSink.writeln(jsonEncode(envelope.toJson()));
      return exitIpcError;
    } catch (e) {
      final envelope = CommandEnvelope.failure(
        e.toString(),
        command: commandName,
      );
      stdoutSink.writeln(jsonEncode(envelope.toJson()));
      return exitValidationError;
    }
  }

  ArgParser _buildArgParser() {
    return ArgParser()
      ..addOption('runtime-dir', abbr: 'r', help: 'Path to runtime directory')
      ..addFlag('stdin', negatable: false, help: 'Read payload from stdin')
      ..addOption('json', help: 'Inline JSON payload string')
      ..addOption('id', help: 'Entity ID')
      ..addOption('schema', help: 'Schema ID')
      ..addOption('label', help: 'Entity label')
      ..addOption('name', help: 'Entity name')
      ..addOption('tags', help: 'Comma-separated tags')
      ..addOption('data', help: 'Node data JSON')
      ..addOption('fields', help: 'Schema fields JSON')
      ..addOption('content', help: 'Node content markdown')
      ..addOption('mode', help: 'Write mode (overwrite|append)')
      ..addOption('from', help: 'Edge source ID')
      ..addOption('to', help: 'Edge target ID')
      ..addOption('rel', help: 'Edge relation')
      ..addOption('meta', help: 'Edge metadata JSON')
      ..addOption('tag', help: 'Query tag')
      ..addOption('search', help: 'Query search text')
      ..addFlag('include-edges',
          negatable: false, help: 'Include connected edges')
      ..addOption('steps', help: 'Undo steps count')
      ..addOption('limit', help: 'History query limit')
      ..addOption('token', help: 'Custom authorization token')
      ..addOption('panel', help: 'Panel ID for view mount-html')
      ..addOption('title', help: 'Panel title for view mount-html')
      ..addOption('html', help: 'Inline HTML content')
      ..addOption('file', help: 'Path to local HTML file')
      ..addOption('view-id', help: 'Target View ID')
      ..addFlag('annotate',
          negatable: false, help: 'Annotate visual inspection screenshot')
      ..addOption('out', help: 'Output path for screenshot image')
      ..addOption('width', help: 'Target viewport width')
      ..addOption('height', help: 'Target viewport height');
  }

  void _applyConvenienceFlags(
      ArgResults results, Map<String, dynamic> payload) {
    if (results.wasParsed('id')) payload['id'] = results['id'];
    if (results.wasParsed('schema')) payload['schema_id'] = results['schema'];
    if (results.wasParsed('label')) payload['label'] = results['label'];
    if (results.wasParsed('name')) payload['name'] = results['name'];
    if (results.wasParsed('tags')) {
      final raw = results['tags'] as String;
      payload['tags'] = raw.split(',').map((s) => s.trim()).toList();
    }
    if (results.wasParsed('data')) {
      final raw = results['data'] as String;
      final decoded = jsonDecode(raw);
      payload['data'] = decoded is Map<String, dynamic>
          ? decoded
          : (decoded as Map).map((k, v) => MapEntry(k.toString(), v));
    }
    if (results.wasParsed('fields')) {
      final raw = results['fields'] as String;
      final decoded = jsonDecode(raw);
      payload['fields'] = decoded is Map<String, dynamic>
          ? decoded
          : (decoded as Map).map((k, v) => MapEntry(k.toString(), v));
    }
    if (results.wasParsed('content')) {
      payload['content'] = results['content'];
      payload['content_md'] = results['content'];
    }
    if (results.wasParsed('mode')) payload['mode'] = results['mode'];
    if (results.wasParsed('from')) payload['from'] = results['from'];
    if (results.wasParsed('to')) payload['to'] = results['to'];
    if (results.wasParsed('rel')) payload['rel'] = results['rel'];
    if (results.wasParsed('meta')) {
      final raw = results['meta'] as String;
      final decoded = jsonDecode(raw);
      payload['meta'] = decoded is Map<String, dynamic>
          ? decoded
          : (decoded as Map).map((k, v) => MapEntry(k.toString(), v));
    }
    if (results.wasParsed('tag')) payload['tag'] = results['tag'];
    if (results.wasParsed('search')) payload['search'] = results['search'];
    if (results.wasParsed('include-edges') &&
        (results['include-edges'] as bool)) {
      payload['include_edges'] = true;
    }
    if (results.wasParsed('steps')) {
      payload['steps'] = int.parse(results['steps'] as String);
    }
    if (results.wasParsed('limit')) {
      payload['limit'] = int.parse(results['limit'] as String);
    }
    if (results.wasParsed('panel')) {
      payload['panel'] = results['panel'];
      payload['panel_id'] = results['panel'];
    }
    if (results.wasParsed('title')) payload['title'] = results['title'];
    if (results.wasParsed('html')) {
      payload['html'] = results['html'];
      payload['html_content'] = results['html'];
    }
    if (results.wasParsed('file')) {
      payload['file'] = results['file'];
      payload['file_path'] = results['file'];
    }
    if (results.wasParsed('view-id')) payload['view_id'] = results['view-id'];
    if (results.wasParsed('annotate') && (results['annotate'] as bool)) {
      payload['annotate'] = true;
    }
    if (results.wasParsed('out')) {
      payload['out'] = results['out'];
      payload['output_path'] = results['out'];
    }
    if (results.wasParsed('width')) {
      payload['width'] = double.tryParse(results['width'] as String);
    }
    if (results.wasParsed('height')) {
      payload['height'] = double.tryParse(results['height'] as String);
    }
  }

  Future<String> _readStdinContent(String? stdinInput) async {
    if (stdinInput != null) {
      return stdinInput;
    }
    return await systemEncoding.decodeStream(stdin);
  }
}
