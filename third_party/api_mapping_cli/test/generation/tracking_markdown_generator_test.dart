import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('TrackingMarkdownGenerator', () {
    test('generates sensor mappings and retained history golden', () {
      final markdown =
          const TrackingMarkdownGenerator().generateSensor(_plan());

      expect(markdown,
          File('test/goldens/generated_sensor_docs.md').readAsStringSync());
      expect(markdown, contains('## 保留的历史映射'));
      expect(markdown, contains(r'name\|pipe\\slash<br>next'));
    });

    test('generates backend mappings and retained history golden', () {
      final markdown =
          const TrackingMarkdownGenerator().generateBackendTrack(_plan());

      expect(
          markdown,
          File('test/goldens/generated_backend_track_docs.md')
              .readAsStringSync());
      expect(markdown, contains('| 上报事件 ID | 本地命名 | 来源 | 引入版本 |'));
    });
  });
}

TrackingMappingPlan _plan() {
  const activeSensor = ResolvedSensorMapping(
    row: SensorTemplateRow(
      rowNumber: 2,
      dataType: SensorDataType.eventProperty,
      reportName: 'name|pipe\\slash\nnext',
      importedAppKey: null,
      importedLocalName: null,
    ),
    entry: TrackingMappingEntry(
      localName: 's_active',
      introducedIn: '1.0.0',
      source: MappingSource.generated,
      retained: true,
    ),
  );
  const activeBackend = ResolvedBackendTrackMapping(
    row: BackendTrackTemplateRow(
      rowNumber: 2,
      importedAppKey: null,
      importedLocalName: null,
      reportEventId: '9000000135',
    ),
    entry: TrackingMappingEntry(
      localName: 't_active',
      introducedIn: '1.0.0',
      source: MappingSource.generated,
      retained: true,
    ),
  );
  const retainedSensorIdentity = SensorMappingIdentity(
    dataType: SensorDataType.userProperty,
    reportName: 'old_name',
  );
  return TrackingMappingPlan(
    sensorLock: SensorMappingLock(
      schemaVersion: 1,
      app: 'sample',
      seedFingerprint: 'sha256:test',
      mappings: <SensorMappingIdentity, TrackingMappingEntry>{
        activeSensor.row.identity: activeSensor.entry,
        retainedSensorIdentity: TrackingMappingEntry(
          localName: 's_history',
          introducedIn: '0.9.0',
          source: MappingSource.imported,
          retained: true,
        ),
      },
    ),
    backendTrackLock: BackendTrackMappingLock(
      schemaVersion: 1,
      app: 'sample',
      seedFingerprint: 'sha256:test',
      events: <String, TrackingMappingEntry>{
        '9000000135': activeBackend.entry,
        '2000000008': TrackingMappingEntry(
          localName: 't_history',
          introducedIn: '0.9.0',
          source: MappingSource.imported,
          retained: true,
        ),
      },
    ),
    sensorMappings: const <ResolvedSensorMapping>[activeSensor],
    backendTrackMappings: const <ResolvedBackendTrackMapping>[activeBackend],
    newSensorIdentities: const <SensorMappingIdentity>{},
    newBackendTrackIds: const <String>{},
    retainedSensorIdentities: <SensorMappingIdentity>{retainedSensorIdentity},
    retainedBackendTrackIds: const <String>{'2000000008'},
  );
}
