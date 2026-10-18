import 'dart:async';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'html_sandbox_bridge.dart';

/// Primitiva de Sandbox HTML com ponte bidirecional JavaScript (window.asterism)
/// e isolamento rigoroso de erros de execução.
class HtmlSandboxPrimitive extends StatefulWidget {
  final String panelId;
  final String? title;
  final String? htmlContent;
  final String? filePath;
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;
  final AsterismJsBridge? bridge;

  const HtmlSandboxPrimitive({
    super.key,
    required this.panelId,
    this.title,
    this.htmlContent,
    this.filePath,
    this.repository,
    this.dispatcher,
    this.bridge,
  });

  @override
  State<HtmlSandboxPrimitive> createState() => _HtmlSandboxPrimitiveState();
}

class _HtmlSandboxPrimitiveState extends State<HtmlSandboxPrimitive> {
  late AsterismJsBridge _bridge;
  String _resolvedHtml = '';
  StreamSubscription<List<NodeEntity>>? _nodesSubscription;

  @override
  void initState() {
    super.initState();
    _initBridge();
    _loadHtml();
    _listenToGraph();
  }

  @override
  void didUpdateWidget(covariant HtmlSandboxPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bridge != oldWidget.bridge ||
        widget.dispatcher != oldWidget.dispatcher ||
        widget.repository != oldWidget.repository) {
      _initBridge();
    }
    if (widget.htmlContent != oldWidget.htmlContent ||
        widget.filePath != oldWidget.filePath) {
      _loadHtml();
    }
  }

  @override
  void dispose() {
    _nodesSubscription?.cancel();
    super.dispose();
  }

  void _initBridge() {
    if (widget.bridge != null) {
      _bridge = widget.bridge!;
    } else if (widget.dispatcher != null) {
      _bridge = AsterismJsBridge(dispatcher: widget.dispatcher!);
    } else if (widget.repository != null) {
      _bridge = AsterismJsBridge.fromRepository(widget.repository!);
    } else {
      final inMemoryEngine = SqliteEngine.inMemory();
      final inMemoryRepo = SqliteGraphRepository(inMemoryEngine);
      _bridge = AsterismJsBridge.fromRepository(inMemoryRepo);
    }
  }

  void _loadHtml() {
    if (widget.htmlContent != null && widget.htmlContent!.isNotEmpty) {
      _resolvedHtml = widget.htmlContent!;
      return;
    }

    if (widget.filePath != null) {
      try {
        final file = File(widget.filePath!);
        if (file.existsSync()) {
          _resolvedHtml = file.readAsStringSync();
          return;
        }
      } catch (e) {
        _bridge.reportJsError('Erro ao ler arquivo HTML local: $e');
      }
    }

    _resolvedHtml = '<div>Sandbox HTML Vazio</div>';
  }

  void _listenToGraph() {
    final repo = widget.repository;
    if (repo == null) return;

    _nodesSubscription = repo.watchNodes().listen((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  AsterismJsBridge get bridge => _bridge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF14171D) : const Color(0xFFFFFFFF);
    final headerBgColor =
        isDark ? const Color(0xFF1A1E26) : const Color(0xFFF3F4F6);
    final borderColor =
        isDark ? const Color(0xFF282D37) : const Color(0xFFE5E7EB);
    final textColor =
        isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2937);

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cabeçalho da Sandbox
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
            decoration: BoxDecoration(
              color: headerBgColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(5.0)),
              border: Border(
                bottom: BorderSide(color: borderColor, width: 1.0),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.html,
                  size: 18.0,
                  color: Color(0xFF2E5BFF),
                ),
                const SizedBox(width: 8.0),
                Expanded(
                  child: Text(
                    widget.title ?? 'HTML Sandbox (${widget.panelId})',
                    style: TextStyle(
                      fontSize: 12.0,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6.0, vertical: 2.0),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F1115)
                        : const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: const Text(
                    'window.asterism',
                    style: TextStyle(
                      fontSize: 10.0,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Banner de Erros JS Isolado
          ValueListenableBuilder<List<String>>(
            valueListenable: _bridge.jsErrors,
            builder: (context, errors, _) {
              if (errors.isEmpty) return const SizedBox.shrink();

              return Container(
                key: Key('html_sandbox_error_banner_${widget.panelId}'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                decoration: const BoxDecoration(
                  color: Color(0xFF7F1D1D),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFF991B1B), width: 1.0),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 16.0,
                      color: Color(0xFFFCA5A5),
                    ),
                    const SizedBox(width: 8.0),
                    Expanded(
                      child: Text(
                        'JS Error: ${errors.last}',
                        style: const TextStyle(
                          fontSize: 11.0,
                          color: Color(0xFFFEE2E2),
                          fontFamily: 'monospace',
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    InkWell(
                      onTap: () => _bridge.clearErrors(),
                      child: const Padding(
                        padding: EdgeInsets.all(2.0),
                        child: Icon(
                          Icons.close,
                          size: 14.0,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // Área da Viewport isolada
          Expanded(
            child: Container(
              key: Key('html_sandbox_viewport_${widget.panelId}'),
              padding: const EdgeInsets.all(12.0),
              color: isDark ? const Color(0xFF11141A) : const Color(0xFFFAFAFA),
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
                          'Sandbox Isolada • Bridge Ativa',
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
                      _resolvedHtml,
                      style: TextStyle(
                        fontSize: 12.0,
                        fontFamily: 'monospace',
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
