import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

/// Modal de configuração da ferramenta ACP CLI externa ou Motor Ontológico Local.
class AcpSettingsDialog extends StatefulWidget {
  final AcpAgentController controller;
  final AcpCliConfigStore? configStore;
  final AcpRuntimeScanner? runtimeScanner;
  final VoidCallback? onOpenFullSettings;

  const AcpSettingsDialog({
    super.key,
    required this.controller,
    this.configStore,
    this.runtimeScanner,
    this.onOpenFullSettings,
  });

  @override
  State<AcpSettingsDialog> createState() => _AcpSettingsDialogState();
}

class _AcpSettingsDialogState extends State<AcpSettingsDialog> {
  late AcpCliPreset _selectedPreset;
  late AcpReasoningLevel _selectedReasoning;
  late bool _passViaStdin;
  late final TextEditingController _executableController;
  late final TextEditingController _argsController;
  late final TextEditingController _modelController;
  late final TextEditingController _asterismCliPathController;

  bool? _isCliAvailable;
  String? _verifiedExecutable;
  bool _isScanning = false;
  AcpRuntimeScanResult? _scanResult;

  @override
  void initState() {
    super.initState();
    final current = widget.controller.config;
    _selectedPreset = current.preset;
    _selectedReasoning = current.reasoningLevel;
    _passViaStdin = current.passPromptViaStdin;
    _executableController = TextEditingController(text: current.executable);
    _argsController = TextEditingController(text: current.arguments.join(' '));
    _modelController = TextEditingController(text: current.selectedModel);
    _asterismCliPathController =
        TextEditingController(text: current.asterismCliPath ?? 'asterism-cli');
    _scanResult = widget.controller.lastScanResult;
  }

  @override
  void dispose() {
    _executableController.dispose();
    _argsController.dispose();
    _modelController.dispose();
    _asterismCliPathController.dispose();
    super.dispose();
  }

  void _onPresetChanged(AcpCliPreset? preset) {
    if (preset == null) return;
    setState(() {
      _selectedPreset = preset;
      _executableController.text = preset.defaultExecutable;
      _argsController.text = preset.defaultArgs.join(' ');
      _modelController.text = preset.defaultModels.first;
      _isCliAvailable = null;
      _verifiedExecutable = null;
    });
  }

  void _verifyCli() {
    final exec = _executableController.text.trim();
    final available = AcpCliConfigStore.checkExecutableAvailable(exec);
    setState(() {
      _isCliAvailable = available;
      _verifiedExecutable = exec;
    });
  }

  Future<void> _scanRuntimes() async {
    if (_isScanning) return;
    setState(() {
      _isScanning = true;
    });
    try {
      final result = await widget.controller.scanRuntimes(
        scanner: widget.runtimeScanner,
      );
      if (!mounted) return;
      final best = result.selectBestDefaultConfig();
      setState(() {
        _scanResult = result;
        _selectedPreset = best.preset;
        _executableController.text = best.executable;
        _argsController.text = best.arguments.join(' ');
        _modelController.text = best.selectedModel;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isScanning = false;
        });
      }
    }
  }

  void _handleSave() {
    final exec = _executableController.text.trim();
    final rawArgs = _argsController.text.trim();
    final args = rawArgs.isEmpty
        ? const <String>[]
        : rawArgs.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    final model = _modelController.text.trim();
    final cliPath = _asterismCliPathController.text.trim();

    final newConfig = AcpCliConfig(
      preset: _selectedPreset,
      executable: exec.isEmpty ? _selectedPreset.defaultExecutable : exec,
      arguments: args,
      selectedModel:
          model.isEmpty ? _selectedPreset.defaultModels.first : model,
      reasoningLevel: _selectedReasoning,
      passPromptViaStdin: _passViaStdin,
      asterismCliPath: cliPath.isEmpty ? null : cliPath,
      workingDirectory: widget.controller.config.workingDirectory,
    );

    widget.controller.updateConfig(newConfig);
    widget.configStore?.saveSync(newConfig);
    Navigator.of(context).pop(newConfig);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      key: const Key('acp_settings_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480.0, maxHeight: 560.0),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Configuração de ACP CLI',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18.0),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Fechar',
                  ),
                ],
              ),
              const SizedBox(height: 12.0),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<AcpCliPreset>(
                        key: const Key('acp_preset_dropdown'),
                        initialValue: _selectedPreset,
                        decoration: const InputDecoration(
                          labelText: 'Preset ACP CLI',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        items: AcpCliPreset.values.map((preset) {
                          return DropdownMenuItem<AcpCliPreset>(
                            value: preset,
                            child: Text(preset.label),
                          );
                        }).toList(),
                        onChanged: _onPresetChanged,
                      ),
                      const SizedBox(height: 12.0),
                      TextField(
                        key: const Key('acp_executable_input'),
                        controller: _executableController,
                        decoration: const InputDecoration(
                          labelText: 'Executável / Comando ACP',
                          hintText: 'Ex: gemini, claude, codex, builtin',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12.0),
                      TextField(
                        key: const Key('acp_args_input'),
                        controller: _argsController,
                        decoration: const InputDecoration(
                          labelText: 'Argumentos da CLI (separados por espaço)',
                          hintText: 'Ex: -p --quiet',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12.0),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              key: const Key('acp_model_input'),
                              controller: _modelController,
                              decoration: const InputDecoration(
                                labelText: 'Modelo Padrão',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10.0),
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<AcpReasoningLevel>(
                              key: const Key('acp_reasoning_dropdown'),
                              initialValue: _selectedReasoning,
                              decoration: const InputDecoration(
                                labelText: 'Nível',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: AcpReasoningLevel.values.map((lvl) {
                                return DropdownMenuItem<AcpReasoningLevel>(
                                  value: lvl,
                                  child: Text(lvl.label),
                                );
                              }).toList(),
                              onChanged: (lvl) {
                                if (lvl != null) {
                                  setState(() => _selectedReasoning = lvl);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12.0),
                      TextField(
                        key: const Key('acp_asterism_cli_path_input'),
                        controller: _asterismCliPathController,
                        decoration: const InputDecoration(
                          labelText: 'Caminho do asterism-cli',
                          hintText: 'asterism-cli',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8.0),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Passar prompt via STDIN',
                            style: TextStyle(fontSize: 13.0),
                          ),
                          Switch(
                            key: const Key('acp_stdin_switch'),
                            value: _passViaStdin,
                            onChanged: (v) => setState(() => _passViaStdin = v),
                          ),
                        ],
                      ),
                      if (_scanResult != null) ...[
                        const SizedBox(height: 8.0),
                        Container(
                          key: const Key('acp_scan_result_banner'),
                          padding: const EdgeInsets.all(10.0),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF18181B)
                                : const Color(0xFFF4F4F5),
                            borderRadius: BorderRadius.circular(6.0),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF27272A)
                                  : const Color(0xFFE4E4E7),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _scanResult!.ollamaModels.isNotEmpty
                                    ? 'Ollama ativo (${_scanResult!.ollamaModels.join(', ')})'
                                    : 'Ollama local: nenhum modelo ativo detectado.',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4.0),
                              Text(
                                'Presets disponíveis: ${_scanResult!.availablePresets.map((p) => p.label).join(' · ')}',
                                style: const TextStyle(fontSize: 11.0),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_isCliAvailable != null) ...[
                        const SizedBox(height: 8.0),
                        Container(
                          key: const Key('acp_verify_status_banner'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12.0,
                            vertical: 8.0,
                          ),
                          decoration: BoxDecoration(
                            color: _isCliAvailable!
                                ? (isDark
                                    ? const Color(0xFF132F20)
                                    : const Color(0xFFDCFCE7))
                                : (isDark
                                    ? const Color(0xFF3A1A1E)
                                    : const Color(0xFFFEE2E2)),
                            borderRadius: BorderRadius.circular(6.0),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _isCliAvailable!
                                    ? Icons.check_circle_outline
                                    : Icons.warning_amber_rounded,
                                size: 16.0,
                                color: _isCliAvailable!
                                    ? Colors.greenAccent
                                    : Colors.orangeAccent,
                              ),
                              const SizedBox(width: 8.0),
                              Expanded(
                                child: Text(
                                  _isCliAvailable!
                                      ? 'Executável "$_verifiedExecutable" disponível.'
                                      : 'Executável "$_verifiedExecutable" não encontrado no PATH (usará fallback ontológico local).',
                                  style: const TextStyle(fontSize: 12.0),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Wrap(
                      spacing: 8.0,
                      runSpacing: 6.0,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('acp_verify_cli_button'),
                          onPressed: _verifyCli,
                          icon: const Icon(Icons.terminal, size: 15.0),
                          label: const Text('Verificar CLI'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('acp_scan_runtimes_button'),
                          onPressed: _isScanning ? null : _scanRuntimes,
                          icon: const Icon(Icons.radar, size: 15.0),
                          label: const Text('Auto-Detectar no PC'),
                        ),
                        if (widget.onOpenFullSettings != null)
                          TextButton(
                            key: const Key('acp_open_full_settings_button'),
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onOpenFullSettings?.call();
                            },
                            child: const Text('Abrir Configurações Completas'),
                          )
                        else
                          TextButton(
                            key: const Key('acp_open_full_settings_button'),
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Abrir Configurações Completas'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  FilledButton(
                    key: const Key('acp_save_settings_button'),
                    onPressed: _handleSave,
                    child: const Text('Salvar'),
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
