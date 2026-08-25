import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

const _dartIdentifierPattern = r'[A-Za-z][A-Za-z0-9]{0,2}_[A-Za-z0-9]{6,12}';

void main() {
  test('creates deterministic import artifacts without compatibility approvals',
      () {
    final csvText =
        File('test/fixtures/legacy_template.csv').readAsStringSync();

    final artifacts = const InitWorkflow().plan(
      InitRequest(
        app: 'ai_listen',
        appVersion: '1.0.0',
        namingSeed: 'fixed-seed',
        templatePath: 'tool/api_mapping/parameter_template.csv',
        templateText: csvText,
        generation: _generation,
        sensorTemplateBytes: _sensorTemplateBytes,
        backendTrackTemplateBytes: _backendTemplateBytes,
        sensorMapping: _sensorMapping,
        backendTrackMapping: _backendTrackMapping,
      ),
    );

    expect(artifacts.config.app, 'ai_listen');
    expect(artifacts.config.endpoints, isEmpty);
    expect(artifacts.config.schemaVersion, 1);
    expect(artifacts.config.appKey, isEmpty);
    expect(artifacts.config.generation, same(_generation));
    expect(artifacts.config.legacySharedAliases, isEmpty);
    expect(artifacts.lock.seedFingerprint,
        'sha256:a76adeebd4a238b42161a8d8b52b8978df81fc96c50dc76ef302a9f7476df431');
    expect(artifacts.lock.parameters['appId']?.wireName, 'la_application_id');
    expect(artifacts.lock.parameters['appId']?.source, MappingSource.imported);
    expect(artifacts.lock.parameters['appId']?.retained, isTrue);
    expect(artifacts.lock.parameters.containsKey('token'), isFalse);
    expect(artifacts.reportMarkdown, contains('la_device_id'));
    expect(artifacts.reportMarkdown, contains('androidID'));
    expect(artifacts.reportMarkdown, contains('deviceId'));
    expect(artifacts.sensorLock.mappings, isEmpty);
    expect(artifacts.backendTrackLock.events, isEmpty);
    expect(artifacts.reportMarkdown, contains('Sensors Analytics'));
    expect(artifacts.reportMarkdown, contains('Backend tracking'));
    expect(artifacts.reportMarkdown, contains('app_contract.yaml'));
    expect(artifacts.reportMarkdown, contains('must be filled in manually'));
    expect(artifacts.reportMarkdown, contains('需由开发者手动填写'));
  });

  test('reports Dart compatibility identifiers for invalid imported wire names',
      () {
    final artifacts = const InitWorkflow().plan(
      InitRequest(
        app: 'ai_listen',
        appVersion: '1.0.0',
        namingSeed: 'fixed-seed',
        templatePath: 'tool/api_mapping/parameter_template.csv',
        templateText: '标准字段英文名称,映射字段名\nappId,old-key\n',
        generation: _generation,
        sensorTemplateBytes: _sensorTemplateBytes,
        backendTrackTemplateBytes: _backendTemplateBytes,
        sensorMapping: _sensorMapping,
        backendTrackMapping: _backendTrackMapping,
      ),
    );

    expect(
        artifacts.reportMarkdown, contains('Dart compatibility identifiers'));
    expect(artifacts.reportMarkdown, contains('`appId`: `old-key`'));
    expect(
      artifacts.reportMarkdown,
      contains(RegExp('uses Dart field `$_dartIdentifierPattern`')),
    );
  });

  test('uses a provided appKey for initial lock fingerprints', () {
    final artifacts = const InitWorkflow().plan(
      InitRequest(
        app: 'ai_listen',
        appVersion: '1.0.0',
        appKey: 'configured-key',
        namingSeed: 'fixed-seed',
        templatePath: 'tool/api_mapping/parameter_template.csv',
        templateText: '标准字段英文名称,映射字段名\n',
        generation: _generation,
        sensorTemplateBytes: _sensorTemplateBytes,
        backendTrackTemplateBytes: _backendTemplateBytes,
        sensorMapping: _sensorMapping,
        backendTrackMapping: _backendTrackMapping,
      ),
    );

    expect(artifacts.config.appKey, 'configured-key');
    expect(
      artifacts.lock.seedFingerprint,
      seedFingerprint('fixed-seed\nappKey:configured-key'),
    );
    expect(
      artifacts.reportMarkdown,
      contains('Configured App key: `configured-key`.'),
    );
    expect(
      artifacts.reportMarkdown,
      isNot(contains('must be filled in manually')),
    );
  });

  test('reserves the configured mapped endpoint member from parameter fields',
      () {
    final artifacts = const InitWorkflow().plan(
      InitRequest(
        app: 'ai_listen',
        appVersion: '1.0.0',
        namingSeed: 'fixed-seed',
        templatePath: 'tool/api_mapping/parameter_template.csv',
        templateText: '标准字段英文名称,映射字段名\napi,apiName\n',
        generation: _generation,
        sensorTemplateBytes: _sensorTemplateBytes,
        backendTrackTemplateBytes: _backendTemplateBytes,
        sensorMapping: _sensorMapping,
        backendTrackMapping: _backendTrackMapping,
      ),
    );

    expect(artifacts.reportMarkdown, contains('`api`: `apiName`'));
    expect(
      artifacts.reportMarkdown,
      contains(RegExp('uses Dart field `$_dartIdentifierPattern`')),
    );
  });

  test('imports existing tracking local names as append-only locks', () {
    final sensor = SensorMappingWorkbook.parse(
      _sensorTemplateBytes,
      sourceName: 'sensor fixture',
    );
    final backend = BackendTrackMappingWorkbook.parse(
      _backendTemplateBytes,
      sourceName: 'backend fixture',
    );
    final sensorBytes = sensor.render(
      appKey: 'imported-app-key',
      localNames: <SensorMappingIdentity, String>{
        for (var index = 0; index < sensor.rows.length; index += 1)
          sensor.rows[index].identity: 's_imported_$index',
      },
    );
    final backendBytes = backend.render(
      appKey: 'imported-app-key',
      localNames: <String, String>{
        for (var index = 0; index < backend.rows.length; index += 1)
          backend.rows[index].reportEventId: 't_imported_$index',
      },
    );

    final artifacts = const InitWorkflow().plan(_request(
      sensorTemplateBytes: sensorBytes,
      backendTrackTemplateBytes: backendBytes,
    ));

    expect(artifacts.sensorLock.mappings, hasLength(sensor.rows.length));
    expect(artifacts.backendTrackLock.events, hasLength(backend.rows.length));
    expect(
      artifacts.sensorLock.mappings.values.every(
          (entry) => entry.source == MappingSource.imported && entry.retained),
      isTrue,
    );
    expect(
      artifacts.backendTrackLock.events.values.every(
          (entry) => entry.source == MappingSource.imported && entry.retained),
      isTrue,
    );
    expect(artifacts.reportMarkdown, contains('imported-app-key'));
    expect(artifacts.reportMarkdown, contains('can be used as a reference'));
  });

  test('rejects inconsistent imported App keys across tracking templates', () {
    final sensor = SensorMappingWorkbook.parse(
      _sensorTemplateBytes,
      sourceName: 'sensor fixture',
    );
    final backend = BackendTrackMappingWorkbook.parse(
      _backendTemplateBytes,
      sourceName: 'backend fixture',
    );

    expect(
      () => const InitWorkflow().plan(_request(
        sensorTemplateBytes: sensor.render(
          appKey: 'sensor-key',
          localNames: <SensorMappingIdentity, String>{
            for (var index = 0; index < sensor.rows.length; index += 1)
              sensor.rows[index].identity: 's_imported_$index',
          },
        ),
        backendTrackTemplateBytes: backend.render(
          appKey: 'backend-key',
          localNames: <String, String>{
            for (var index = 0; index < backend.rows.length; index += 1)
              backend.rows[index].reportEventId: 't_imported_$index',
          },
        ),
      )),
      throwsA(isA<ToolFailure>().having(
        (failure) => failure.code,
        'code',
        'init.app_key.inconsistent',
      )),
    );
  });
}

const _generation = DartGenerationConfig(
  dartOutput: 'lib/generated/ai_listen_api.g.dart',
  classPrefix: 'AiListen',
  classSuffix: 'RequestParameters',
  mappedNameMember: 'apiName',
);

const _sensorMapping = SensorMappingConfig(
  localNamePrefix: 's_',
  dartOutput: 'lib/generated/sensor.g.dart',
  eventClassName: 'AiListenSensorEvents',
  eventPropertyClassName: 'AiListenSensorEventProperties',
  userPropertyClassName: 'AiListenSensorUserProperties',
);

const _backendTrackMapping = BackendTrackMappingConfig(
  localNamePrefix: 't_',
  dartOutput: 'lib/generated/backend_track.g.dart',
  eventClassName: 'AiListenBackendTrackEvents',
);

final List<int> _sensorTemplateBytes =
    File('sensor_mapping.xlsx').readAsBytesSync();
final List<int> _backendTemplateBytes =
    File('backend_track_mapping.xlsx').readAsBytesSync();

InitRequest _request({
  required List<int> sensorTemplateBytes,
  required List<int> backendTrackTemplateBytes,
}) =>
    InitRequest(
      app: 'ai_listen',
      appVersion: '1.0.0',
      namingSeed: 'fixed-seed',
      templatePath: 'tool/api_mapping/parameter_template.csv',
      templateText: '标准字段英文名称,映射字段名\n',
      generation: _generation,
      sensorTemplateBytes: sensorTemplateBytes,
      backendTrackTemplateBytes: backendTrackTemplateBytes,
      sensorMapping: _sensorMapping,
      backendTrackMapping: _backendTrackMapping,
    );
