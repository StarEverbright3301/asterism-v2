import 'dart:io';

import 'package:asterism_cli/asterism_cli.dart';

Future<void> main(List<String> args) async {
  final runner = CliRunner();
  final exitCode = await runner.run(args);
  exit(exitCode);
}
