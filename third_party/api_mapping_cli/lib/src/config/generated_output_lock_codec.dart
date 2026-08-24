import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../errors/tool_failure.dart';
import '../model/generated_output_lock.dart';
import 'dart_generation_config_validator.dart';

final class GeneratedOutputLockCodec {
  const GeneratedOutputLockCodec();

  GeneratedOutputLock parse(
    String yamlText, {
    required String sourceName,
  }) {
    final document = loadYaml(yamlText);
    if (document is! YamlMap || document['schemaVersion'] != 1) {
      throw ToolFailure(
        code: 'generated_output_lock.schema.unsupported',
        message: 'Only generated output lock schema version 1 is supported.',
        details: <String, Object?>{'sourceName': sourceName},
      );
    }
    final outputs = document['outputs'];
    if (outputs is! YamlMap) {
      throw ToolFailure(
        code: 'generated_output_lock.outputs.missing',
        message: 'The generated output lock outputs must be a YAML mapping.',
        details: <String, Object?>{'sourceName': sourceName},
      );
    }
    final apiDartOutput = _requireOutput(outputs['api'], sourceName);
    final sensorDartOutput = _requireOutput(outputs['sensor'], sourceName);
    final backendTrackDartOutput = _requireOutput(
      outputs['backendTrack'],
      sourceName,
    );
    const validator = DartGenerationConfigValidator();
    validator.validateOutputPath(apiDartOutput, sourceName: sourceName);
    validator.validateOutputPath(sensorDartOutput, sourceName: sourceName);
    validator.validateOutputPath(backendTrackDartOutput,
        sourceName: sourceName);
    final normalized = <String>{
      p.normalize(apiDartOutput),
      p.normalize(sensorDartOutput),
      p.normalize(backendTrackDartOutput),
    };
    if (normalized.length != 3) {
      throw ToolFailure(
        code: 'generated_output_lock.path.duplicate',
        message: 'Generated output lock paths must be distinct.',
        details: <String, Object?>{'sourceName': sourceName},
      );
    }
    return GeneratedOutputLock(
      schemaVersion: 1,
      apiDartOutput: apiDartOutput,
      sensorDartOutput: sensorDartOutput,
      backendTrackDartOutput: backendTrackDartOutput,
    );
  }

  String encode(GeneratedOutputLock lock) {
    return 'schemaVersion: ${lock.schemaVersion}\n'
        'outputs:\n'
        '  api: ${jsonEncode(lock.apiDartOutput)}\n'
        '  sensor: ${jsonEncode(lock.sensorDartOutput)}\n'
        '  backendTrack: ${jsonEncode(lock.backendTrackDartOutput)}\n';
  }

  String _requireOutput(Object? value, String sourceName) {
    if (value is! String || value.trim().isEmpty) {
      throw ToolFailure(
        code: 'generated_output_lock.dart_output.empty',
        message: 'The generated output lock Dart path must be non-empty.',
        details: <String, Object?>{'sourceName': sourceName},
      );
    }
    return value;
  }
}
