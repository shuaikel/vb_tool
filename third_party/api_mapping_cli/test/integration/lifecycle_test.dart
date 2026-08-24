import 'dart:convert';
import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  final contracts =
      Directory(p.join(Directory.current.path, 'test/fixtures/contracts')).path;

  test('runs the complete three-domain lifecycle for independent Apps',
      () async {
    final appA = await _initializeApp(
        'consumer_app_a', 'consumer-a-key', 'consumer-a-seed', contracts);
    final appB = await _initializeApp(
        'consumer_app_b', 'consumer-b-key', 'consumer-b-seed', contracts);

    final firstA = await _syncAndRead(appA, contracts);
    final firstB = await _syncAndRead(appB, contracts);
    expect(firstA.sensor.mappings, hasLength(109));
    expect(firstA.backend.events, hasLength(4));
    expect(firstB.sensor.mappings, hasLength(109));
    expect(firstB.backend.events, hasLength(4));

    final eventAppId = const SensorMappingIdentity(
      dataType: SensorDataType.eventProperty,
      reportName: 'app_id',
    );
    final userAppId = const SensorMappingIdentity(
      dataType: SensorDataType.userProperty,
      reportName: 'app_id',
    );
    expect(firstA.sensor.mappings[eventAppId]!.localName,
        isNot(firstA.sensor.mappings[userAppId]!.localName));
    expect(firstA.sensor.mappings[eventAppId]!.localName,
        isNot(firstB.sensor.mappings[eventAppId]!.localName));

    for (final item in <_ProjectState>[appA, appB]) {
      await _appendSensorRow(item.project);
      await _appendBackendRow(item.project);
      await _setVersion(item.project, '1.1.0');
    }
    final secondA = await _syncAndRead(appA, contracts);
    final secondB = await _syncAndRead(appB, contracts);
    for (final pair in <(_LockState, _LockState)>[
      (firstA, secondA),
      (firstB, secondB),
    ]) {
      expect(pair.$2.sensor.mappings, hasLength(110));
      expect(pair.$2.backend.events, hasLength(5));
      for (final entry in pair.$1.sensor.mappings.entries) {
        expect(pair.$2.sensor.mappings[entry.key]!.localName,
            entry.value.localName);
      }
      for (final entry in pair.$1.backend.events.entries) {
        expect(pair.$2.backend.events[entry.key]!.localName,
            entry.value.localName);
      }
    }

    await _expectWorkbookKeys(appA.project, 'consumer-a-key');
    await _expectWorkbookKeys(appB.project, 'consumer-b-key');
    for (final item in <_ProjectState>[appA, appB]) {
      final check = await CheckWorkflow().run(CheckRequest(
        projectRoot: item.project.path,
        contractDirectory: contracts,
      ));
      expect(check.isClean, isTrue);
    }
  });
}

Future<_ProjectState> _initializeApp(
  String app,
  String appKey,
  String seed,
  String contracts,
) async {
  final project = await Directory.systemTemp.createTemp('api_mapping_$app');
  addTearDown(() => project.delete(recursive: true));
  final runner = CliRunner(
    projectRoot: project.path,
    stdout: StringBuffer(),
    stderr: StringBuffer(),
  );
  expect(
      await runner.run(<String>[
        'init',
        '--app',
        app,
        '--version',
        '1.0.0',
        '--seed',
        seed,
        '--dart-output',
        'lib/generated/api_parameters.g.dart',
        '--class-prefix',
        app == 'consumer_app_a' ? 'ConsumerA' : 'ConsumerB',
        '--class-suffix',
        'RequestParameters',
        '--mapped-name-member',
        'apiName',
      ]),
      0);
  final config =
      File(p.join(project.path, 'tool/api_mapping/app_contract.yaml'));
  await config.writeAsString((await config.readAsString())
      .replaceFirst('appKey: ""', 'appKey: "$appKey"')
      .replaceFirst('endpoints: []', '''endpoints:
  - contract: "interface_a.yaml"
    mappedName: "login"'''));
  return _ProjectState(project);
}

Future<_LockState> _syncAndRead(_ProjectState state, String contracts) async {
  await SyncWorkflow().sync(
    SyncRequest(projectRoot: state.project.path, contractDirectory: contracts),
  );
  final base = p.join(state.project.path, 'tool/api_mapping');
  return _LockState(
    const SensorMappingLockCodec().parse(
      await File(p.join(base, 'sensor_mapping.lock.yaml')).readAsString(),
      sourceName: 'sensor',
    ),
    const BackendTrackMappingLockCodec().parse(
      await File(p.join(base, 'backend_track_mapping.lock.yaml'))
          .readAsString(),
      sourceName: 'backend',
    ),
  );
}

Future<void> _setVersion(Directory project, String version) async {
  final file = File(p.join(project.path, 'tool/api_mapping/app_contract.yaml'));
  await file.writeAsString((await file.readAsString())
      .replaceFirst('appVersion: "1.0.0"', 'appVersion: "$version"'));
}

Future<void> _appendSensorRow(Directory project) => _appendRow(
      File(p.join(project.path, SyncWorkflow.sensorTemplatePath)),
      '<row r="111"><c r="A111" t="inlineStr"><is><t></t></is></c><c r="B111" t="inlineStr"><is><t>事件属性</t></is></c><c r="C111" t="inlineStr"><is><t></t></is></c><c r="D111" t="inlineStr"><is><t>lifecycle_sensor_extra</t></is></c></row>',
    );

Future<void> _appendBackendRow(Directory project) => _appendRow(
      File(p.join(project.path, SyncWorkflow.backendTrackTemplatePath)),
      '<row r="6"><c r="A6" t="inlineStr"><is><t></t></is></c><c r="B6" t="inlineStr"><is><t></t></is></c><c r="C6"><v>9000000999</v></c></row>',
    );

Future<void> _appendRow(File file, String row) async {
  final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
  final rebuilt = Archive();
  for (final entry in archive) {
    if (!entry.isFile || entry.name != 'xl/worksheets/sheet1.xml') {
      rebuilt.add(entry);
      continue;
    }
    final xml = utf8.decode(entry.readBytes()!);
    rebuilt.add(ArchiveFile.bytes(entry.name,
        utf8.encode(xml.replaceFirst('</sheetData>', '$row</sheetData>'))));
  }
  await file.writeAsBytes(
      ZipEncoder().encodeBytes(rebuilt, modified: DateTime.utc(1980, 1, 1)));
}

Future<void> _expectWorkbookKeys(Directory project, String appKey) async {
  final sensor = SensorMappingWorkbook.parse(
    await File(p.join(project.path, SyncWorkflow.fullSensorMappingPath))
        .readAsBytes(),
    sourceName: 'sensor',
  );
  final backend = BackendTrackMappingWorkbook.parse(
    await File(p.join(project.path, SyncWorkflow.fullBackendTrackMappingPath))
        .readAsBytes(),
    sourceName: 'backend',
  );
  expect(sensor.rows.map((row) => row.importedAppKey).toSet(), {appKey});
  expect(backend.rows.map((row) => row.importedAppKey).toSet(), {appKey});
}

final class _ProjectState {
  const _ProjectState(this.project);
  final Directory project;
}

final class _LockState {
  const _LockState(this.sensor, this.backend);
  final SensorMappingLock sensor;
  final BackendTrackMappingLock backend;
}
