import 'dart:convert';
import 'package:core_engine/core_engine.dart';
import 'package:flutter/foundation.dart';

/// Ponte bidirecional entre o runtime JavaScript da Sandbox HTML e o micro-kernel Asterism.
///
/// Fornece o script de injeção `window.asterism` (`nodes`, `edges`, `view`),
/// despacha mensagens IPC de forma assíncrona e captura erros de runtime JS
/// de forma contida, isolando falhas da interface Flutter hospedeira.
class AsterismJsBridge {
  final IpcCommandDispatcher dispatcher;
  final ValueNotifier<List<String>> jsErrors = ValueNotifier<List<String>>([]);

  AsterismJsBridge({
    required this.dispatcher,
  });

  /// Construtor de conveniência que inicializa a bridge conectada a um [GraphRepository].
  factory AsterismJsBridge.fromRepository(GraphRepository repository) {
    final engine = (repository is SqliteGraphRepository)
        ? repository.engine
        : SqliteEngine.inMemory();

    final events = EventSourcingManager(
      engine: engine,
      repository: repository,
    );

    final dispatcher = IpcCommandDispatcher(
      repository: repository,
      eventSourcing: events,
    );

    return AsterismJsBridge(dispatcher: dispatcher);
  }

  /// Registra um erro de execução do JavaScript no banner observável.
  void reportJsError(String errorMessage) {
    jsErrors.value = [...jsErrors.value, errorMessage];
  }

  /// Limpa os erros registrados.
  void clearErrors() {
    jsErrors.value = const [];
  }

  /// Script injetado na sandbox HTML para expor a API global `window.asterism`.
  static const String injectionScript = '''
(function() {
  if (window.asterism) return;

  var _requestId = 0;
  var _pendingRequests = {};

  function _send(domain, action, payload) {
    return new Promise(function(resolve, reject) {
      var id = 'js_req_' + (++_requestId) + '_' + Date.now();
      _pendingRequests[id] = { resolve: resolve, reject: reject };
      
      var msg = {
        request_id: id,
        domain: domain,
        action: action,
        payload: payload || {}
      };

      if (window.asterismHost && typeof window.asterismHost.postMessage === 'function') {
        window.asterismHost.postMessage(JSON.stringify(msg));
      } else if (window.parent && window.parent !== window) {
        window.parent.postMessage(JSON.stringify(msg), '*');
      } else {
        console.log('[AsterismBridge] Outgoing message:', msg);
      }
    });
  }

  window._asterismReceive = function(responseJson) {
    try {
      var res = typeof responseJson === 'string' ? JSON.parse(responseJson) : responseJson;
      var req = _pendingRequests[res.request_id];
      if (req) {
        delete _pendingRequests[res.request_id];
        if (res.ok) {
          req.resolve(res.data);
        } else {
          req.reject(new Error(res.error || 'Asterism request failed'));
        }
      }
    } catch (e) {
      console.error('[AsterismBridge] Error processing response:', e);
    }
  };

  window.onerror = function(msg, url, line, col, error) {
    var errObj = {
      type: 'js_error',
      message: String(msg) + (line ? ' (linha ' + line + ')' : ''),
      url: String(url),
      line: line,
      col: col
    };
    if (window.asterismHost && typeof window.asterismHost.postMessage === 'function') {
      window.asterismHost.postMessage(JSON.stringify(errObj));
    }
  };

  window.onunhandledrejection = function(event) {
    var errObj = {
      type: 'js_error',
      message: 'Unhandled Promise Rejection: ' + (event.reason ? (event.reason.message || event.reason) : 'Unknown')
    };
    if (window.asterismHost && typeof window.asterismHost.postMessage === 'function') {
      window.asterismHost.postMessage(JSON.stringify(errObj));
    }
  };

  window.asterism = {
    nodes: {
      query: function(filter) { return _send('node', 'query', filter); },
      get: function(id) { return _send('node', 'get', { id: id }); },
      upsert: function(nodeData) { return _send('node', 'upsert', nodeData); },
      patch: function(id, data) { return _send('node', 'patch', { id: id, data: data }); }
    },
    edges: {
      query: function(filter) { return _send('edge', 'query', filter); },
      link: function(from, to, rel, meta) { return _send('edge', 'link', { from: from, to: to, rel: rel, meta: meta }); },
      unlink: function(from, to, rel) { return _send('edge', 'unlink', { from: from, to: to, rel: rel }); }
    },
    view: {
      getActive: function() { return _send('view', 'get-active', {}); },
      setTree: function(layoutTree, options) {
        options = options || {};
        return _send('view', 'set-tree', {
          id: options.id || 'root',
          name: options.name || 'Root View',
          layout_tree: layoutTree,
          activate: options.activate !== false
        });
      }
    }
  };
})();
''';

  /// Processa uma mensagem JSON vinda do runtime JavaScript.
  Future<Map<String, dynamic>> handleJsMessage(String rawMessage) async {
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(rawMessage);
      if (decoded is Map<String, dynamic>) {
        msg = decoded;
      } else if (decoded is Map) {
        msg = decoded.map((k, v) => MapEntry(k.toString(), v));
      } else {
        reportJsError('Invalid JS message structure: must be a JSON object');
        return {'ok': false, 'error': 'Invalid message structure'};
      }
    } catch (e) {
      reportJsError('Malformed JSON from JavaScript: $e');
      return {'ok': false, 'error': 'Malformed JSON: $e'};
    }

    // Tratamento de erros do JS contidos
    if (msg['type'] == 'js_error') {
      final err = msg['message']?.toString() ?? 'Uncaught JavaScript error';
      reportJsError(err);
      return {'type': 'js_error_ack', 'ok': true};
    }

    final requestId = msg['request_id']?.toString() ?? '';
    final domain = msg['domain']?.toString() ?? '';
    final action = msg['action']?.toString() ?? '';
    final rawPayload = msg['payload'];
    final Map<String, dynamic> payload = (rawPayload is Map)
        ? Map<String, dynamic>.from(rawPayload)
        : const <String, dynamic>{};

    final commandRequest = CommandRequest(
      id: requestId,
      domain: domain,
      action: action,
      payload: payload,
    );

    try {
      final envelope = await dispatcher.dispatch(commandRequest);
      return {
        'request_id': requestId,
        'ok': envelope.ok,
        'data': envelope.data,
        if (envelope.error != null) 'error': envelope.error,
        if (envelope.eventId != null) 'event_id': envelope.eventId,
      };
    } catch (e) {
      return {
        'request_id': requestId,
        'ok': false,
        'error': 'Dispatcher error: $e',
      };
    }
  }

  /// Retorna a resposta codificada em JSON para devolver ao runtime JS.
  Future<String> handleJsMessageJson(String rawMessage) async {
    final responseMap = await handleJsMessage(rawMessage);
    return jsonEncode(responseMap);
  }

  /// Monta o documento HTML completo injetando o script da bridge de forma transparente.
  String buildSandboxedHtmlDocument(String userHtml) {
    const scriptTag = '<script>\n$injectionScript\n</script>';
    if (userHtml.contains('</head>')) {
      return userHtml.replaceFirst('</head>', '$scriptTag\n</head>');
    } else if (userHtml.contains('<html>')) {
      return userHtml.replaceFirst(
          '<html>', '<html>\n<head>\n$scriptTag\n</head>');
    } else {
      return '<!DOCTYPE html>\n<html>\n<head>\n$scriptTag\n</head>\n<body>\n$userHtml\n</body>\n</html>';
    }
  }
}
