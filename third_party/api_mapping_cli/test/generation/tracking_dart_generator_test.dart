import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('TrackingDartGenerator', () {
    test('generates configured sensor constant classes in template order', () {
      final source = const TrackingDartGenerator().generateSensor(
        _plan(),
        _sensorConfig,
      );

      expect(source,
          File('test/goldens/sensor_mapping.g.dart').readAsStringSync());
      expect(source, contains('abstract final class SampleSensorEvents'));
      expect(source, contains('abstract final class SampleEventProperties'));
      expect(source, contains('abstract final class SampleUserProperties'));
      expect(source.indexOf('s_event'), lessThan(source.indexOf('s_property')));
      expect(source, contains('Attribution* /\\nnext'));
      expect(source, isNot(contains('Map<')));
    });

    test('generates configured backend tracking constants', () {
      final source = const TrackingDartGenerator().generateBackendTrack(
        _plan(),
        _backendConfig,
      );

      expect(
        source,
        File('test/goldens/backend_track_mapping.g.dart').readAsStringSync(),
      );
      expect(source, contains('abstract final class SampleBackendEvents'));
      expect(source, contains('后台埋点上报事件 ID：9000000135。'));
    });

    test('emits empty sensor groups to keep the configured API stable', () {
      final plan = _plan(sensorMappings: <ResolvedSensorMapping>[
        _sensor(SensorDataType.event, 'Only', 's_only'),
      ]);

      final source = const TrackingDartGenerator().generateSensor(
        plan,
        _sensorConfig,
      );

      expect(
          source, contains('abstract final class SampleEventProperties {\n}'));
      expect(
          source, contains('abstract final class SampleUserProperties {\n}'));
    });
  });
}

const _sensorConfig = SensorMappingConfig(
  localNamePrefix: 's_',
  dartOutput: 'lib/generated/sensor_mapping.g.dart',
  eventClassName: 'SampleSensorEvents',
  eventPropertyClassName: 'SampleEventProperties',
  userPropertyClassName: 'SampleUserProperties',
);

const _backendConfig = BackendTrackMappingConfig(
  localNamePrefix: 't_',
  dartOutput: 'lib/generated/backend_track_mapping.g.dart',
  eventClassName: 'SampleBackendEvents',
);

TrackingMappingPlan _plan({List<ResolvedSensorMapping>? sensorMappings}) {
  final sensors = sensorMappings ??
      <ResolvedSensorMapping>[
        _sensor(SensorDataType.event, 'Attribution*/\nnext', 's_event'),
        _sensor(SensorDataType.eventProperty, 'app_id', 's_property'),
        _sensor(SensorDataType.userProperty, 'app_id', 's_user_property'),
      ];
  const backend = ResolvedBackendTrackMapping(
    row: BackendTrackTemplateRow(
      rowNumber: 2,
      importedAppKey: null,
      importedLocalName: null,
      reportEventId: '9000000135',
    ),
    entry: TrackingMappingEntry(
      localName: 't_event',
      introducedIn: '1.0.0',
      source: MappingSource.generated,
      retained: true,
    ),
  );
  return TrackingMappingPlan(
    sensorLock: SensorMappingLock(
      schemaVersion: 1,
      app: 'sample',
      seedFingerprint: 'sha256:test',
      mappings: <SensorMappingIdentity, TrackingMappingEntry>{
        for (final item in sensors) item.row.identity: item.entry,
      },
    ),
    backendTrackLock: BackendTrackMappingLock(
      schemaVersion: 1,
      app: 'sample',
      seedFingerprint: 'sha256:test',
      events: <String, TrackingMappingEntry>{'9000000135': backend.entry},
    ),
    sensorMappings: sensors,
    backendTrackMappings: const <ResolvedBackendTrackMapping>[backend],
    newSensorIdentities: const <SensorMappingIdentity>{},
    newBackendTrackIds: const <String>{},
    retainedSensorIdentities: const <SensorMappingIdentity>{},
    retainedBackendTrackIds: const <String>{},
  );
}

ResolvedSensorMapping _sensor(
  SensorDataType dataType,
  String reportName,
  String localName,
) =>
    ResolvedSensorMapping(
      row: SensorTemplateRow(
        rowNumber: 2,
        dataType: dataType,
        reportName: reportName,
        importedAppKey: null,
        importedLocalName: null,
      ),
      entry: TrackingMappingEntry(
        localName: localName,
        introducedIn: '1.0.0',
        source: MappingSource.generated,
        retained: true,
      ),
    );
