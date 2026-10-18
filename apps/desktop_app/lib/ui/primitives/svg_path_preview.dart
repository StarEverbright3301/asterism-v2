import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Widget que renderiza um caminho vetorial no formato SVG Path (`d="..."`)
/// centralizado e escalado proporcionalmente ao tamanho disponível.
class SvgPathPreview extends StatelessWidget {
  final String svgPath;
  final Color? fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final Size size;

  const SvgPathPreview({
    super.key,
    required this.svgPath,
    this.fillColor,
    this.strokeColor,
    this.strokeWidth = 1.5,
    this.size = const Size(120, 120),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final resolvedFill = fillColor ??
        (isDark
            ? theme.colorScheme.primary.withValues(alpha: 0.2)
            : theme.colorScheme.primary.withValues(alpha: 0.12));

    final resolvedStroke = strokeColor ?? theme.colorScheme.primary;

    final parsedPath = _parseSvgPath(svgPath.trim());

    return Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14171D) : const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(
          color: isDark ? const Color(0xFF282D37) : const Color(0xFFE5E7EB),
          width: 1.0,
        ),
      ),
      child: CustomPaint(
        size: size,
        painter: _SvgPathPainter(
          path: parsedPath,
          fillColor: resolvedFill,
          strokeColor: resolvedStroke,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }

  /// Parser robusto de SVG Path compatível com especificações W3C SVG 1.1 / 2.0.
  static Path _parseSvgPath(String d) {
    final path = Path();
    if (d.isEmpty) return path;

    // Tokenizador de comandos e números (incluindo negativos e pontos flutuantes)
    final tokenRegex = RegExp(
        r'([MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d*\.\d+|\d+)(?:[eE][-+]?\d+)?)');
    final matches = tokenRegex.allMatches(d);

    final tokens = <String>[];
    for (final match in matches) {
      final t = match.group(0);
      if (t != null && t.isNotEmpty) {
        tokens.add(t);
      }
    }

    if (tokens.isEmpty) return path;

    var index = 0;
    var currentX = 0.0;
    var currentY = 0.0;
    var startX = 0.0;
    var startY = 0.0;
    var lastControlX = 0.0;
    var lastControlY = 0.0;
    var currentCommand = '';

    double nextNumber() {
      if (index >= tokens.length) return 0.0;
      final val = double.tryParse(tokens[index]);
      if (val != null) {
        index++;
        return val;
      }
      return 0.0;
    }

    bool hasNextNumber() {
      if (index >= tokens.length) return false;
      return double.tryParse(tokens[index]) != null;
    }

    while (index < tokens.length) {
      final token = tokens[index];
      if (RegExp(r'^[MmLlHhVvCcSsQqTtAaZz]$').hasMatch(token)) {
        currentCommand = token;
        index++;
      }

      switch (currentCommand) {
        case 'M':
          final x = nextNumber();
          final y = nextNumber();
          path.moveTo(x, y);
          currentX = x;
          currentY = y;
          startX = x;
          startY = y;
          lastControlX = x;
          lastControlY = y;
          // Comandos M subsequentes sem letra viram L
          currentCommand = 'L';
          break;

        case 'm':
          final dx = nextNumber();
          final dy = nextNumber();
          final x = currentX + dx;
          final y = currentY + dy;
          path.moveTo(x, y);
          currentX = x;
          currentY = y;
          startX = x;
          startY = y;
          lastControlX = x;
          lastControlY = y;
          currentCommand = 'l';
          break;

        case 'L':
          final x = nextNumber();
          final y = nextNumber();
          path.lineTo(x, y);
          currentX = x;
          currentY = y;
          lastControlX = x;
          lastControlY = y;
          break;

        case 'l':
          final dx = nextNumber();
          final dy = nextNumber();
          final x = currentX + dx;
          final y = currentY + dy;
          path.lineTo(x, y);
          currentX = x;
          currentY = y;
          lastControlX = x;
          lastControlY = y;
          break;

        case 'H':
          final x = nextNumber();
          path.lineTo(x, currentY);
          currentX = x;
          lastControlX = x;
          break;

        case 'h':
          final dx = nextNumber();
          final x = currentX + dx;
          path.lineTo(x, currentY);
          currentX = x;
          lastControlX = x;
          break;

        case 'V':
          final y = nextNumber();
          path.lineTo(currentX, y);
          currentY = y;
          lastControlY = y;
          break;

        case 'v':
          final dy = nextNumber();
          final y = currentY + dy;
          path.lineTo(currentX, y);
          currentY = y;
          lastControlY = y;
          break;

        case 'C':
          final x1 = nextNumber();
          final y1 = nextNumber();
          final x2 = nextNumber();
          final y2 = nextNumber();
          final x = nextNumber();
          final y = nextNumber();
          path.cubicTo(x1, y1, x2, y2, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x2;
          lastControlY = y2;
          break;

        case 'c':
          final dx1 = nextNumber();
          final dy1 = nextNumber();
          final dx2 = nextNumber();
          final dy2 = nextNumber();
          final dx = nextNumber();
          final dy = nextNumber();
          final x1 = currentX + dx1;
          final y1 = currentY + dy1;
          final x2 = currentX + dx2;
          final y2 = currentY + dy2;
          final x = currentX + dx;
          final y = currentY + dy;
          path.cubicTo(x1, y1, x2, y2, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x2;
          lastControlY = y2;
          break;

        case 'S':
          final x2 = nextNumber();
          final y2 = nextNumber();
          final x = nextNumber();
          final y = nextNumber();
          final x1 = 2 * currentX - lastControlX;
          final y1 = 2 * currentY - lastControlY;
          path.cubicTo(x1, y1, x2, y2, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x2;
          lastControlY = y2;
          break;

        case 's':
          final dx2 = nextNumber();
          final dy2 = nextNumber();
          final dx = nextNumber();
          final dy = nextNumber();
          final x1 = 2 * currentX - lastControlX;
          final y1 = 2 * currentY - lastControlY;
          final x2 = currentX + dx2;
          final y2 = currentY + dy2;
          final x = currentX + dx;
          final y = currentY + dy;
          path.cubicTo(x1, y1, x2, y2, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x2;
          lastControlY = y2;
          break;

        case 'Q':
          final x1 = nextNumber();
          final y1 = nextNumber();
          final x = nextNumber();
          final y = nextNumber();
          path.quadraticBezierTo(x1, y1, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x1;
          lastControlY = y1;
          break;

        case 'q':
          final dx1 = nextNumber();
          final dy1 = nextNumber();
          final dx = nextNumber();
          final dy = nextNumber();
          final x1 = currentX + dx1;
          final y1 = currentY + dy1;
          final x = currentX + dx;
          final y = currentY + dy;
          path.quadraticBezierTo(x1, y1, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x1;
          lastControlY = y1;
          break;

        case 'T':
          final x = nextNumber();
          final y = nextNumber();
          final x1 = 2 * currentX - lastControlX;
          final y1 = 2 * currentY - lastControlY;
          path.quadraticBezierTo(x1, y1, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x1;
          lastControlY = y1;
          break;

        case 't':
          final dx = nextNumber();
          final dy = nextNumber();
          final x = currentX + dx;
          final y = currentY + dy;
          final x1 = 2 * currentX - lastControlX;
          final y1 = 2 * currentY - lastControlY;
          path.quadraticBezierTo(x1, y1, x, y);
          currentX = x;
          currentY = y;
          lastControlX = x1;
          lastControlY = y1;
          break;

        case 'Z':
        case 'z':
          path.close();
          currentX = startX;
          currentY = startY;
          lastControlX = startX;
          lastControlY = startY;
          break;

        default:
          index++;
          break;
      }

      // Se não houver novos números e o comando esperar repetições, avança
      if (!hasNextNumber() &&
          index < tokens.length &&
          !RegExp(r'^[MmLlHhVvCcSsQqTtAaZz]$').hasMatch(tokens[index])) {
        index++;
      }
    }

    return path;
  }
}

class _SvgPathPainter extends CustomPainter {
  final Path path;
  final Color fillColor;
  final Color strokeColor;
  final double strokeWidth;

  const _SvgPathPainter({
    required this.path,
    required this.fillColor,
    required this.strokeColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = path.getBounds();
    if (bounds.isEmpty || bounds.width <= 0 || bounds.height <= 0) {
      return;
    }

    const padding = 12.0;
    final availableWidth = math.max(1.0, size.width - padding * 2);
    final availableHeight = math.max(1.0, size.height - padding * 2);

    final scaleX = availableWidth / bounds.width;
    final scaleY = availableHeight / bounds.height;
    final scale = math.min(scaleX, scaleY);

    canvas.save();

    // Centraliza o desenho no canvas
    final targetCenterX = size.width / 2;
    final targetCenterY = size.height / 2;
    final boundsCenterX = bounds.left + bounds.width / 2;
    final boundsCenterY = bounds.top + bounds.height / 2;

    canvas.translate(targetCenterX, targetCenterY);
    canvas.scale(scale);
    canvas.translate(-boundsCenterX, -boundsCenterY);

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SvgPathPainter oldDelegate) {
    return oldDelegate.path != path ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
