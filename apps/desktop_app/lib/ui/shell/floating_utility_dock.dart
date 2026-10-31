import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';

/// Abas disponíveis na pílula utilitária flutuante (`FloatingUtilityDock`).
enum UtilityDockTab {
  timeMachine,
  terminal,
  vision,
  scratchpad,
  shortcuts,
}

/// Modo de reversão da Time Machine (Blindagem Crítica #4).
enum TimeMachineRevertMode {
  cherryPick,
  rollbackToPoint,
}

/// Pílula flutuante inferior central do canvas (`Time Machine`, `Terminal`, `Vision`, `Scratchpad`, `Atalhos`)
/// com Popover Flutuante de `440px` conectado ao `EventSourcingManager` e `IpcCommandDispatcher`.
class FloatingUtilityDock extends StatefulWidget {
  final GraphRepository? repository;
  final IpcCommandDispatcher? dispatcher;

  const FloatingUtilityDock({
    super.key,
    this.repository,
    this.dispatcher,
  });

  @override
  State<FloatingUtilityDock> createState() => _FloatingUtilityDockState();
}

class _FloatingUtilityDockState extends State<FloatingUtilityDock> {
  UtilityDockTab? _activeTab;
  TimeMachineRevertMode _revertMode = TimeMachineRevertMode.cherryPick;
  List<MutationEvent> _events = const [];
  RevertOperationResult? _lastRevertFeedback;

  final TextEditingController _terminalController =
      TextEditingController(text: 'node.query');
  String _terminalOutput = '';
  final TextEditingController _scratchpadController = TextEditingController();
  Map<String, dynamic>? _visionReport;

  EventSourcingManager? get _eventSourcing => widget.dispatcher?.eventSourcing;

  @override
  void dispose() {
    _terminalController.dispose();
    _scratchpadController.dispose();
    super.dispose();
  }

  void _toggleTab(UtilityDockTab tab) {
    setState(() {
      if (_activeTab == tab) {
        _activeTab = null;
      } else {
        _activeTab = tab;
        _lastRevertFeedback = null;
      }
    });
    if (_activeTab == UtilityDockTab.timeMachine) {
      _refreshEvents();
    } else if (_activeTab == UtilityDockTab.vision) {
      _runVisionTelemetry();
    }
  }

  Future<void> _refreshEvents() async {
    final es = _eventSourcing;
    if (es == null) {
      if (mounted) {
        setState(() {
          _events = const [];
        });
      }
      return;
    }
    final list = await es.getHistory(limit: 15);
    if (!mounted) return;
    setState(() {
      _events = list;
    });
  }

  Future<void> _handleRevertEvent(MutationEvent event) async {
    final es = _eventSourcing;
    if (es == null) return;

    RevertOperationResult result;
    if (_revertMode == TimeMachineRevertMode.cherryPick) {
      result = await es.cherryPickRevertEvent(event.eventId);
    } else {
      result = await es.revertToEvent(event.eventId);
    }

    await _refreshEvents();
    if (!mounted) return;
    setState(() {
      _lastRevertFeedback = result;
    });
  }

  Future<void> _runTerminalCommand() async {
    final raw = _terminalController.text.trim();
    if (raw.isEmpty) return;
    final dispatcher = widget.dispatcher;
    if (dispatcher == null) {
      setState(() {
        _terminalOutput = 'Dispatcher não disponível.';
      });
      return;
    }

    final parts = raw.split('.');
    final domain = parts.first.trim();
    final action = parts.length > 1 ? parts[1].trim() : 'list';

    final envelope = await dispatcher.dispatch(
      CommandRequest(
        id: 'dock_term_${DateTime.now().millisecondsSinceEpoch}',
        domain: domain,
        action: action,
        payload: const {},
      ),
    );
    if (!mounted) return;
    setState(() {
      _terminalOutput = envelope.ok
          ? 'OK (${envelope.command}): ${envelope.data}'
          : 'ERRO: ${envelope.error}';
    });
  }

  Future<void> _runVisionTelemetry() async {
    final dispatcher = widget.dispatcher;
    if (dispatcher == null) return;
    final env = await dispatcher.dispatch(
      const CommandRequest(
        id: 'dock_vision_telemetry',
        domain: 'inspect',
        action: 'telemetry',
      ),
    );
    if (!mounted) return;
    setState(() {
      _visionReport = env.data;
    });
  }

  String _formatEventTime(int timestampMillis) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMillis);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatCommandLabel(String rawCmd) {
    final lower = rawCmd.toLowerCase();
    if (lower == 'upsert_schema') return 'schema.upsert';
    if (lower == 'upsert_node') return 'node.upsert';
    if (lower == 'link_edge') return 'edge.link';
    if (lower == 'upsert_view') return 'view.set-tree';
    return lower;
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_activeTab != null) ...[
          _buildPopover(context, palette),
          const SizedBox(height: 8.0),
        ],
        Container(
          key: const Key('floating_utility_dock'),
          padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 4.0),
          decoration: BoxDecoration(
            color: palette.panel,
            borderRadius: BorderRadius.circular(999.0),
            border: Border.all(color: palette.border, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 12.0,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _DockPillButton(
                  buttonKey: const Key('dock_time_machine_button'),
                  label: 'Time Machine',
                  isActive: _activeTab == UtilityDockTab.timeMachine,
                  palette: palette,
                  onTap: () => _toggleTab(UtilityDockTab.timeMachine),
                ),
                const SizedBox(width: 4.0),
                _DockPillButton(
                  buttonKey: const Key('dock_terminal_button'),
                  label: 'Terminal',
                  isActive: _activeTab == UtilityDockTab.terminal,
                  palette: palette,
                  onTap: () => _toggleTab(UtilityDockTab.terminal),
                ),
                const SizedBox(width: 4.0),
                _DockPillButton(
                  buttonKey: const Key('dock_vision_button'),
                  label: 'Vision',
                  isActive: _activeTab == UtilityDockTab.vision,
                  palette: palette,
                  onTap: () => _toggleTab(UtilityDockTab.vision),
                ),
                const SizedBox(width: 4.0),
                _DockPillButton(
                  buttonKey: const Key('dock_scratchpad_button'),
                  label: 'Scratchpad',
                  isActive: _activeTab == UtilityDockTab.scratchpad,
                  palette: palette,
                  onTap: () => _toggleTab(UtilityDockTab.scratchpad),
                ),
                const SizedBox(width: 4.0),
                _DockPillButton(
                  buttonKey: const Key('dock_shortcuts_button'),
                  label: 'Atalhos',
                  isActive: _activeTab == UtilityDockTab.shortcuts,
                  palette: palette,
                  onTap: () => _toggleTab(UtilityDockTab.shortcuts),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPopover(BuildContext context, AsterismPalette palette) {
    final isTimeMachine = _activeTab == UtilityDockTab.timeMachine;

    return ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: 440.0,
        maxHeight: 320.0,
      ),
      child: Container(
        key: isTimeMachine
            ? const Key('time_machine_popover')
            : Key('utility_dock_popover_${_activeTab!.name}'),
        width: 440.0,
        padding: const EdgeInsets.all(12.0),
        decoration: BoxDecoration(
          color: palette.panel,
          borderRadius: BorderRadius.circular(10.0),
          border: Border.all(color: palette.border, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 16.0,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: switch (_activeTab!) {
          UtilityDockTab.timeMachine => _buildTimeMachineBody(palette),
          UtilityDockTab.terminal => _buildTerminalBody(palette),
          UtilityDockTab.vision => _buildVisionBody(palette),
          UtilityDockTab.scratchpad => _buildScratchpadBody(palette),
          UtilityDockTab.shortcuts => _buildShortcutsBody(palette),
        },
      ),
    );
  }

  Widget _buildTimeMachineBody(AsterismPalette palette) {
    final feedback = _lastRevertFeedback;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'TIME MACHINE · EVENT LOG (SQLITE)',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: AsterismTokens.monoFontFamily,
                  color: palette.muted,
                ),
              ),
            ),
            Text(
              '${_events.length} eventos',
              style: TextStyle(
                fontSize: 10.5,
                fontFamily: AsterismTokens.monoFontFamily,
                color: palette.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8.0),
        // Seletor explícito de semântica de reversão (Blindagem #4)
        Row(
          children: [
            Expanded(
              child: InkWell(
                key: const Key('time_machine_mode_cherry_pick'),
                borderRadius: BorderRadius.circular(6.0),
                onTap: () {
                  setState(() {
                    _revertMode = TimeMachineRevertMode.cherryPick;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 5.0,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _revertMode == TimeMachineRevertMode.cherryPick
                        ? palette.selected
                        : palette.surface,
                    borderRadius: BorderRadius.circular(6.0),
                    border: Border.all(
                      color: _revertMode == TimeMachineRevertMode.cherryPick
                          ? palette.accent
                          : palette.border,
                    ),
                  ),
                  child: Text(
                    'Evento único (Cherry-pick)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.0,
                      fontWeight:
                          _revertMode == TimeMachineRevertMode.cherryPick
                              ? FontWeight.w600
                              : FontWeight.w400,
                      color: palette.fg,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6.0),
            Expanded(
              child: InkWell(
                key: const Key('time_machine_mode_rollback_to'),
                borderRadius: BorderRadius.circular(6.0),
                onTap: () {
                  setState(() {
                    _revertMode = TimeMachineRevertMode.rollbackToPoint;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 5.0,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _revertMode == TimeMachineRevertMode.rollbackToPoint
                        ? palette.selected
                        : palette.surface,
                    borderRadius: BorderRadius.circular(6.0),
                    border: Border.all(
                      color:
                          _revertMode == TimeMachineRevertMode.rollbackToPoint
                              ? palette.accent
                              : palette.border,
                    ),
                  ),
                  child: Text(
                    'Reverter até este ponto',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.0,
                      fontWeight:
                          _revertMode == TimeMachineRevertMode.rollbackToPoint
                              ? FontWeight.w600
                              : FontWeight.w400,
                      color: palette.fg,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (feedback != null) ...[
          const SizedBox(height: 8.0),
          Container(
            key: const Key('time_machine_feedback_banner'),
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
            decoration: BoxDecoration(
              color: feedback.success
                  ? palette.emerald.withValues(alpha: 0.14)
                  : Colors.redAccent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(
                color: feedback.success ? palette.emerald : Colors.redAccent,
              ),
            ),
            child: Text(
              feedback.message,
              style: TextStyle(fontSize: 11.0, color: palette.fg),
            ),
          ),
        ],
        const SizedBox(height: 8.0),
        Flexible(
          child: _events.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12.0),
                  child: Text(
                    'Nenhum evento registrado em events_log.',
                    style: TextStyle(fontSize: 11.5, color: palette.muted),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: _events.length,
                  itemBuilder: (context, idx) {
                    final ev = _events[idx];
                    final cmdLabel = _formatCommandLabel(ev.command);
                    final idsLabel = ev.affectedIds.join(' · ');

                    return Container(
                      key: Key('time_machine_event_${ev.eventId}'),
                      margin: const EdgeInsets.only(bottom: 5.0),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 6.0,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        children: [
                          Text(
                            _formatEventTime(ev.timestamp),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontFamily: AsterismTokens.monoFontFamily,
                              color: palette.muted,
                            ),
                          ),
                          const SizedBox(width: 8.0),
                          Expanded(
                            child: Text(
                              '$cmdLabel · $idsLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontFamily: AsterismTokens.monoFontFamily,
                                color: palette.fg,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6.0),
                          InkWell(
                            key: Key('time_machine_revert_btn_${ev.eventId}'),
                            borderRadius: BorderRadius.circular(4.0),
                            onTap: () => _handleRevertEvent(ev),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.0,
                                vertical: 3.0,
                              ),
                              decoration: BoxDecoration(
                                color: palette.panel,
                                borderRadius: BorderRadius.circular(4.0),
                                border: Border.all(color: palette.border),
                              ),
                              child: Text(
                                '↶ Reverter',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accentText,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTerminalBody(AsterismPalette palette) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'TERMINAL IPC · DISPATCH DIRETO',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            fontFamily: AsterismTokens.monoFontFamily,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('dock_terminal_input'),
                controller: _terminalController,
                style: TextStyle(
                  fontSize: 12.0,
                  fontFamily: AsterismTokens.monoFontFamily,
                  color: palette.fg,
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: 'Ex: node.query, schema.list, state.history',
                ),
                onSubmitted: (_) => _runTerminalCommand(),
              ),
            ),
            const SizedBox(width: 8.0),
            FilledButton(
              key: const Key('dock_terminal_run_button'),
              onPressed: _runTerminalCommand,
              child: const Text('Executar'),
            ),
          ],
        ),
        if (_terminalOutput.isNotEmpty) ...[
          const SizedBox(height: 8.0),
          Flexible(
            child: SingleChildScrollView(
              child: Text(
                _terminalOutput,
                style: TextStyle(
                  fontSize: 11.0,
                  fontFamily: AsterismTokens.monoFontFamily,
                  color: palette.fg,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildVisionBody(AsterismPalette palette) {
    final panels = (_visionReport?['panels'] as List?) ?? const [];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'VISION TELEMETRY · BOUNDING BOXES',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            fontFamily: AsterismTokens.monoFontFamily,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Text(
          'Painéis inspecionados: ${panels.length} · GPU RepaintBoundary ativo.',
          style: TextStyle(fontSize: 12.0, color: palette.fg),
        ),
      ],
    );
  }

  Widget _buildScratchpadBody(AsterismPalette palette) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'SCRATCHPAD · RASCUNHO RÁPIDO',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            fontFamily: AsterismTokens.monoFontFamily,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        TextField(
          key: const Key('dock_scratchpad_input'),
          controller: _scratchpadController,
          maxLines: 4,
          style: TextStyle(fontSize: 12.0, color: palette.fg),
          decoration: const InputDecoration(
            hintText: 'Anotações rápidas da sessão...',
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildShortcutsBody(AsterismPalette palette) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'ATALHOS DE TECLADO',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            fontFamily: AsterismTokens.monoFontFamily,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8.0),
        Text(
          'Ctrl+K — Busca Global & Comandos\nCtrl+B — Alternar Explorador de Nós\nCtrl+J — Alternar Console do Agente',
          style: TextStyle(
            fontSize: 11.5,
            fontFamily: AsterismTokens.monoFontFamily,
            color: palette.fg,
          ),
        ),
      ],
    );
  }
}

class _DockPillButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool isActive;
  final AsterismPalette palette;
  final VoidCallback onTap;

  const _DockPillButton({
    required this.buttonKey,
    required this.label,
    required this.isActive,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      borderRadius: BorderRadius.circular(999.0),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
        decoration: BoxDecoration(
          color: isActive ? palette.selected : Colors.transparent,
          borderRadius: BorderRadius.circular(999.0),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            color: isActive ? palette.fg : palette.muted,
          ),
        ),
      ),
    );
  }
}
