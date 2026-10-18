import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli_protocol/cli_protocol.dart';

/// Exceção lançada quando a comunicação IPC com o servidor falha (arquivo não encontrado, porta recusada ou timeout).
class IpcConnectionException implements Exception {
  final String message;
  const IpcConnectionException(this.message);

  @override
  String toString() => 'IpcConnectionException: $message';
}

/// Cliente IPC para conexão WebSocket com o servidor local do Asterism.
class AsterismIpcClient {
  final Directory runtimeDirectory;

  AsterismIpcClient({Directory? runtimeDirectory})
      : runtimeDirectory =
            runtimeDirectory ?? _resolveDefaultRuntimeDirectory();

  static Directory _resolveDefaultRuntimeDirectory() {
    final envDir = Platform.environment['ASTERISM_RUNTIME_DIR'];
    if (envDir != null && envDir.trim().isNotEmpty) {
      return Directory(envDir.trim());
    }
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && home.trim().isNotEmpty) {
      return Directory('$home${Platform.pathSeparator}.asterism');
    }
    return Directory('.asterism');
  }

  /// Lê e valida o arquivo de descoberta `runtime.json`.
  Future<RuntimeInfo> readRuntimeInfo() async {
    final file =
        File('${runtimeDirectory.path}${Platform.pathSeparator}runtime.json');
    if (!file.existsSync()) {
      throw IpcConnectionException(
        'runtime.json not found in "${runtimeDirectory.path}". Ensure Asterism desktop app is running.',
      );
    }

    try {
      final content = await file.readAsString();
      final jsonMap = jsonDecode(content);
      if (jsonMap is! Map<String, dynamic>) {
        throw const FormatException(
            'runtime.json does not contain a JSON object.');
      }
      return RuntimeInfo.fromJson(jsonMap);
    } catch (e) {
      throw IpcConnectionException('Failed to read or parse runtime.json: $e');
    }
  }

  /// Envia uma [CommandRequest] ao servidor WebSocket IPC e retorna o [CommandEnvelope] de resposta.
  Future<CommandEnvelope> send(
    CommandRequest request, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final runtimeInfo = await readRuntimeInfo();

    final effectiveRequest = request.token == null
        ? CommandRequest(
            id: request.id,
            domain: request.domain,
            action: request.action,
            payload: request.payload,
            token: runtimeInfo.token,
          )
        : request;

    final wsUri = Uri.parse('ws://127.0.0.1:${runtimeInfo.port}/ws');

    WebSocket socket;
    try {
      socket = await WebSocket.connect(wsUri.toString()).timeout(timeout);
    } catch (e) {
      throw IpcConnectionException(
        'Failed to connect to IPC server at $wsUri: $e',
      );
    }

    final completer = Completer<CommandEnvelope>();

    socket.listen(
      (data) {
        if (!completer.isCompleted) {
          try {
            final jsonMap = jsonDecode(data as String) as Map<String, dynamic>;
            completer.complete(CommandEnvelope.fromJson(jsonMap));
          } catch (e) {
            completer.completeError(
              IpcConnectionException(
                  'Invalid response JSON from IPC server: $e'),
            );
          }
        }
      },
      onError: (Object e) {
        if (!completer.isCompleted) {
          completer.completeError(
            IpcConnectionException('WebSocket communication error: $e'),
          );
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.completeError(
            const IpcConnectionException(
                'WebSocket closed before receiving response'),
          );
        }
      },
      cancelOnError: true,
    );

    try {
      socket.add(jsonEncode(effectiveRequest.toJson()));
      final response = await completer.future.timeout(timeout);
      return response;
    } on TimeoutException {
      throw IpcConnectionException(
          'Timed out waiting for response from IPC server ($wsUri).');
    } finally {
      try {
        await socket.close();
      } catch (_) {}
    }
  }
}
