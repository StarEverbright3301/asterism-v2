import 'package:flutter/material.dart';

/// Gaveta lateral retratil de conversacao com o Agente de IA.
///
/// Suporta recolhimento em trilho de 48px e expansao em painel de 360px.
class ChatDrawer extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onToggle;
  final Widget? content;

  static const double collapsedWidth = 48.0;
  static const double expandedWidth = 360.0;

  const ChatDrawer({
    super.key,
    required this.isOpen,
    required this.onToggle,
    this.content,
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
          child: content ??
              Center(
                child: Text(
                  'Zero-State Agent Session',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color
                        ?.withValues(alpha: 0.6),
                  ),
                ),
              ),
        ),
      ],
    );
  }
}
