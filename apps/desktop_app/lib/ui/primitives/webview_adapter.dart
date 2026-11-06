import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_windows/webview_windows.dart';

import 'html_sandbox_bridge.dart';

/// Interface unificada do adaptador de WebView para a sandbox Asterism.
/// Permite execução real com Edge WebView2 no Windows e fallback headless em testes/outras plataformas.
abstract class AsterismWebviewAdapter {
  bool get isReady;
  Stream<String> get onWebMessage;

  Future<void> initialize();
  Future<void> loadHtml(String rawHtml);
  Future<void> executeScript(String script);
  Widget buildWidget(BuildContext context, {required String panelId});
  void dispose();

  /// Fábrica que seleciona o adaptador correto baseado na plataforma e ambiente de execução.
  static AsterismWebviewAdapter create({bool forceHeadless = false}) {
    if (forceHeadless ||
        kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return HeadlessWebviewAdapter();
    }
    return WindowsWebviewAdapter();
  }
}

/// Implementação real do Edge WebView2 para ambiente Desktop Windows.
class WindowsWebviewAdapter implements AsterismWebviewAdapter {
  final WebviewController _controller = WebviewController();
  final StreamController<String> _messageController =
      StreamController<String>.broadcast();
  StreamSubscription? _webMessageSub;
  bool _isReady = false;

  @override
  bool get isReady => _isReady;

  @override
  Stream<String> get onWebMessage => _messageController.stream;

  @override
  Future<void> initialize() async {
    await _controller.initialize();
    await _controller.setBackgroundColor(Colors.transparent);

    _webMessageSub = _controller.webMessage.listen((dynamic msg) {
      if (msg != null) {
        _messageController.add(msg.toString());
      }
    });

    // Injeta a ponte bidirecional window.asterism
    await _controller.executeScript(AsterismJsBridge.injectionScript);
    _isReady = true;
  }

  @override
  Future<void> loadHtml(String rawHtml) async {
    final sandboxed = _buildSandboxedHtml(rawHtml);
    await _controller.loadStringContent(sandboxed);
  }

  @override
  Future<void> executeScript(String script) async {
    await _controller.executeScript(script);
  }

  @override
  Widget buildWidget(BuildContext context, {required String panelId}) {
    return Container(
      key: Key('html_sandbox_webview_host_$panelId'),
      child: Webview(_controller),
    );
  }

  @override
  void dispose() {
    _webMessageSub?.cancel();
    _messageController.close();
    _controller.dispose();
  }

  String _buildSandboxedHtml(String userHtml) {
    const scriptTag =
        '<script>\n${AsterismJsBridge.injectionScript}\n</script>';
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

/// Implementação Headless do WebView para testes determinísticos de widget e fallback sem GPU.
class HeadlessWebviewAdapter implements AsterismWebviewAdapter {
  final StreamController<String> _messageController =
      StreamController<String>.broadcast();
  final List<String> executedScripts = [];
  String _currentHtml = '';
  bool _isReady = false;

  @override
  bool get isReady => _isReady;

  @override
  Stream<String> get onWebMessage => _messageController.stream;

  @override
  Future<void> initialize() async {
    _isReady = true;
  }

  @override
  Future<void> loadHtml(String rawHtml) async {
    _currentHtml = rawHtml;
  }

  @override
  Future<void> executeScript(String script) async {
    executedScripts.add(script);
  }

  /// Permite injetar uma mensagem simulada vinda do JavaScript no ambiente de testes.
  void simulateWebMessage(String message) {
    _messageController.add(message);
  }

  @override
  Widget buildWidget(BuildContext context, {required String panelId}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2937);

    return Container(
      key: Key('html_sandbox_webview_host_$panelId'),
      padding: const EdgeInsets.all(12.0),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.security,
                  size: 14.0,
                  color: Color(0xFF10B981),
                ),
                const SizedBox(width: 6.0),
                Text(
                  'Edge WebView2 • Bridge Ativa (window.asterism)',
                  style: TextStyle(
                    fontSize: 11.0,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? const Color(0xFF9CA3AF)
                        : const Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12.0),
            Text(
              _currentHtml.isEmpty
                  ? '<div>Sandbox HTML Vazio</div>'
                  : _currentHtml,
              style: TextStyle(
                fontSize: 12.0,
                fontFamily: 'monospace',
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _messageController.close();
  }
}
