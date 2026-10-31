import 'package:core_engine/core_engine.dart';
import 'package:flutter/material.dart';

import '../../theme/asterism_tokens.dart';

/// Barra de Status inferior (`26px`) com telemetria mono de modelo, GPU, palavras, nós e zoom.
class WorkspaceStatusBar extends StatelessWidget {
  final AcpAgentController? acpController;
  final int nodeCount;
  final int wordCount;
  final String zoomLabel;

  const WorkspaceStatusBar({
    super.key,
    this.acpController,
    this.nodeCount = 0,
    this.wordCount = 0,
    this.zoomLabel = 'zoom 100%',
  });

  String _formatModelLabel(AcpCliConfig? cfg) {
    if (cfg == null) return 'builtin:ontological-v2';
    final prefix = switch (cfg.preset) {
      AcpCliPreset.ollamaLocal => 'ollama',
      AcpCliPreset.byokApi => 'cloud',
      AcpCliPreset.builtinOntological => 'builtin',
      _ => cfg.preset.name,
    };
    if (cfg.selectedModel.contains(':')) {
      return '$prefix:${cfg.selectedModel.split(':').first}';
    }
    return '$prefix:${cfg.selectedModel}';
  }

  @override
  Widget build(BuildContext context) {
    final palette = AsterismTokens.of(context);
    final controller = acpController;

    final monoStyle = TextStyle(
      fontSize: 11.0,
      fontFamily: AsterismTokens.monoFontFamily,
      fontFamilyFallback: AsterismTokens.monoFontFamilyFallback,
      color: palette.muted,
    );

    return Container(
      key: const Key('workspace_status_bar'),
      height: 26.0,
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
                  Container(
                    width: 6.0,
                    height: 6.0,
                    decoration: BoxDecoration(
                      color: palette.cyan,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  if (controller != null)
                    StreamBuilder<AcpCliConfig>(
                      stream: controller.configStream,
                      initialData: controller.config,
                      builder: (context, snapshot) {
                        final label = _formatModelLabel(
                          snapshot.data ?? controller.config,
                        );
                        return Text(
                          label,
                          key: const Key('statusbar_active_model'),
                          style: monoStyle,
                        );
                      },
                    )
                  else
                    Text(
                      'builtin:ontological-v2',
                      key: const Key('statusbar_active_model'),
                      style: monoStyle,
                    ),
                  const SizedBox(width: 14.0),
                  Text('GPU · RepaintBoundary OK', style: monoStyle),
                  const SizedBox(width: 14.0),
                  Text(
                    '$wordCount palavras',
                    key: const Key('statusbar_word_count'),
                    style: monoStyle,
                  ),
                  const SizedBox(width: 14.0),
                  Text(
                    '$nodeCount nós',
                    key: const Key('statusbar_node_count'),
                    style: monoStyle,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8.0),
          Text(
            zoomLabel,
            style: monoStyle,
          ),
        ],
      ),
    );
  }
}
