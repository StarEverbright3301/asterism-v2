import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta de cores do Molde de Design ("Asterism Core — Workspace Shell").
@immutable
class AsterismPalette {
  final Brightness brightness;
  final Color bg;
  final Color surface;
  final Color panel;
  final Color border;
  final Color selected;
  final Color fg;
  final Color muted;
  final Color accent;
  final Color accentText;
  final Color cyan;
  final Color emerald;

  const AsterismPalette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.panel,
    required this.border,
    required this.selected,
    required this.fg,
    required this.muted,
    required this.accent,
    required this.accentText,
    required this.cyan,
    required this.emerald,
  });

  bool get isDark => brightness == Brightness.dark;
}

/// Tokens visuais centralizados do Asterism 2.0 (cores, tipografia e temas).
class AsterismTokens {
  const AsterismTokens._();

  static const String fontFamily = 'Inter';
  static const String monoFontFamily = 'JetBrains Mono';
  static const List<String> fontFamilyFallback = [
    'Segoe UI',
    'Roboto',
    'sans-serif',
  ];
  static const List<String> monoFontFamilyFallback = [
    'Consolas',
    'Cascadia Mono',
    'monospace',
  ];

  static const AsterismPalette dark = AsterismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF09090B),
    surface: Color(0xFF121214),
    panel: Color(0xFF18181B),
    border: Color(0xFF27272A),
    selected: Color(0xFF27272A),
    fg: Color(0xFFFAFAFA),
    muted: Color(0xFFA1A1AA),
    accent: Color(0xFF8B5CF6),
    accentText: Color(0xFFC4B5FD),
    cyan: Color(0xFF22D3EE),
    emerald: Color(0xFF34D399),
  );

  static const AsterismPalette light = AsterismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFFAFAFA),
    surface: Color(0xFFFFFFFF),
    panel: Color(0xFFF4F4F5),
    border: Color(0xFFE4E4E7),
    selected: Color(0xFFE4E4E7),
    fg: Color(0xFF18181B),
    muted: Color(0xFF52525B),
    accent: Color(0xFF7C3AED),
    accentText: Color(0xFF6D28D9),
    cyan: Color(0xFF0891B2),
    emerald: Color(0xFF059669),
  );

  /// Retorna a [AsterismPalette] correspondente ao [Brightness] atual do contexto.
  static AsterismPalette of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return brightness == Brightness.dark ? dark : light;
  }

  /// Estilo monoespaçado oficial com [JetBrains Mono].
  static TextStyle mono({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Estilo sem serifa oficial com [Inter].
  static TextStyle sans({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Constrói o [ThemeData] completo do Asterism para [brightness].
  static ThemeData buildTheme(Brightness brightness) {
    final palette = brightness == Brightness.dark ? dark : light;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      surface: palette.surface,
    ).copyWith(
      primary: palette.accent,
      secondary: palette.cyan,
      tertiary: palette.emerald,
      surface: palette.surface,
      onSurface: palette.fg,
      outline: palette.border,
    );

    final rawTheme = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: palette.bg,
      colorScheme: baseScheme,
      dividerColor: palette.border,
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10.0),
          side: BorderSide(color: palette.border, width: 1.0),
        ),
      ),
    );

    final typography = GoogleFonts.interTextTheme(rawTheme.textTheme).apply(
      bodyColor: palette.fg,
      displayColor: palette.fg,
    );

    return rawTheme.copyWith(
      textTheme: typography,
    );
  }
}
