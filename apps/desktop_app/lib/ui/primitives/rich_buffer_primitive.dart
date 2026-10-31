import 'dart:async';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../theme/asterism_tokens.dart';
import '../layout/workspace_selection_scope.dart';

/// Editor Markdown contínuo com debounce de persistência em nó,
/// proteção de foco/cursor durante updates reativos, sugestões de menção '@'
/// e alternância fluida entre Modo Edição e Modo Leitura (Book View) com tipografia de livro.
class RichBufferPrimitive extends StatefulWidget {
  final String nodeId;
  final GraphRepository? repository;
  final Duration debounceDuration;
  final bool followSelection;

  const RichBufferPrimitive({
    super.key,
    required this.nodeId,
    this.repository,
    this.debounceDuration = const Duration(milliseconds: 250),
    this.followSelection = true,
  });

  @override
  State<RichBufferPrimitive> createState() => _RichBufferPrimitiveState();
}

class _RichBufferPrimitiveState extends State<RichBufferPrimitive> {
  late String _activeNodeId;
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  Timer? _debounceTimer;
  String _syncedContent = '';
  StreamSubscription<List<NodeEntity>>? _nodesSubscription;

  // Alternância Edição ↔ Leitura
  bool _isReadingMode = false;

  // Estado das menções '@'
  bool _showMentions = false;
  int _mentionStartIndex = -1;
  List<NodeEntity> _mentionCandidates = const [];

  @override
  void initState() {
    super.initState();
    _activeNodeId = widget.nodeId;
    _controller = TextEditingController();
    _focusNode = FocusNode();
    _loadInitialNode();
    _listenToNodeUpdates();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.followSelection) {
      final selectedId =
          WorkspaceSelectionScope.maybeOf(context)?.selectedNodeId;
      if (selectedId != null && selectedId != _activeNodeId) {
        _flushPendingChanges();
        _activeNodeId = selectedId;
        _loadInitialNode();
      }
    }
  }

  @override
  void didUpdateWidget(covariant RichBufferPrimitive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.nodeId != oldWidget.nodeId ||
        widget.repository != oldWidget.repository) {
      _flushPendingChanges();
      _activeNodeId = widget.nodeId;
      _nodesSubscription?.cancel();
      _loadInitialNode();
      _listenToNodeUpdates();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _flushPendingChanges();
    _nodesSubscription?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadInitialNode() async {
    final repo = widget.repository;
    if (repo == null) return;

    final targetId = _activeNodeId;
    final node = await repo.getNode(targetId);
    if (node != null && mounted && _activeNodeId == targetId) {
      _syncedContent = node.contentMd;
      if (_controller.text != node.contentMd) {
        _controller.text = node.contentMd;
      }
    }
  }

  void _listenToNodeUpdates() {
    final repo = widget.repository;
    if (repo == null) return;

    _nodesSubscription = repo.watchNodes().listen((nodes) {
      if (!mounted) return;
      for (final n in nodes) {
        if (n.id == _activeNodeId) {
          // Só atualiza se o conteúdo remoto diferir do sincronizado
          if (n.contentMd != _syncedContent) {
            // Se o editor estiver focado e houver digitação não persistida, não sobrescreve
            if (_focusNode.hasFocus && _controller.text != _syncedContent) {
              return;
            }

            final currentSelection = _controller.selection;
            _syncedContent = n.contentMd;
            _controller.text = n.contentMd;

            // Preserva a seleção dentro dos limites do novo texto
            final clampedOffset =
                currentSelection.baseOffset.clamp(0, n.contentMd.length);
            _controller.selection =
                TextSelection.collapsed(offset: clampedOffset);
          }
          break;
        }
      }
    });
  }

  void _onTextChanged(String newText) {
    _checkForMentions();

    if (newText == _syncedContent) {
      _debounceTimer?.cancel();
      return;
    }

    _debounceTimer?.cancel();
    if (widget.repository != null) {
      _debounceTimer = Timer(widget.debounceDuration, _persistContent);
    }
  }

  Future<void> _persistContent() async {
    final repo = widget.repository;
    if (repo == null) return;

    final textToSave = _controller.text;
    if (textToSave == _syncedContent) return;

    final targetId = _activeNodeId;
    _syncedContent = textToSave;
    final current = await repo.getNode(targetId);
    if (current != null) {
      final updated = current.copyWith(
        contentMd: textToSave,
        updatedAt: DateTime.now(),
      );
      await repo.upsertNode(updated);
    }
  }

  void _flushPendingChanges() {
    if (_controller.text != _syncedContent) {
      _persistContent();
    }
  }

  void _checkForMentions() async {
    final text = _controller.text;
    final selection = _controller.selection;

    if (!selection.isCollapsed || selection.baseOffset <= 0) {
      if (_showMentions) {
        setState(() => _showMentions = false);
      }
      return;
    }

    final textBeforeCursor = text.substring(0, selection.baseOffset);
    final atIndex = textBeforeCursor.lastIndexOf('@');

    if (atIndex != -1) {
      final queryCandidate = textBeforeCursor.substring(atIndex + 1);
      // O token de menção não deve conter quebras de linha nem espaços
      if (!queryCandidate.contains(' ') && !queryCandidate.contains('\n')) {
        _mentionStartIndex = atIndex;

        final repo = widget.repository;
        if (repo != null) {
          final nodes = await repo.queryNodes(
            search: queryCandidate.isEmpty ? null : queryCandidate,
          );
          if (mounted) {
            setState(() {
              _mentionCandidates =
                  nodes.where((n) => n.id != _activeNodeId).toList();
              _showMentions = _mentionCandidates.isNotEmpty;
            });
          }
          return;
        }
      }
    }

    if (_showMentions && mounted) {
      setState(() => _showMentions = false);
    }
  }

  void _insertMention(NodeEntity candidate) {
    final fullText = _controller.text;
    final selection = _controller.selection;
    final endOffset = selection.baseOffset;

    final mentionText = '@${candidate.label} (${candidate.id}) ';
    final newText = fullText.substring(0, _mentionStartIndex) +
        mentionText +
        fullText.substring(endOffset);

    final newCursorOffset = _mentionStartIndex + mentionText.length;

    _controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );

    setState(() {
      _showMentions = false;
      _mentionCandidates = const [];
    });

    _persistContent();
    _focusNode.requestFocus();
  }

  void _toggleViewMode() {
    _flushPendingChanges();
    setState(() {
      _isReadingMode = !_isReadingMode;
      if (!_isReadingMode) {
        // Ao voltar para o modo de edição, solicita foco
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focusNode.requestFocus();
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AsterismTokens.of(context);

    final editorBgColor = palette.surface;
    final borderColor = palette.border;
    final textColor = palette.fg;
    final mentionsBgColor = palette.panel;

    return Container(
      decoration: BoxDecoration(
        color: editorBgColor,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Toolbar de alternância Edição ↔ Livro
          Container(
            height: 38.0,
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            decoration: BoxDecoration(
              color: palette.bg,
              border: Border(
                bottom: BorderSide(color: borderColor, width: 1.0),
              ),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(5.0)),
            ),
            child: Row(
              children: [
                Icon(
                  _isReadingMode ? Icons.auto_stories : Icons.edit_note,
                  size: 16.0,
                  color: palette.accent,
                ),
                const SizedBox(width: 8.0),
                Expanded(
                  child: Text(
                    _isReadingMode ? 'Modo Livro' : 'Modo Escrita',
                    style: AsterismTokens.sans(
                      fontSize: 12.0,
                      fontWeight: FontWeight.w600,
                      color: palette.fg,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  key: const Key('rich_buffer_view_mode_toggle'),
                  iconSize: 18.0,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28.0, minHeight: 28.0),
                  tooltip: _isReadingMode
                      ? 'Alternar para Modo Edição'
                      : 'Alternar para Modo Leitura',
                  icon: Icon(
                    _isReadingMode ? Icons.edit : Icons.chrome_reader_mode,
                    color: palette.muted,
                  ),
                  onPressed: _toggleViewMode,
                ),
              ],
            ),
          ),

          // Conteúdo: Editor ou Leitura
          Expanded(
            child: _isReadingMode
                ? Container(
                    key: const Key('rich_buffer_markdown_view'),
                    color: editorBgColor,
                    child: Markdown(
                      data: _controller.text.isEmpty
                          ? '*Nenhum conteúdo presente neste nó.*'
                          : _controller.text,
                      selectable: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24.0,
                        vertical: 20.0,
                      ),
                      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                        h1: AsterismTokens.sans(
                          fontSize: 24.0,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                          height: 1.3,
                        ),
                        h2: AsterismTokens.sans(
                          fontSize: 20.0,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                          height: 1.35,
                        ),
                        h3: AsterismTokens.sans(
                          fontSize: 16.0,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                          height: 1.4,
                        ),
                        p: AsterismTokens.sans(
                          fontSize: 14.5,
                          height: 1.7,
                          color: textColor,
                        ),
                        code: AsterismTokens.mono(
                          fontSize: 13.0,
                          color: palette.accentText,
                        ),
                        codeblockDecoration: BoxDecoration(
                          color: palette.panel,
                          borderRadius: BorderRadius.circular(6.0),
                          border: Border.all(color: borderColor, width: 1.0),
                        ),
                        blockquoteDecoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: palette.accent, width: 3.0),
                          ),
                        ),
                        listBullet: AsterismTokens.sans(
                          fontSize: 14.0,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  )
                : Stack(
                    children: [
                      // Campo de escrita contínua
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: TextField(
                          key: Key('rich_buffer_input_$_activeNodeId'),
                          controller: _controller,
                          focusNode: _focusNode,
                          maxLines: null,
                          expands: true,
                          style: AsterismTokens.sans(
                            fontSize: 14.0,
                            height: 1.6,
                            color: textColor,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            hintText:
                                'Escreva em Markdown... (use @ para referenciar nós)',
                            hintStyle: AsterismTokens.sans(
                              fontSize: 14.0,
                              color: palette.muted,
                            ),
                          ),
                          onChanged: _onTextChanged,
                        ),
                      ),

                      // Menu de sugestões de menção '@'
                      if (_showMentions && _mentionCandidates.isNotEmpty)
                        Positioned(
                          left: 12.0,
                          bottom: 12.0,
                          width: 300.0,
                          child: Material(
                            elevation: 6.0,
                            color: mentionsBgColor,
                            borderRadius: BorderRadius.circular(8.0),
                            child: Container(
                              key: Key('rich_buffer_mentions_$_activeNodeId'),
                              constraints:
                                  const BoxConstraints(maxHeight: 180.0),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8.0),
                                border:
                                    Border.all(color: borderColor, width: 1.0),
                              ),
                              child: ListView.separated(
                                shrinkWrap: true,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4.0),
                                itemCount: _mentionCandidates.length,
                                separatorBuilder: (_, __) => Divider(
                                  height: 1.0,
                                  color: borderColor,
                                ),
                                itemBuilder: (context, index) {
                                  final candidate = _mentionCandidates[index];
                                  return InkWell(
                                    key: Key('mention_option_${candidate.id}'),
                                    onTap: () => _insertMention(candidate),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12.0,
                                        vertical: 8.0,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.alternate_email,
                                            size: 14.0,
                                            color: palette.accent,
                                          ),
                                          const SizedBox(width: 8.0),
                                          Expanded(
                                            child: Text(
                                              candidate.label,
                                              style: AsterismTokens.sans(
                                                fontSize: 13.0,
                                                fontWeight: FontWeight.w500,
                                                color: textColor,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 6.0),
                                          Text(
                                            candidate.id,
                                            style: AsterismTokens.mono(
                                              fontSize: 10.0,
                                              color: palette.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
