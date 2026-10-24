import 'dart:async';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import 'acp_settings_dialog.dart';
import 'layout/workspace_selection_scope.dart';

/// Gaveta lateral retrátil de conversação com o Agente via protocolo ACP.
///
/// Suporta recolhimento em trilho de 48px e expansão em painel de 360px,
/// renderização de histórico de mensagens reativo via [AcpAgentController],
/// barra rica de ações (`@`, `/`, Importar, Query, Modelo, Nível),
/// chips de auditoria de tool calls e badges do loop de visão computacional.
class ChatDrawer extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onToggle;
  final Widget? content;
  final AcpAgentController? acpController;

  static const double collapsedWidth = 48.0;
  static const double expandedWidth = 360.0;

  const ChatDrawer({
    super.key,
    required this.isOpen,
    required this.onToggle,
    this.content,
    this.acpController,
  });

  void _openSettingsDialog(BuildContext context) {
    final controller = acpController;
    if (controller == null) return;
    showDialog<AcpCliConfig>(
      context: context,
      builder: (_) => AcpSettingsDialog(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final backgroundColor =
        isDark ? const Color(0xFF14171D) : const Color(0xFFFFFFFF);

    final borderColor =
        isDark ? const Color(0xFF232832) : const Color(0xFFE2E6EB);

    final currentWidth = isOpen ? expandedWidth : collapsedWidth;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOutCubic,
      width: currentWidth,
      height: double.infinity,
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          left: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: collapsedWidth,
          maxWidth: expandedWidth,
          child: SizedBox(
            width: currentWidth,
            child: isOpen
                ? _buildExpandedView(context)
                : _buildCollapsedRail(context),
          ),
        ),
      ),
    );
  }

  Widget _buildCollapsedRail(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 8.0),
        IconButton(
          key: const Key('chat_drawer_toggle'),
          tooltip: 'Open Chat',
          icon: const Icon(Icons.chat_bubble_outline, size: 20.0),
          onPressed: onToggle,
        ),
      ],
    );
  }

  Widget _buildExpandedView(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Widget body;
    if (content != null) {
      body = content!;
    } else if (acpController != null) {
      body = _AcpChatView(controller: acpController!);
    } else {
      body = Center(
        child: Text(
          'Zero-State Agent Session',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 48.0,
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color:
                    isDark ? const Color(0xFF232832) : const Color(0xFFE2E6EB),
                width: 1.0,
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Agent Console',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    if (acpController != null) ...[
                      const SizedBox(width: 6.0),
                      StreamBuilder<AcpCliConfig>(
                        stream: acpController!.configStream,
                        initialData: acpController!.config,
                        builder: (context, snapshot) {
                          final cfg = snapshot.data ?? acpController!.config;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6.0,
                              vertical: 2.0,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF232B3A)
                                  : const Color(0xFFE0E7FF),
                              borderRadius: BorderRadius.circular(4.0),
                            ),
                            child: Text(
                              cfg.preset.label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.0,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFF93C5FD)
                                    : const Color(0xFF1E40AF),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              if (acpController != null)
                IconButton(
                  key: const Key('chat_acp_settings_button'),
                  tooltip: 'Configurar ACP CLI',
                  icon: const Icon(Icons.settings_outlined, size: 18.0),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _openSettingsDialog(context),
                ),
              IconButton(
                key: const Key('chat_drawer_toggle'),
                tooltip: 'Collapse Chat',
                icon: const Icon(Icons.chevron_right, size: 20.0),
                visualDensity: VisualDensity.compact,
                onPressed: onToggle,
              ),
            ],
          ),
        ),
        Expanded(
          child: body,
        ),
      ],
    );
  }
}

class _ChatAttachment {
  final String label;
  final String content;

  const _ChatAttachment({
    required this.label,
    required this.content,
  });
}

class _AcpChatView extends StatefulWidget {
  final AcpAgentController controller;

  const _AcpChatView({required this.controller});

  @override
  State<_AcpChatView> createState() => _AcpChatViewState();
}

class _AcpChatViewState extends State<_AcpChatView> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _queryController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isSending = false;
  bool _showMentionPicker = false;
  bool _showSkillPicker = false;
  bool _showQueryPanel = false;

  String _mentionFilter = '';
  String _skillFilter = '';

  List<NodeEntity> _allNodes = const [];
  List<SchemaDefinition> _allSchemas = const [];
  List<NodeEntity> _queryResults = const [];
  final List<_ChatAttachment> _attachments = [];

  StreamSubscription<List<NodeEntity>>? _nodesSub;

  @override
  void initState() {
    super.initState();
    _subscribeToRepository();
  }

  @override
  void didUpdateWidget(covariant _AcpChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _nodesSub?.cancel();
      _subscribeToRepository();
    }
  }

  void _subscribeToRepository() {
    final repo = widget.controller.dispatcher.repository;
    _refreshGraphEntities();
    _nodesSub = repo.watchNodes().listen((nodes) {
      if (!mounted) return;
      setState(() {
        _allNodes = nodes;
      });
      _runNodeQuery(_queryController.text);
    });
  }

  Future<void> _refreshGraphEntities() async {
    final repo = widget.controller.dispatcher.repository;
    final nodes = await repo.queryNodes();
    final schemas = await repo.listSchemas();
    if (!mounted) return;
    setState(() {
      _allNodes = nodes;
      _allSchemas = schemas;
      if (_showQueryPanel) {
        _queryResults = nodes;
      }
    });
  }

  Future<void> _runNodeQuery(String query) async {
    final repo = widget.controller.dispatcher.repository;
    final results = await repo.queryNodes(
      search: query.trim().isEmpty ? null : query.trim(),
    );
    if (!mounted) return;
    setState(() {
      _queryResults = results;
    });
  }

  @override
  void dispose() {
    _nodesSub?.cancel();
    _textController.dispose();
    _queryController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleInputChanged(String value) {
    final trimmedRight = value;
    // Detect automatic '@' trigger
    final atMatch = RegExp(r'(?:^|\s)@([^\s]*)$').firstMatch(trimmedRight);
    // Detect automatic '/' skill trigger at start of input or word
    final slashMatch = RegExp(r'(?:^|\s)/([^\s]*)$').firstMatch(trimmedRight);

    if (atMatch != null) {
      _refreshGraphEntities();
      setState(() {
        _showMentionPicker = true;
        _showSkillPicker = false;
        _mentionFilter = (atMatch.group(1) ?? '').toLowerCase();
      });
    } else if (slashMatch != null) {
      setState(() {
        _showSkillPicker = true;
        _showMentionPicker = false;
        _skillFilter = (slashMatch.group(1) ?? '').toLowerCase();
      });
    } else {
      if (_showMentionPicker || _showSkillPicker) {
        setState(() {
          _showMentionPicker = false;
          _showSkillPicker = false;
        });
      }
    }
  }

  void _toggleMentionPicker() {
    _refreshGraphEntities();
    setState(() {
      _showMentionPicker = !_showMentionPicker;
      if (_showMentionPicker) {
        _showSkillPicker = false;
        _mentionFilter = '';
      }
    });
  }

  void _toggleSkillPicker() {
    setState(() {
      _showSkillPicker = !_showSkillPicker;
      if (_showSkillPicker) {
        _showMentionPicker = false;
        _skillFilter = '';
      }
    });
  }

  void _toggleQueryPanel() {
    final nextState = !_showQueryPanel;
    setState(() {
      _showQueryPanel = nextState;
      if (nextState) {
        _showMentionPicker = false;
        _showSkillPicker = false;
      }
    });
    if (nextState) {
      _runNodeQuery(_queryController.text);
    }
  }

  void _insertMention(String label, String id, {String? contentPreview}) {
    final current = _textController.text;
    final mentionToken = '@$label ($id) ';
    final updated = current.replaceFirst(
      RegExp(r'(?:^|\s)@[^\s]*$'),
      current.startsWith('@') ? mentionToken : ' $mentionToken',
    );
    final finalText = updated == current
        ? (current.isEmpty || current.endsWith(' ')
            ? '$current$mentionToken'
            : '$current $mentionToken')
        : updated;

    _textController.value = TextEditingValue(
      text: finalText,
      selection: TextSelection.collapsed(offset: finalText.length),
    );

    WorkspaceSelectionScope.maybeOf(context)?.selectNode(id);

    setState(() {
      _showMentionPicker = false;
      if (contentPreview != null && contentPreview.isNotEmpty) {
        _attachments.add(
          _ChatAttachment(
            label: '@$label',
            content: 'Node [$id] ($label):\n$contentPreview',
          ),
        );
      }
    });
  }

  void _insertSkill(AcpSkillDefinition skill) {
    final current = _textController.text;
    final skillToken = '${skill.command} ';
    final updated = current.replaceFirst(
      RegExp(r'(?:^|\s)/[^\s]*$'),
      current.startsWith('/') ? skillToken : ' $skillToken',
    );
    final finalText = updated == current ? skillToken : updated;

    _textController.value = TextEditingValue(
      text: finalText,
      selection: TextSelection.collapsed(offset: finalText.length),
    );

    setState(() {
      _showSkillPicker = false;
    });
  }

  Future<void> _openImportDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return _ChatImportDialog(
          onAttach: (raw) {
            final resolved = _resolveImportedContent(raw);
            if (mounted) {
              setState(() {
                _attachments.add(resolved);
              });
            }
          },
          onImportAsNode: (raw) async {
            final resolved = _resolveImportedContent(raw);
            final nodeId = 'import_${DateTime.now().millisecondsSinceEpoch}';
            await widget.controller.dispatcher.dispatch(
              CommandRequest(
                id: 'cmd_$nodeId',
                domain: 'node',
                action: 'upsert',
                payload: {
                  'id': nodeId,
                  'label': resolved.label,
                  'content_md': resolved.content,
                },
              ),
            );
            if (mounted) {
              setState(() {
                _attachments.add(resolved);
              });
              await _refreshGraphEntities();
            }
          },
        );
      },
    );
  }

  _ChatAttachment _resolveImportedContent(String rawInput) {
    try {
      final file = File(rawInput);
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        final fileName = rawInput.split(RegExp(r'[/\\]')).last;
        return _ChatAttachment(
          label: fileName.isEmpty ? rawInput : fileName,
          content: content,
        );
      }
    } catch (_) {
      // Caso não seja caminho de arquivo válido, trata como texto direto
    }
    final shortLabel =
        rawInput.length > 24 ? '${rawInput.substring(0, 24)}...' : rawInput;
    return _ChatAttachment(
      label: shortLabel,
      content: rawInput,
    );
  }

  Future<void> _handleSend() async {
    final text = _textController.text.trim();
    if ((text.isEmpty && _attachments.isEmpty) || _isSending) return;

    final currentAttachments = List<_ChatAttachment>.from(_attachments);
    _textController.clear();
    setState(() {
      _isSending = true;
      _showMentionPicker = false;
      _showSkillPicker = false;
      _attachments.clear();
    });

    final promptBuffer = StringBuffer();
    if (text.isNotEmpty) {
      promptBuffer.write(text);
    } else {
      promptBuffer.write('Analise o contexto anexado:');
    }
    if (currentAttachments.isNotEmpty) {
      promptBuffer.writeln('\n\n--- Contexto Anexado ---');
      for (final att in currentAttachments) {
        promptBuffer.writeln('[${att.label}]:\n${att.content}');
      }
    }

    try {
      await widget.controller.sendUserMessage(promptBuffer.toString());
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
            );
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor =
        isDark ? const Color(0xFF232832) : const Color(0xFFE2E6EB);

    return StreamBuilder<List<AcpMessage>>(
      stream: widget.controller.messagesStream,
      initialData: widget.controller.messages,
      builder: (context, snapshot) {
        final messages = snapshot.data ?? const [];

        Widget messagesContent;
        if (messages.isEmpty) {
          messagesContent = Center(
            child: Text(
              'Zero-State Agent Session',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.6),
              ),
            ),
          );
        } else {
          messagesContent = ListView.builder(
            key: const Key('chat_messages_list'),
            controller: _scrollController,
            padding:
                const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final msg = messages[index];
              return _buildMessageItem(context, msg, isDark);
            },
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: messagesContent),
            if (_showQueryPanel) _buildQueryPanel(context, isDark, borderColor),
            if (_showMentionPicker)
              _buildMentionPicker(context, isDark, borderColor),
            if (_showSkillPicker)
              _buildSkillPicker(context, isDark, borderColor),
            if (_isSending) const LinearProgressIndicator(minHeight: 2.0),
            _buildComposerContainer(context, isDark, borderColor),
          ],
        );
      },
    );
  }

  Widget _buildQueryPanel(
    BuildContext context,
    bool isDark,
    Color borderColor,
  ) {
    return Container(
      key: const Key('chat_query_panel'),
      constraints: const BoxConstraints(maxHeight: 160.0),
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1E26) : const Color(0xFFF3F4F6),
        border: Border(top: BorderSide(color: borderColor, width: 1.0)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('chat_query_input'),
            controller: _queryController,
            style: const TextStyle(fontSize: 12.0),
            decoration: const InputDecoration(
              hintText: 'Filtrar nós no grafo...',
              prefixIcon: Icon(Icons.search, size: 15.0),
              prefixIconConstraints: BoxConstraints(
                minWidth: 28.0,
                minHeight: 24.0,
              ),
              isDense: true,
              border: OutlineInputBorder(),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
            ),
            onChanged: _runNodeQuery,
          ),
          const SizedBox(height: 4.0),
          Flexible(
            child: _queryResults.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6.0),
                    child: Text(
                      'Nenhum nó encontrado.',
                      style: TextStyle(fontSize: 11.0),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: _queryResults.length,
                    itemBuilder: (context, index) {
                      final node = _queryResults[index];
                      return InkWell(
                        key: Key('chat_query_result_${node.id}'),
                        onTap: () {
                          WorkspaceSelectionScope.maybeOf(context)
                              ?.selectNode(node.id);
                          _insertMention(
                            node.label,
                            node.id,
                            contentPreview: node.contentMd,
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.0,
                            vertical: 4.0,
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.hub_outlined, size: 13.0),
                              const SizedBox(width: 6.0),
                              Expanded(
                                child: Text(
                                  '${node.label} (${node.id})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.0),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMentionPicker(
    BuildContext context,
    bool isDark,
    Color borderColor,
  ) {
    final filteredNodes = _allNodes.where((n) {
      if (_mentionFilter.isEmpty) return true;
      return n.label.toLowerCase().contains(_mentionFilter) ||
          n.id.toLowerCase().contains(_mentionFilter);
    }).toList();

    final filteredSchemas = _allSchemas.where((s) {
      if (_mentionFilter.isEmpty) return true;
      return s.label.toLowerCase().contains(_mentionFilter) ||
          s.id.toLowerCase().contains(_mentionFilter);
    }).toList();

    return Container(
      key: const Key('chat_mention_picker'),
      constraints: const BoxConstraints(maxHeight: 150.0),
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1E26) : const Color(0xFFF3F4F6),
        border: Border(top: BorderSide(color: borderColor, width: 1.0)),
      ),
      child: (filteredNodes.isEmpty && filteredSchemas.isEmpty)
          ? const Padding(
              padding: EdgeInsets.all(6.0),
              child: Text(
                'Nenhuma entidade no grafo para mencionar (@).',
                style: TextStyle(fontSize: 11.0),
              ),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                ...filteredNodes.map((node) {
                  return InkWell(
                    key: Key('chat_mention_item_${node.id}'),
                    onTap: () => _insertMention(
                      node.label,
                      node.id,
                      contentPreview: node.contentMd,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.0,
                        vertical: 5.0,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.alternate_email, size: 13.0),
                          const SizedBox(width: 6.0),
                          Expanded(
                            child: Text(
                              '${node.label} (${node.id})',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.0),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                ...filteredSchemas.map((schema) {
                  return InkWell(
                    key: Key('chat_mention_item_${schema.id}'),
                    onTap: () => _insertMention(schema.label, schema.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.0,
                        vertical: 5.0,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.schema_outlined, size: 13.0),
                          const SizedBox(width: 6.0),
                          Expanded(
                            child: Text(
                              '[Schema] ${schema.label} (${schema.id})',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.0),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }

  Widget _buildSkillPicker(
    BuildContext context,
    bool isDark,
    Color borderColor,
  ) {
    final skills = AcpSkillDefinition.defaultSkills.where((s) {
      if (_skillFilter.isEmpty) return true;
      return s.command.toLowerCase().contains(_skillFilter) ||
          s.title.toLowerCase().contains(_skillFilter);
    }).toList();

    return Container(
      key: const Key('chat_skill_picker'),
      constraints: const BoxConstraints(maxHeight: 160.0),
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1E26) : const Color(0xFFF3F4F6),
        border: Border(top: BorderSide(color: borderColor, width: 1.0)),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: skills.length,
        itemBuilder: (context, index) {
          final skill = skills[index];
          return InkWell(
            key: Key('chat_skill_item_${skill.command}'),
            onTap: () => _insertSkill(skill),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 6.0,
                vertical: 5.0,
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, size: 13.0),
                  const SizedBox(width: 6.0),
                  Text(
                    skill.command,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: Text(
                      skill.description,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.0),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildComposerContainer(
    BuildContext context,
    bool isDark,
    Color borderColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: borderColor, width: 1.0)),
        color: isDark ? const Color(0xFF181C23) : const Color(0xFFFAFAFA),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_attachments.isNotEmpty) ...[
            Wrap(
              spacing: 6.0,
              runSpacing: 4.0,
              children: List.generate(_attachments.length, (index) {
                final att = _attachments[index];
                return InputChip(
                  key: Key('chat_attachment_chip_$index'),
                  label: Text(
                    att.label,
                    style: const TextStyle(fontSize: 11.0),
                  ),
                  visualDensity: VisualDensity.compact,
                  onDeleted: () {
                    setState(() {
                      _attachments.removeAt(index);
                    });
                  },
                );
              }),
            ),
            const SizedBox(height: 4.0),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('chat_input_field'),
                  controller: _textController,
                  style: const TextStyle(fontSize: 13.0),
                  decoration: const InputDecoration(
                    hintText: 'Instrua o Agente Asterism... (@, /)',
                    hintStyle: TextStyle(fontSize: 12.0),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8.0),
                  ),
                  onChanged: _handleInputChanged,
                  onSubmitted: (_) => _handleSend(),
                ),
              ),
              IconButton(
                key: const Key('chat_send_button'),
                icon: const Icon(Icons.send, size: 18.0),
                visualDensity: VisualDensity.compact,
                onPressed: _isSending ? null : _handleSend,
                tooltip: 'Enviar mensagem',
              ),
            ],
          ),
          const SizedBox(height: 2.0),
          StreamBuilder<AcpCliConfig>(
            stream: widget.controller.configStream,
            initialData: widget.controller.config,
            builder: (context, cfgSnapshot) {
              final cfg = cfgSnapshot.data ?? widget.controller.config;
              final models = cfg.availableModels;
              final activeModel = models.contains(cfg.selectedModel)
                  ? cfg.selectedModel
                  : models.first;

              return Row(
                children: [
                  IconButton(
                    key: const Key('chat_action_import_button'),
                    icon: const Icon(Icons.attach_file, size: 16.0),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28.0,
                      minHeight: 28.0,
                    ),
                    tooltip: 'Importar contexto ou arquivo',
                    onPressed: _openImportDialog,
                  ),
                  IconButton(
                    key: const Key('chat_action_mention_button'),
                    icon: const Icon(Icons.alternate_email, size: 16.0),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28.0,
                      minHeight: 28.0,
                    ),
                    tooltip: 'Mencionar entidade (@)',
                    onPressed: _toggleMentionPicker,
                  ),
                  IconButton(
                    key: const Key('chat_action_skill_button'),
                    icon: const Icon(Icons.terminal, size: 16.0),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28.0,
                      minHeight: 28.0,
                    ),
                    tooltip: 'Executar Skill (/)',
                    onPressed: _toggleSkillPicker,
                  ),
                  IconButton(
                    key: const Key('chat_action_query_button'),
                    icon: const Icon(Icons.manage_search, size: 17.0),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28.0,
                      minHeight: 28.0,
                    ),
                    tooltip: 'Query rápida no grafo',
                    onPressed: _toggleQueryPanel,
                  ),
                  const SizedBox(width: 4.0),
                  Expanded(
                    flex: 3,
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: const Key('chat_model_selector'),
                        value: activeModel,
                        isExpanded: true,
                        isDense: true,
                        style: TextStyle(
                          fontSize: 11.0,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                        items: models.map((m) {
                          return DropdownMenuItem<String>(
                            value: m,
                            child: Text(
                              m,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (newModel) {
                          if (newModel != null) {
                            widget.controller.updateConfig(
                              cfg.copyWith(selectedModel: newModel),
                            );
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<AcpReasoningLevel>(
                        key: const Key('chat_level_selector'),
                        value: cfg.reasoningLevel,
                        isExpanded: true,
                        isDense: true,
                        style: TextStyle(
                          fontSize: 11.0,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                        items: AcpReasoningLevel.values.map((lvl) {
                          return DropdownMenuItem<AcpReasoningLevel>(
                            value: lvl,
                            child: Text(
                              lvl.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (newLevel) {
                          if (newLevel != null) {
                            widget.controller.updateConfig(
                              cfg.copyWith(reasoningLevel: newLevel),
                            );
                          }
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMessageItem(BuildContext context, AcpMessage msg, bool isDark) {
    final isUser = msg.role == AcpMessageRole.user;
    final align = isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final bubbleColor = isUser
        ? (isDark ? const Color(0xFF253347) : const Color(0xFFE0EDFE))
        : (isDark ? const Color(0xFF1E222A) : const Color(0xFFF1F3F5));

    final textColor = isUser
        ? (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E3A8A))
        : (isDark ? const Color(0xFFD1D5DB) : const Color(0xFF1F2937));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Column(
        crossAxisAlignment: align,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 300.0),
            padding:
                const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.circular(8.0),
            ),
            child: Text(
              msg.content,
              style: TextStyle(
                fontSize: 13.0,
                color: textColor,
              ),
            ),
          ),
          if (msg.toolCalls.isNotEmpty) ...[
            const SizedBox(height: 4.0),
            Wrap(
              spacing: 4.0,
              runSpacing: 4.0,
              children: msg.toolCalls.map((call) {
                final toolKey =
                    'chat_tool_chip_${call.request.domain}.${call.request.action}';
                final isAuto = call.isAutoVision;
                return Container(
                  key: Key('chat_tool_chip_item_${call.request.id}'),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6.0, vertical: 2.0),
                  decoration: BoxDecoration(
                    color: isAuto
                        ? const Color(0x3300E5FF)
                        : (isDark
                            ? const Color(0xFF282D37)
                            : const Color(0xFFE2E4E9)),
                    borderRadius: BorderRadius.circular(4.0),
                    border: Border.all(
                      color: isAuto
                          ? const Color(0xFF00E5FF)
                          : (isDark
                              ? const Color(0xFF3B4252)
                              : const Color(0xFFCBD5E1)),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    key: Key(toolKey),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isAuto ? Icons.camera_alt : Icons.bolt,
                        size: 11.0,
                        color: isAuto ? const Color(0xFF00E5FF) : Colors.amber,
                      ),
                      const SizedBox(width: 3.0),
                      Text(
                        '${call.request.domain}.${call.request.action}',
                        style: TextStyle(
                          fontSize: 10.0,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          if (msg.screenshotPath != null) ...[
            const SizedBox(height: 4.0),
            Container(
              key: Key('chat_vision_badge_${msg.id}'),
              padding:
                  const EdgeInsets.symmetric(horizontal: 6.0, vertical: 3.0),
              decoration: BoxDecoration(
                color: const Color(0x2200E5FF),
                borderRadius: BorderRadius.circular(4.0),
                border: Border.all(color: const Color(0xFF00E5FF), width: 1.0),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.visibility, size: 12.0, color: Color(0xFF00E5FF)),
                  SizedBox(width: 4.0),
                  Text(
                    '[Tela Inspecionada & Anotada]',
                    style: TextStyle(
                      fontSize: 10.0,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      color: Color(0xFF00E5FF),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChatImportDialog extends StatefulWidget {
  final ValueChanged<String> onAttach;
  final Future<void> Function(String) onImportAsNode;

  const _ChatImportDialog({
    required this.onAttach,
    required this.onImportAsNode,
  });

  @override
  State<_ChatImportDialog> createState() => _ChatImportDialogState();
}

class _ChatImportDialogState extends State<_ChatImportDialog> {
  final TextEditingController _pathController = TextEditingController();

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('chat_import_dialog'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Importar Arquivo ou Contexto',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12.0),
              TextField(
                key: const Key('chat_import_path_input'),
                controller: _pathController,
                maxLines: 3,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Caminho do arquivo ou texto de contexto',
                  hintText: 'Ex: ./docs/spec.md ou conteúdo Markdown',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14.0),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8.0,
                runSpacing: 8.0,
                children: [
                  OutlinedButton(
                    key: const Key('chat_import_attach_button'),
                    onPressed: () {
                      final raw = _pathController.text.trim();
                      if (raw.isNotEmpty) {
                        widget.onAttach(raw);
                      }
                      Navigator.of(context).pop();
                    },
                    child: const Text('Anexar ao Prompt'),
                  ),
                  FilledButton(
                    key: const Key('chat_import_as_node_button'),
                    onPressed: () async {
                      final raw = _pathController.text.trim();
                      if (raw.isNotEmpty) {
                        await widget.onImportAsNode(raw);
                      }
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                    child: const Text('Importar como Nó'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
