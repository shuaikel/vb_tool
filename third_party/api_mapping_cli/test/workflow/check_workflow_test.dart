import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

import '../support/tracking_fixture.dart';

void main() {
  group('CheckWorkflow', () {
    late Directory project;
    late CheckRequest request;
    setUp(() async {
      project =
          await Directory.systemTemp.createTemp('api_mapping_check_test_');
      await writeTrackingConsumerProject(project);
      await SyncWorkflow().sync(SyncRequest(
          projectRoot: project.path,
          contractDirectory: 'tool/api_mapping/contracts'));
      request = CheckRequest(
          projectRoot: project.path,
          contractDirectory: 'tool/api_mapping/contracts');
    });
    tearDown(() => project.delete(recursive: true));

    test('reports changed binary workbook and does not write', () async {
      final file =
          File('${project.path}/${SyncWorkflow.fullSensorMappingPath}');
      final bytes = await file.readAsBytes();
      bytes[0] ^= 1;
      await file.writeAsBytes(bytes);
      final before = await file.readAsBytes();
      final time = (await file.stat()).modified;
      final result = await CheckWorkflow().run(request);
      expect(
          result.differences,
          contains(const FileDifference(
              path: SyncWorkflow.fullSensorMappingPath,
              kind: DifferenceKind.changed)));
      expect(await file.readAsBytes(), before);
      expect((await file.stat()).modified, time);
    });

    test('reports a missing backend workbook', () async {
      await File('${project.path}/${SyncWorkflow.fullBackendTrackMappingPath}')
          .delete();
      final result = await CheckWorkflow().run(request);
      expect(
          result.differences,
          contains(const FileDifference(
              path: SyncWorkflow.fullBackendTrackMappingPath,
              kind: DifferenceKind.missing)));
    });

    test(
        'reports prior sensor Dart target as unexpected after a config path change',
        () async {
      final config = File('${project.path}/tool/api_mapping/app_contract.yaml');
      await config.writeAsString((await config.readAsString()).replaceFirst(
          'lib/generated/sample_sensor.g.dart',
          'lib/generated/renamed_sensor.g.dart'));
      final result = await CheckWorkflow().run(request);
      expect(
          result.differences,
          contains(const FileDifference(
              path: 'lib/generated/sample_sensor.g.dart',
              kind: DifferenceKind.unexpected)));
      expect(
          result.differences,
          contains(const FileDifference(
              path: 'lib/generated/renamed_sensor.g.dart',
              kind: DifferenceKind.missing)));
    });

    test('reports a clean complete project', () async {
      final result = await CheckWorkflow().run(request);
      expect(result.differences, isEmpty);
      expect(result.isClean, isTrue);
    });
  });
}
