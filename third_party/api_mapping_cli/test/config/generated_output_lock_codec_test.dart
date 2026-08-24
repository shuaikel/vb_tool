import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('GeneratedOutputLockCodec', () {
    test('round-trips all tracked Dart output paths', () {
      const codec = GeneratedOutputLockCodec();
      const lock = GeneratedOutputLock(
        schemaVersion: 1,
        apiDartOutput: 'lib/generated/api.g.dart',
        sensorDartOutput: 'lib/generated/sensor.g.dart',
        backendTrackDartOutput: 'lib/generated/backend.g.dart',
      );

      final parsed = codec.parse(
        codec.encode(lock),
        sourceName: 'generated_output.lock.yaml',
      );

      expect(parsed.schemaVersion, 1);
      expect(parsed.apiDartOutput, lock.apiDartOutput);
      expect(parsed.sensorDartOutput, lock.sensorDartOutput);
      expect(parsed.backendTrackDartOutput, lock.backendTrackDartOutput);
    });

    test('rejects a missing sensor output', () {
      expectFailure(
        '''schemaVersion: 1
outputs:
  api: "lib/generated/api.g.dart"
  backendTrack: "lib/generated/backend.g.dart"
''',
        'generated_output_lock.dart_output.empty',
      );
    });

    test('rejects an escaping tracked output path', () {
      expectFailure(
        '''schemaVersion: 1
outputs:
  api: "../outside.dart"
  sensor: "lib/generated/sensor.g.dart"
  backendTrack: "lib/generated/backend.g.dart"
''',
        'app.generation.dart_output.outside_project',
      );
    });

    test('rejects duplicate normalized output paths', () {
      expectFailure(
        '''schemaVersion: 1
outputs:
  api: "lib/generated/api.g.dart"
  sensor: "lib/generated/./api.g.dart"
  backendTrack: "lib/generated/backend.g.dart"
''',
        'generated_output_lock.path.duplicate',
      );
    });
  });
}

void expectFailure(String yaml, String code) {
  expect(
    () => const GeneratedOutputLockCodec().parse(
      yaml,
      sourceName: 'generated_output.lock.yaml',
    ),
    throwsA(
      isA<ToolFailure>().having((failure) => failure.code, 'code', code),
    ),
  );
}
