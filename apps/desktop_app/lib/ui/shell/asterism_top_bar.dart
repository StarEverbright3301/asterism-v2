import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';

/// Barra Superior Global do Asterism (`40px`), fiel à Página 1 do Molde de Design.
class AsterismTopBar extends StatelessWidget {
  final String worldName;
  final bool isExplorerOpen;
  final VoidCallback onToggleExplorer;
  final VoidCallback onOpenCommandPalette;
  final VoidCallback onGoWelcomeHub;
  final VoidCallback onResetLayout;
  final WorkspaceManager? workspaceManager;
  final ValueChanged<ActiveWorkspaceSession>? onWorkspaceSessionChanged;
  final int? ipcPort;

  const AsterismTopBar({
    super.key,
    required this.worldName,
    required this.isExplorerOpen,
    required this.onToggleExplorer,
    required this.onOpenCommandPalette,
    required this.onGoWelcomeHub,
    required this.onResetLayout,
    this.workspaceManager,
    this.onWorkspaceSessionChanged,
    this.ipcPort,
  });

  Future<void> _showWorldSelectorMenu(BuildContext context) async {
    final palette = AsterismTokens.of(context);
    final renderBox = context.findRenderObject() as RenderBox?;
    final offset = renderBox != null
        ? renderBox.localToGlobal(const Offset(110, 40))
        : const Offset(110, 40);

    final recents = workspaceManager?.listRecentWorkspaces() ?? const [];

    final selected = await showMenu<String>(
      context: context,
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8.0),
        side: BorderSide(color: palette.border),
      ),
      position: RelativeRect.fromLTRB(
        offset.dx,
        offset.dy,
        offset.dx + 240,
        offset.dy + 300,
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          key: const Key('topbar_go_welcome_hub_item'),
          value: '__welcome__',
          child: Row(
            children: [
              Text('⌂', style: TextStyle(color: palette.accentText)),
              const SizedBox(width: 8.0),
              Text(
                'Bem-vindo (Welcome Hub)',
                style: TextStyle(fontSize: 12.5, color: palette.fg),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          key: const Key('topbar_new_blank_world_item'),
          value: '__new_blank__',
          child: Row(
            children: [
              Text('＋', style: TextStyle(color: palette.accent)),
              const SizedBox(width: 8.0),
              Text(
                'Novo mundo em branco',
                style: TextStyle(fontSize: 12.5, color: palette.fg),
              ),
            ],
          ),
        ),
        if (recents.isNotEmpty) const PopupMenuDivider(),
        for (final entry in recents)
          PopupMenuItem<String>(
            key: Key('topbar_recent_world_${entry.name}'),
            value: 'open:${entry.dbPath}',
            child: Row(
              children: [
                Container(
                  width: 7.0,
                  height: 7.0,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    borderRadius: BorderRadius.circular(2.0),
                  ),
                ),
                const SizedBox(width: 8.0),
                Expanded(
                  child: Text(
                    entry.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: palette.fg),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    if (selected == null) return;
    if (selected == '__welcome__') {
      onGoWelcomeHub();
    } else if (selected == '__new_blank__' && workspaceManager != null) {
      final session = await workspaceManager!.createBlankWorld('Novo Mundo');
      onWorkspaceSessionChanged?.call(session);
    } else if (selected.startsWith('open:') && workspaceManager != null) {
      final dbPath = selected.substring('open:'.length);
      final session = await workspaceManager!.openWorkspace(dbPath);
      onWorkspaceSessionChanged?.call(session);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    final portLabel = ipcPort ?? 49152;

    return Container(
      key: const Key('asterism_top_bar'),
      height: 40.0,
      padding: const EdgeInsets.symmetric(horizontal: 10.0),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          bottom: BorderSide(color: palette.border, width: 1.0),
        ),
      ),
      child: Row(
        children: [
          // Esquerda: Toggle Sidebar + Marca + Seletor de Mundo
          Flexible(
            flex: 4,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('node_explorer_toggle'),
                  onPressed: onToggleExplorer,
                  tooltip: isExplorerOpen
                      ? 'Recolher Explorador de Nós'
                      : 'Expandir Explorador de Nós',
                  icon: Icon(
                    isExplorerOpen
                        ? Icons.view_sidebar
                        : Icons.view_sidebar_outlined,
                    size: 16.0,
                    color: palette.muted,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28.0,
                    minHeight: 28.0,
                  ),
                ),
                const SizedBox(width: 4.0),
                Text(
                  '✦',
                  style: TextStyle(
                    fontSize: 13.0,
                    color: palette.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 5.0),
                Flexible(
                  child: Text(
                    'Asterism',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.0,
                      fontWeight: FontWeight.w600,
                      color: palette.fg,
                    ),
                  ),
                ),
                const SizedBox(width: 4.0),
                Text(
                  'v0.8',
                  style: TextStyle(
                    fontSize: 11.0,
                    fontFamily: AsterismTokens.monoFontFamily,
                    fontFamilyFallback: AsterismTokens.monoFontFamilyFallback,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(width: 8.0),
                Flexible(
                  child: InkWell(
                    key: const Key('topbar_world_selector_button'),
                    borderRadius: BorderRadius.circular(6.0),
                    onTap: () => _showWorldSelectorMenu(context),
                    child: Container(
                      height: 26.0,
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      decoration: BoxDecoration(
                        color: palette.panel,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8.0,
                            height: 8.0,
                            decoration: BoxDecoration(
                              color: palette.accent,
                              borderRadius: BorderRadius.circular(2.0),
                            ),
                          ),
                          const SizedBox(width: 6.0),
                          Flexible(
                            child: Text(
                              worldName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w500,
                                color: palette.fg,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4.0),
                          Text(
                            '▾',
                            style: TextStyle(
                              fontSize: 11.0,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8.0),

          // Centro: Busca Global (Ctrl+K)
          Flexible(
            flex: 5,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360.0),
                child: InkWell(
                  key: const Key('topbar_command_palette_button'),
                  borderRadius: BorderRadius.circular(6.0),
                  onTap: onOpenCommandPalette,
                  child: Container(
                    height: 26.0,
                    padding: const EdgeInsets.symmetric(horizontal: 10.0),
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(6.0),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '⌕',
                          style: TextStyle(
                            fontSize: 12.0,
                            color: palette.muted,
                          ),
                        ),
                        const SizedBox(width: 6.0),
                        Expanded(
                          child: Text(
                            'Buscar nós, schemas e comandos…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6.0),
                        Text(
                          'Ctrl K',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontFamily: AsterismTokens.monoFontFamily,
                            fontFamilyFallback:
                                AsterismTokens.monoFontFamilyFallback,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(width: 8.0),

          // Direita: Telemetria IPC + Reset layout
          Flexible(
            flex: 4,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Container(
                    key: const Key('topbar_ipc_status_pill'),
                    height: 24.0,
                    padding: const EdgeInsets.symmetric(horizontal: 8.0),
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(999.0),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6.0,
                          height: 6.0,
                          decoration: BoxDecoration(
                            color: palette.emerald,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5.0),
                        Flexible(
                          child: Text(
                            '127.0.0.1:$portLabel · 4 ms',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontFamily: AsterismTokens.monoFontFamily,
                              fontFamilyFallback:
                                  AsterismTokens.monoFontFamilyFallback,
                              color: palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6.0),
                InkWell(
                  key: const Key('topbar_reset_layout_button'),
                  borderRadius: BorderRadius.circular(6.0),
                  onTap: onResetLayout,
                  child: Container(
                    height: 24.0,
                    padding: const EdgeInsets.symmetric(horizontal: 8.0),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(6.0),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      'Reset layout',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.0,
                        color: palette.muted,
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
