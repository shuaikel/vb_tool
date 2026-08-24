import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await CliRunner().run(arguments);
}
