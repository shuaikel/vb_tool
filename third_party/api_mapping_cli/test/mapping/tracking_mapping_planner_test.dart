import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  test(
      'initialization imports only non-empty names and planner namespaces app_id',
      () {
    final rows = <SensorTemplateRow>[
      const SensorTemplateRow(
          rowNumber: 2,
          dataType: SensorDataType.eventProperty,
          reportName: 'app_id',
          importedAppKey: null,
          importedLocalName: null),
      const SensorTemplateRow(
          rowNumber: 3,
          dataType: SensorDataType.userProperty,
          reportName: 'app_id',
          importedAppKey: null,
          importedLocalName: null),
    ];
    final lock = const TrackingLockInitializer()
        .sensor(app: 'sample', appVersion: '1', namingSeed: 'seed', rows: rows);
    expect(lock.mappings, isEmpty);
    final plan = const TrackingMappingPlanner().plan(
      config: _config(),
      sensorRows: rows,
      backendTrackRows: _backendRows,
      sensorLock: lock,
      backendTrackLock: const TrackingLockInitializer().backendTrack(
          app: 'sample',
          appVersion: '1',
          namingSeed: 'seed',
          rows: _backendRows),
    );
    expect(plan.sensorMappings[0].entry.localName, startsWith('s_'));
    expect(plan.sensorMappings[0].entry.localName,
        isNot(plan.sensorMappings[1].entry.localName));
    expect(plan.backendTrackMappings.single.entry.localName, startsWith('t_'));
  });

  test(
      'changing a prefix retains locks while naming a new row with the new prefix',
      () {
    final firstRows = <SensorTemplateRow>[
      const SensorTemplateRow(
          rowNumber: 2,
          dataType: SensorDataType.event,
          reportName: 'open',
          importedAppKey: null,
          importedLocalName: null)
    ];
    final initialLock = const TrackingLockInitializer().sensor(
        app: 'sample', appVersion: '1', namingSeed: 'seed', rows: firstRows);
    final backendLock = const TrackingLockInitializer().backendTrack(
        app: 'sample', appVersion: '1', namingSeed: 'seed', rows: _backendRows);
    final initial = const TrackingMappingPlanner().plan(
        config: _config(),
        sensorRows: firstRows,
        backendTrackRows: _backendRows,
        sensorLock: initialLock,
        backendTrackLock: backendLock);
    final expanded = <SensorTemplateRow>[
      ...firstRows,
      const SensorTemplateRow(
          rowNumber: 3,
          dataType: SensorDataType.event,
          reportName: 'close',
          importedAppKey: null,
          importedLocalName: null)
    ];
    final changed = const TrackingMappingPlanner().plan(
        config: _config(sensorPrefix: 'q_'),
        sensorRows: expanded,
        backendTrackRows: _backendRows,
        sensorLock: initial.sensorLock,
        backendTrackLock: initial.backendTrackLock);
    expect(changed.sensorMappings.first.entry.localName,
        initial.sensorMappings.first.entry.localName);
    expect(changed.sensorMappings.last.entry.localName, startsWith('q_'));
  });

  test('rejects blank app key, lock mutation and imported app-key mismatch',
      () {
    final row = const SensorTemplateRow(
        rowNumber: 2,
        dataType: SensorDataType.event,
        reportName: 'open',
        importedAppKey: null,
        importedLocalName: null);
    final lock = const TrackingLockInitializer().sensor(
        app: 'sample',
        appVersion: '1',
        namingSeed: 'seed',
        rows: <SensorTemplateRow>[row]);
    final backendLock = const TrackingLockInitializer().backendTrack(
        app: 'sample', appVersion: '1', namingSeed: 'seed', rows: _backendRows);
    expect(
        () => const TrackingMappingPlanner().plan(
            config: _config(appKey: ''),
            sensorRows: <SensorTemplateRow>[row],
            backendTrackRows: _backendRows,
            sensorLock: lock,
            backendTrackLock: backendLock),
        throwsA(isA<ToolFailure>()
            .having((e) => e.code, 'code', 'app.app_key.empty')));
    final imported = const SensorTemplateRow(
        rowNumber: 2,
        dataType: SensorDataType.event,
        reportName: 'open',
        importedAppKey: 'other',
        importedLocalName: 's_manual');
    expect(
        () => const TrackingMappingPlanner().plan(
            config: _config(),
            sensorRows: <SensorTemplateRow>[imported],
            backendTrackRows: _backendRows,
            sensorLock: lock,
            backendTrackLock: backendLock),
        throwsA(isA<ToolFailure>()
            .having((e) => e.code, 'code', 'tracking.app_key.mismatch')));
  });
}

final _backendRows = <BackendTrackTemplateRow>[
  const BackendTrackTemplateRow(
      rowNumber: 2,
      importedAppKey: null,
      importedLocalName: null,
      reportEventId: '9000000135')
];

AppConfig _config({String sensorPrefix = 's_', String appKey = 'app-key'}) =>
    AppConfig(
      schemaVersion: 1,
      app: 'sample',
      appVersion: '1',
      appKey: appKey,
      namingSeed: 'seed',
      templatePath: 'tool/template.csv',
      generation: const DartGenerationConfig(
          dartOutput: 'lib/api.dart',
          classPrefix: 'Sample',
          classSuffix: 'Parameters',
          mappedNameMember: 'apiName'),
      sensorMapping: SensorMappingConfig(
          localNamePrefix: sensorPrefix,
          dartOutput: 'lib/sensor.dart',
          eventClassName: 'Events',
          eventPropertyClassName: 'Properties',
          userPropertyClassName: 'Users'),
      backendTrackMapping: const BackendTrackMappingConfig(
          localNamePrefix: 't_',
          dartOutput: 'lib/backend.dart',
          eventClassName: 'BackendEvents'),
      endpoints: const <AppEndpointConfig>[],
      legacySharedAliases: const <String, Set<String>>{},
    );
