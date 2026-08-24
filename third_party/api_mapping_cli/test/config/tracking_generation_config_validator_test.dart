import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('TrackingGenerationConfigValidator', () {
    test('accepts independently configured tracking names and paths', () {
      expect(
        () => const TrackingGenerationConfigValidator().validate(
          _config(),
          sourceName: 'app.yaml',
        ),
        returnsNormally,
      );
    });

    test('rejects a prefix which cannot compose a Dart identifier', () {
      expectFailure(
          _config(sensorPrefix: '9bad'), 'app.tracking.prefix.invalid');
    });

    test('rejects tracking class names reused across domains', () {
      expectFailure(
        _config(backendEventClassName: 'SampleSensorEvents'),
        'app.tracking.class_name.duplicate',
      );
    });

    test('rejects normalized output path collisions', () {
      expectFailure(
        _config(sensorOutput: 'lib/generated/./api.g.dart'),
        'app.tracking.dart_output.duplicate',
      );
    });
  });
}

void expectFailure(AppConfig config, String code) {
  expect(
    () => const TrackingGenerationConfigValidator().validate(
      config,
      sourceName: 'app.yaml',
    ),
    throwsA(
      isA<ToolFailure>().having((failure) => failure.code, 'code', code),
    ),
  );
}

AppConfig _config({
  String sensorPrefix = 's_',
  String sensorOutput = 'lib/generated/sensor.g.dart',
  String backendEventClassName = 'SampleBackendTrackEvents',
}) {
  return AppConfig(
    schemaVersion: 1,
    app: 'sample',
    appVersion: '1.0.0',
    appKey: '',
    namingSeed: 'fixed-seed',
    templatePath: 'tool/api_mapping/parameter_template.csv',
    generation: const DartGenerationConfig(
      dartOutput: 'lib/generated/api.g.dart',
      classPrefix: 'Sample',
      classSuffix: 'Parameters',
      mappedNameMember: 'apiName',
    ),
    sensorMapping: SensorMappingConfig(
      localNamePrefix: sensorPrefix,
      dartOutput: sensorOutput,
      eventClassName: 'SampleSensorEvents',
      eventPropertyClassName: 'SampleSensorEventProperties',
      userPropertyClassName: 'SampleSensorUserProperties',
    ),
    backendTrackMapping: BackendTrackMappingConfig(
      localNamePrefix: 't_',
      dartOutput: 'lib/generated/backend_track.g.dart',
      eventClassName: backendEventClassName,
    ),
    endpoints: const <AppEndpointConfig>[],
    legacySharedAliases: const <String, Set<String>>{},
  );
}
