import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

/// Gaveta lateral retrátil de conversação com o Agente via protocolo ACP.
///
/// Suporta recolhimento em trilho de 48px e expansão em painel de 360px,
/// renderização de histórico de mensagens reativo via [AcpAgentController],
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
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Agent Console',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
              IconButton(
                key: const Key('chat_drawer_toggle'),
                tooltip: 'Collapse Chat',
                icon: const Icon(Icons.chevron_right, size: 20.0),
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

class _AcpChatView extends StatefulWidget {
  final AcpAgentController controller;

  const _AcpChatView({required this.controller});

  @override
  State<_AcpChatView> createState() => _AcpChatViewState();
}

class _AcpChatViewState extends State<_AcpChatView> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSending = false;

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handleSend() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    _textController.clear();
    setState(() => _isSending = true);

    try {
      await widget.controller.sendUserMessage(text);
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
          children: [
            Expanded(child: messagesContent),
            if (_isSending) const LinearProgressIndicator(minHeight: 2.0),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: borderColor, width: 1.0)),
                color:
                    isDark ? const Color(0xFF181C23) : const Color(0xFFFAFAFA),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('chat_input_field'),
                      controller: _textController,
                      style: const TextStyle(fontSize: 13.0),
                      decoration: const InputDecoration(
                        hintText: 'Instrua o Agente Asterism...',
                        hintStyle: TextStyle(fontSize: 12.0),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8.0),
                      ),
                      onSubmitted: (_) => _handleSend(),
                    ),
                  ),
                  IconButton(
                    key: const Key('chat_send_button'),
                    icon: const Icon(Icons.send, size: 18.0),
                    onPressed: _isSending ? null : _handleSend,
                    tooltip: 'Enviar mensagem',
                  ),
                ],
              ),
            ),
          ],
        );
      },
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
