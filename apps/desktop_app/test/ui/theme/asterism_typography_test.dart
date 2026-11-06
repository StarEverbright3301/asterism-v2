import 'package:desktop_app/theme/asterism_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Valida que AsterismTokens configura Inter e JetBrains Mono no ThemeData',
      (tester) async {
    final darkTheme = AsterismTokens.buildTheme(Brightness.dark);
    final lightTheme = AsterismTokens.buildTheme(Brightness.light);

    expect(darkTheme.textTheme.bodyMedium?.fontFamily, contains('Inter'));
    expect(lightTheme.textTheme.bodyMedium?.fontFamily, contains('Inter'));
    expect(AsterismTokens.fontFamily, 'Inter');
    expect(AsterismTokens.monoFontFamily, 'JetBrains Mono');

    final monoStyle = AsterismTokens.mono(fontSize: 12.0);
    expect(monoStyle.fontFamily, contains('JetBrainsMono'));
  });
}
