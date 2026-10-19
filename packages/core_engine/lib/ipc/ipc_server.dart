import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cli_protocol/cli_protocol.dart';
import '../events/event_sourcing_manager.dart';
import '../repositories/graph_repository.dart';
import '../vision/visual_inspector_service.dart';
import 'ipc_command_dispatcher.dart';

/// Servidor IPC WebSocket local embutido para comunicação cliente/agente no Asterism.
class IpcServer {
  final HttpServer _httpServer;
  final IpcCommandDispatcher dispatcher;
  final RuntimeInfo runtimeInfo;
  final File runtimeFile;
  final List<WebSocket> _activeSockets = [];

  IpcServer._({
    required HttpServer httpServer,
    required this.dispatcher,
    required this.runtimeInfo,
    required this.runtimeFile,
  }) : _httpServer = httpServer {
    _startListening();
  }

  int get port => runtimeInfo.port;
  String get token => runtimeInfo.token;
  Uri get wsUri => Uri.parse('ws://127.0.0.1:$port/ws');

  /// Inicia o servidor WebSocket local em 127.0.0.1:[preferredPort] (default 49152).
  /// Caso a porta preferencial esteja em uso (SocketException), faz fallback automático para porta efêmera (0).
  /// Se [token] não for fornecido, gera um token criptográfico hex de 64 caracteres (32 bytes Random.secure).
  /// Grava o RuntimeInfo em [runtimeDirectory]/runtime.json (default ~/.asterism/runtime.json).
  static Future<IpcServer> bind({
    required GraphRepository repository,
    required EventSourcingManager eventSourcing,
    int preferredPort = 49152,
    String? token,
    Directory? runtimeDirectory,
    VisualInspectorService? visualInspector,
  }) async {
    final effectiveToken = token ?? _generateSecureToken();

    HttpServer server;
    try {
      server =
          await HttpServer.bind(InternetAddress.loopbackIPv4, preferredPort);
    } on SocketException {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }

    final targetDir = runtimeDirectory ?? _resolveDefaultRuntimeDirectory();
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }

    final runtimeFile =
        File('${targetDir.path}${Platform.pathSeparator}runtime.json');
    final runtimeInfo = RuntimeInfo(
      port: server.port,
      token: effectiveToken,
      pid: pid,
      startedAt: DateTime.now().millisecondsSinceEpoch,
    );

    runtimeFile.writeAsStringSync(jsonEncode(runtimeInfo.toJson()));

    final dispatcher = IpcCommandDispatcher(
      repository: repository,
      eventSourcing: eventSourcing,
      expectedToken: effectiveToken,
      visualInspector: visualInspector,
    );

    return IpcServer._(
      httpServer: server,
      dispatcher: dispatcher,
      runtimeInfo: runtimeInfo,
      runtimeFile: runtimeFile,
    );
  }

  static String _generateSecureToken() {
    final random = Random.secure();
    final values = List<int>.generate(32, (_) => random.nextInt(256));
    return values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static Directory _resolveDefaultRuntimeDirectory() {
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && home.isNotEmpty) {
      return Directory('$home${Platform.pathSeparator}.asterism');
    }
    return Directory('.asterism');
  }

  void _startListening() {
    _httpServer.listen((HttpRequest request) async {
      if (request.uri.path == '/health') {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'ok': true, 'port': port}));
        await request.response.close();
        return;
      }

      if (WebSocketTransformer.isUpgradeRequest(request)) {
        try {
          final socket = await WebSocketTransformer.upgrade(request);
          _activeSockets.add(socket);

          socket.listen(
            (data) async {
              await _handleWebSocketMessage(socket, data);
            },
            onDone: () {
              _activeSockets.remove(socket);
            },
            onError: (_) {
              _activeSockets.remove(socket);
            },
            cancelOnError: false,
          );
        } catch (_) {
          request.response.statusCode = HttpStatus.badRequest;
          await request.response.close();
        }
      } else {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      }
    });
  }

  Future<void> _handleWebSocketMessage(
      WebSocket socket, dynamic rawData) async {
    if (rawData is! String) {
      socket.add(jsonEncode(
        CommandEnvelope.failure('Binary data not supported').toJson(),
      ));
      return;
    }

    Map<String, dynamic> jsonMap;
    try {
      final decoded = jsonDecode(rawData);
      if (decoded is! Map) {
        socket.add(jsonEncode(
          CommandEnvelope.failure(
                  'Invalid JSON request: payload must be a JSON object')
              .toJson(),
        ));
        return;
      }
      jsonMap = decoded.map((k, v) => MapEntry(k.toString(), v));
    } catch (e) {
      socket.add(jsonEncode(
        CommandEnvelope.failure('Invalid JSON request: $e').toJson(),
      ));
      return;
    }

    try {
      final request = CommandRequest.fromJson(jsonMap);
      final responseEnvelope = await dispatcher.dispatch(request);
      socket.add(jsonEncode(responseEnvelope.toJson()));
    } catch (e) {
      socket.add(jsonEncode(
        CommandEnvelope.failure('Error processing command: $e').toJson(),
      ));
    }
  }

  /// Encerra conexões ativas, fecha o HttpServer e remove o arquivo runtime.json se existir.
  Future<void> close() async {
    for (final socket in _activeSockets.toList()) {
      try {
        await socket.close();
      } catch (_) {}
    }
    _activeSockets.clear();

    await _httpServer.close(force: true);

    if (runtimeFile.existsSync()) {
      try {
        runtimeFile.deleteSync();
      } catch (_) {}
    }
  }
}
