import 'package:path/path.dart' as p;

import '../errors/tool_failure.dart';
import '../model/app_config.dart';
import 'dart_generation_config_validator.dart';

final class TrackingGenerationConfigValidator {
  const TrackingGenerationConfigValidator();

  void validate(AppConfig config, {required String sourceName}) {
    final sensor = config.sensorMapping;
    final backend = config.backendTrackMapping;
    _validatePrefix(
        sensor.localNamePrefix, 'sensorMapping.localNamePrefix', sourceName);
    _validatePrefix(
      backend.localNamePrefix,
      'backendTrackMapping.localNamePrefix',
      sourceName,
    );

    final identifiers = <String, String>{
      'sensorMapping.eventClassName': sensor.eventClassName,
      'sensorMapping.eventPropertyClassName': sensor.eventPropertyClassName,
      'sensorMapping.userPropertyClassName': sensor.userPropertyClassName,
      'backendTrackMapping.eventClassName': backend.eventClassName,
    };
    const identifierValidator = DartGenerationConfigValidator();
    for (final entry in identifiers.entries) {
      identifierValidator.validateIdentifier(
        entry.value,
        field: entry.key,
        sourceName: sourceName,
      );
    }
    if (identifiers.values.toSet().length != identifiers.length) {
      throw ToolFailure(
        code: 'app.tracking.class_name.duplicate',
        message: 'Tracking constant class names must be unique.',
        details: <String, Object?>{'sourceName': sourceName},
      );
    }

    identifierValidator.validateOutputPath(sensor.dartOutput,
        sourceName: sourceName);
    identifierValidator.validateOutputPath(backend.dartOutput,
        sourceName: sourceName);
    final paths = <String>[
      p.normalize(config.generation.dartOutput),
      p.normalize(sensor.dartOutput),
      p.normalize(backend.dartOutput),
    ];
    if (paths.toSet().length != paths.length) {
      throw ToolFailure(
        code: 'app.tracking.dart_output.duplicate',
        message: 'API and tracking Dart output paths must be distinct.',
        details: <String, Object?>{'sourceName': sourceName},
      );
    }
  }

  void _validatePrefix(String prefix, String field, String sourceName) {
    try {
      const DartGenerationConfigValidator().validateIdentifier(
        '${prefix}a',
        field: field,
        sourceName: sourceName,
      );
    } on ToolFailure catch (failure) {
      throw ToolFailure(
        code: 'app.tracking.prefix.invalid',
        message: 'Tracking local name prefixes must compose Dart identifiers.',
        details: failure.details,
      );
    }
  }
}
