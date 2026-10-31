import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';

/// Barra de Tarefas inferior do Workspace (`38px`) com abas de janelas/views e botão `＋`.
class WorkspaceTaskbar extends StatelessWidget {
  final bool isWelcomeHubActive;
  final bool isAgentOpen;
  final NodeEntity? selectedNode;
  final VoidCallback onSelectWelcomeTab;
  final VoidCallback onSelectAgentTab;
  final VoidCallback onSelectVisualizerTab;
  final VoidCallback onNewWindowTap;

  const WorkspaceTaskbar({
    super.key,
    required this.isWelcomeHubActive,
    required this.isAgentOpen,
    required this.selectedNode,
    required this.onSelectWelcomeTab,
    required this.onSelectAgentTab,
    required this.onSelectVisualizerTab,
    required this.onNewWindowTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    final node = selectedNode;

    return Container(
      key: const Key('workspace_taskbar'),
      height: 38.0,
      padding: const EdgeInsets.symmetric(horizontal: 10.0),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          top: BorderSide(color: palette.border, width: 1.0),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _TaskbarTabButton(
                    tabKey: const Key('taskbar_tab_welcome'),
                    glyph: '⌂',
                    label: 'Bem-vindo',
                    isActive: isWelcomeHubActive,
                    palette: palette,
                    onTap: onSelectWelcomeTab,
                  ),
                  const SizedBox(width: 6.0),
                  _TaskbarTabButton(
                    tabKey: const Key('taskbar_tab_agent'),
                    glyph: '✦',
                    label: 'Agente',
                    isActive: isAgentOpen,
                    palette: palette,
                    onTap: onSelectAgentTab,
                  ),
                  const SizedBox(width: 6.0),
                  _TaskbarTabButton(
                    tabKey: const Key('taskbar_tab_visualizer'),
                    glyph: '◫',
                    label: 'Visualizador de Nós',
                    isActive: !isWelcomeHubActive,
                    palette: palette,
                    onTap: onSelectVisualizerTab,
                  ),
                  if (node != null) ...[
                    const SizedBox(width: 6.0),
                    _TaskbarTabButton(
                      tabKey: Key('taskbar_tab_node_${node.id}'),
                      glyph: node.schemaId == 'rune_schema' ? '◇' : '▤',
                      label: node.label,
                      isActive: !isWelcomeHubActive,
                      palette: palette,
                      onTap: onSelectVisualizerTab,
                    ),
                  ],
                  const SizedBox(width: 6.0),
                  InkWell(
                    key: const Key('taskbar_new_window_button'),
                    borderRadius: BorderRadius.circular(6.0),
                    onTap: onNewWindowTap,
                    child: Container(
                      height: 28.0,
                      width: 28.0,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: palette.panel,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: palette.border),
                      ),
                      child: Text(
                        '＋',
                        style: TextStyle(
                          fontSize: 12.0,
                          fontWeight: FontWeight.w600,
                          color: palette.fg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskbarTabButton extends StatelessWidget {
  final Key tabKey;
  final String glyph;
  final String label;
  final bool isActive;
  final AsterismPalette palette;
  final VoidCallback onTap;

  const _TaskbarTabButton({
    required this.tabKey,
    required this.glyph,
    required this.label,
    required this.isActive,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: tabKey,
      borderRadius: BorderRadius.circular(6.0),
      onTap: onTap,
      child: Container(
        height: 28.0,
        padding: const EdgeInsets.symmetric(horizontal: 10.0),
        decoration: BoxDecoration(
          color: isActive ? palette.selected : palette.panel,
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(
            color: isActive ? palette.accent : palette.border,
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              glyph,
              style: TextStyle(
                fontSize: 11.5,
                color: isActive ? palette.accentText : palette.muted,
              ),
            ),
            const SizedBox(width: 6.0),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150.0),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                  color: isActive ? palette.fg : palette.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
