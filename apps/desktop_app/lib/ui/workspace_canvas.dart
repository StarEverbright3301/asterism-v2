import 'package:flutter/material.dart';

/// Canvas principal do Asterism onde as Lentes e Primitivas Visuais sao projetadas.
///
/// Em Zero-State (quando [child] for nulo), apresenta uma superficie limpa e neutra.
class WorkspaceCanvas extends StatelessWidget {
  final Widget? child;

  const WorkspaceCanvas({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final backgroundColor =
        isDark ? const Color(0xFF0F1115) : const Color(0xFFF7F8FA);

    return Container(
      color: backgroundColor,
      width: double.infinity,
      height: double.infinity,
      child: child ?? const SizedBox.expand(),
    );
  }
}
