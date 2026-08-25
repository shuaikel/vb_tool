import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

import '../support/tracking_fixture.dart';

void main() {
  group('SyncWorkflow', () {
    late Directory project;
    late SyncRequest request;

    setUp(() async {
      project = await Directory.systemTemp.createTemp('api_mapping_sync_test_');
      await writeTrackingConsumerProject(project);
      request = SyncRequest(
          projectRoot: project.path,
          contractDirectory: 'tool/api_mapping/contracts');
    });
    tearDown(() => project.delete(recursive: true));

    test('builds a complete deterministic bundle without writing', () async {
      final before = await File(
              '${project.path}/tool/api_mapping/parameter_alias.lock.yaml')
          .readAsBytes();
      final first = await SyncWorkflow().build(request);
      final second = await SyncWorkflow().build(request);
      expect(
          first.bundle.textFiles.keys,
          unorderedEquals(<String>[
            'tool/api_mapping/parameter_alias.lock.yaml',
            'tool/api_mapping/sensor_mapping.lock.yaml',
            'tool/api_mapping/backend_track_mapping.lock.yaml',
            'tool/api_mapping/generated_docs.md',
            'tool/api_mapping/generated_sensor_docs.md',
            'tool/api_mapping/generated_backend_track_docs.md',
            'tool/api_mapping/full_parameter_mapping.csv',
            'tool/api_mapping/change_report.md',
            'tool/api_mapping/generated_output.lock.yaml',
            'lib/generated/sample_api.g.dart',
            'lib/generated/sample_sensor.g.dart',
            'lib/generated/sample_backend.g.dart',
          ]));
      expect(
          first.bundle.binaryFiles.keys,
          unorderedEquals(<String>[
            SyncWorkflow.fullSensorMappingPath,
            SyncWorkflow.fullBackendTrackMappingPath,
          ]));
      expect(first.bundle.files, second.bundle.files);
      expect(
          await File(
                  '${project.path}/tool/api_mapping/parameter_alias.lock.yaml')
              .readAsBytes(),
          before);
      expect(
          await File('${project.path}/tool/api_mapping/generated_docs.md')
              .exists(),
          isFalse);
    });

    test('rejects an empty App key without writes', () async {
      final config = File('${project.path}/tool/api_mapping/app_contract.yaml');
      await config.writeAsString((await config.readAsString())
          .replaceFirst('appKey: "sample-app-key"', 'appKey: ""'));
      final writer = _RecordingWriter();
      await expectLater(
          SyncWorkflow(writer: writer).sync(request),
          throwsA(isA<ToolFailure>()
              .having((e) => e.code, 'code', 'app.app_key.empty')));
      expect(writer.calls, 0);
    });

    test('rejects a historical sensor snapshot mutation without writes',
        () async {
      await SyncWorkflow().sync(request);
      final file =
          File('${project.path}/tool/api_mapping/sensor_mapping.lock.yaml');
      final original = const SensorMappingLockCodec()
          .parse(await file.readAsString(), sourceName: file.path);
      final identity = original.mappings.keys.first;
      final entry = original.mappings[identity]!;
      await file.writeAsString(const SensorMappingLockCodec().encode(
        SensorMappingLock(
            schemaVersion: 1,
            app: original.app,
            seedFingerprint: original.seedFingerprint,
            mappings: <SensorMappingIdentity, TrackingMappingEntry>{
              ...original.mappings,
              identity: TrackingMappingEntry(
                  localName: 's_changed',
                  introducedIn: entry.introducedIn,
                  source: entry.source,
                  retained: true),
            }),
      ));
      final writer = _RecordingWriter();
      await expectLater(
          SyncWorkflow(writer: writer).sync(request),
          throwsA(isA<ToolFailure>()
              .having((e) => e.code, 'code', 'tracking_history.mutation')));
      expect(writer.calls, 0);
    });

    test('cleans changed sensor and backend output paths only when managed',
        () async {
      await SyncWorkflow().sync(request);
      final config = File('${project.path}/tool/api_mapping/app_contract.yaml');
      await config.writeAsString((await config.readAsString())
          .replaceFirst('lib/generated/sample_sensor.g.dart',
              'lib/generated/renamed_sensor.g.dart')
          .replaceFirst('lib/generated/sample_backend.g.dart',
              'lib/generated/renamed_backend.g.dart'));
      await SyncWorkflow().sync(request);
      expect(
          await File('${project.path}/lib/generated/sample_api.g.dart')
              .exists(),
          isTrue);
      expect(
          await File('${project.path}/lib/generated/sample_sensor.g.dart')
              .exists(),
          isFalse);
      expect(
          await File('${project.path}/lib/generated/sample_backend.g.dart')
              .exists(),
          isFalse);
      expect(
          await File('${project.path}/lib/generated/renamed_sensor.g.dart')
              .exists(),
          isTrue);
      final lock = const GeneratedOutputLockCodec().parse(
          await File('${project.path}/${SyncWorkflow.generatedOutputLockPath}')
              .readAsString(),
          sourceName: 'lock');
      expect(lock.sensorDartOutput, 'lib/generated/renamed_sensor.g.dart');
      expect(
          lock.backendTrackDartOutput, 'lib/generated/renamed_backend.g.dart');
    });

    test('replaces generated API definitions after an endpoint is removed',
        () async {
      final mapping = Directory('${project.path}/tool/api_mapping');
      await File('${mapping.path}/contracts/logout.yaml').writeAsString('''
schemaVersion: 1
endpoint: "logout"
description: "Logout endpoint"
verified: true
parameters:
  - standardName: "deviceId"
    dartType: "String"
    required: true
    description: "Device identifier"
    verified: true
''');
      final config = File('${mapping.path}/app_contract.yaml');
      await config.writeAsString((await config.readAsString()).replaceFirst(
        '  - contract: "login.yaml"\n    mappedName: "login"',
        '  - contract: "login.yaml"\n'
        '    mappedName: "login"\n'
        '  - contract: "logout.yaml"\n'
        '    mappedName: "logout"',
      ));

      await SyncWorkflow().sync(request);
      final output = File('${project.path}/lib/generated/sample_api.g.dart');
      expect(await output.readAsString(), contains('SampleLoginRequestParameters'));
      expect(await output.readAsString(), contains('SampleLogoutRequestParameters'));

      await config.writeAsString((await config.readAsString()).replaceFirst(
        '  - contract: "login.yaml"\n'
        '    mappedName: "login"\n',
        '',
      ));
      await SyncWorkflow().sync(request);

      final updatedOutput = await output.readAsString();
      expect(updatedOutput, isNot(contains('SampleLoginRequestParameters')));
      expect(updatedOutput, contains('SampleLogoutRequestParameters'));
    });

    test('refuses an unmarked previous tracking target without changes',
        () async {
      await SyncWorkflow().sync(request);
      final old = File('${project.path}/lib/generated/sample_sensor.g.dart');
      await old.writeAsString('void businessCode() {}\n');
      final config = File('${project.path}/tool/api_mapping/app_contract.yaml');
      await config.writeAsString((await config.readAsString()).replaceFirst(
          'lib/generated/sample_sensor.g.dart',
          'lib/generated/renamed_sensor.g.dart'));
      final before = await old.readAsBytes();
      await expectLater(
          SyncWorkflow().sync(request),
          throwsA(isA<ToolFailure>().having((e) => e.code, 'code',
              'generated_output_lock.target.unmanaged')));
      expect(await old.readAsBytes(), before);
    });
  });
}

final class _RecordingWriter implements ArtifactBundleWriter {
  var calls = 0;
  @override
  Future<void> write(String _, ArtifactBundle __) async => calls += 1;
}
