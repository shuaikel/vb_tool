import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory project;
  late StringBuffer stdout;
  late StringBuffer stderr;

  setUp(() async {
    project = await Directory.systemTemp.createTemp('api_mapping_cli_test_');
    stdout = StringBuffer();
    stderr = StringBuffer();
  });

  tearDown(() => project.delete(recursive: true));

  test('runs init with the required options', () async {
    final template = File('${project.path}/source.csv');
    await template.writeAsString('标准字段英文名称,映射字段名\ndeviceId,la_device_id\n');
    var planned = false;
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
      defaultTemplatePath: () =>
          throw StateError('The default template must not be loaded.'),
      initPlan: (request) {
        planned = true;
        expect(request.app, 'ai_listen');
        expect(request.appVersion, '1.0.0');
        expect(request.generation.classPrefix, 'AiListen');
        return const InitWorkflow().plan(request);
      },
    );

    final exitCode = await runner.run(<String>[
      'init',
      '--app',
      'ai_listen',
      '--version',
      '1.0.0',
      '--template',
      'source.csv',
      ..._generationArguments,
    ]);

    expect(exitCode, 0);
    expect(planned, isTrue);
    expect(
      File('${project.path}/tool/api_mapping/app_contract.yaml').exists(),
      completion(isTrue),
    );
    final configFile =
        File('${project.path}/tool/api_mapping/app_contract.yaml');
    final config = const AppConfigCodec().parse(
      await configFile.readAsString(),
      sourceName: configFile.path,
    );
    expect(config.schemaVersion, 1);
    expect(config.generation.dartOutput, 'lib/generated/ai_listen_api.g.dart');
  });

  test('skips init when app config already exists', () async {
    final mappingDirectory = Directory('${project.path}/tool/api_mapping');
    await mappingDirectory.create(recursive: true);
    final configFile = File('${mappingDirectory.path}/app_contract.yaml');
    await configFile.writeAsString('schemaVersion: 1');
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
      initPlan: (_) => throw StateError('init plan must not run'),
    );

    final exitCode = await runner.run(<String>[
      'init',
      '--app',
      'ai_listen',
      '--version',
      '1.0.0',
      ..._generationArguments,
    ]);

    expect(exitCode, 0);
    expect(stdout.toString(), contains('Skipped init'));
    expect(stdout.toString(), contains(configFile.path));
    expect(stderr.toString(), isEmpty);
  });

  test('uses the default legacy mapping resolver when template is omitted',
      () async {
    final defaultTemplate = File('${project.path}/default.csv');
    const defaultTemplateText = '标准字段英文名称,映射字段名\nappId,\nappUserId,\n';
    await defaultTemplate.writeAsString(defaultTemplateText);
    late InitRequest captured;
    final sensorTemplate = File('sensor_mapping.xlsx');
    final backendTemplate = File('backend_track_mapping.xlsx');
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
      defaultTemplatePath: () async => defaultTemplate.path,
      defaultSensorTemplatePath: () async => sensorTemplate.absolute.path,
      defaultBackendTrackTemplatePath: () async =>
          backendTemplate.absolute.path,
      initPlan: (request) {
        captured = request;
        return const InitWorkflow().plan(request);
      },
    );

    final exitCode = await runner.run(<String>[
      'init',
      '--app',
      'new_app',
      '--app-key',
      'new-app-key',
      '--version',
      '1.0.0',
      '--seed',
      'fixed-seed',
      ..._generationArguments,
    ]);

    expect(exitCode, 0);
    expect(captured.appKey, 'new-app-key');
    expect(captured.templateText, defaultTemplateText);
    expect(
      await File(
        '${project.path}/tool/api_mapping/parameter_template.csv',
      ).readAsString(),
      defaultTemplateText,
    );
    expect(
      await File(
              '${project.path}/tool/api_mapping/sensor_mapping_template.xlsx')
          .readAsBytes(),
      await sensorTemplate.readAsBytes(),
    );
    expect(
      await File(
        '${project.path}/tool/api_mapping/backend_track_mapping_template.xlsx',
      ).readAsBytes(),
      await backendTemplate.readAsBytes(),
    );
    final configText = await File(
      '${project.path}/tool/api_mapping/app_contract.yaml',
    ).readAsString();
    expect(configText, contains('localNamePrefix: "s_"'));
    expect(configText, contains('localNamePrefix: "t_"'));
    expect(configText, contains('appKey: "new-app-key"'));
    expect(configText, contains('AiListenSensorEvents'));
    expect(configText, contains('AiListenBackendTrackEvents'));
    expect(configText, contains('神策'));
    expect(
      File('${project.path}/tool/api_mapping/full_sensor_mapping.xlsx')
          .exists(),
      completion(isFalse),
    );
    expect(
      File('${project.path}/lib/api_mapping/generated/sensor_mapping.g.dart')
          .exists(),
      completion(isFalse),
    );
  });

  test('copies custom tracking templates resolved from the project root',
      () async {
    final apiTemplate = File('${project.path}/source.csv');
    await apiTemplate.writeAsString('标准字段英文名称,映射字段名\n');
    final sensorTemplate = File('${project.path}/custom_sensor.xlsx');
    final backendTemplate = File('${project.path}/custom_backend.xlsx');
    final sensorWorkbook = SensorMappingWorkbook.parse(
      await File('sensor_mapping.xlsx').readAsBytes(),
      sourceName: 'sensor fixture',
    );
    final backendWorkbook = BackendTrackMappingWorkbook.parse(
      await File('backend_track_mapping.xlsx').readAsBytes(),
      sourceName: 'backend fixture',
    );
    await sensorTemplate.writeAsBytes(sensorWorkbook.render(
      appKey: 'custom-key',
      localNames: <SensorMappingIdentity, String>{
        for (var index = 0; index < sensorWorkbook.rows.length; index += 1)
          sensorWorkbook.rows[index].identity: 's_custom_$index',
      },
    ));
    await backendTemplate.writeAsBytes(
      backendWorkbook.render(
        appKey: 'custom-key',
        localNames: <String, String>{
          for (var index = 0; index < backendWorkbook.rows.length; index += 1)
            backendWorkbook.rows[index].reportEventId: 't_custom_$index',
        },
      ),
    );
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
    );

    expect(
      await runner.run(<String>[
        'init',
        '--app',
        'sample',
        '--version',
        '1.0.0',
        '--template',
        'source.csv',
        '--sensor-template',
        'custom_sensor.xlsx',
        '--backend-track-template',
        'custom_backend.xlsx',
        ..._generationArguments,
      ]),
      0,
    );
    expect(
      await File(
              '${project.path}/tool/api_mapping/sensor_mapping_template.xlsx')
          .readAsBytes(),
      await sensorTemplate.readAsBytes(),
    );
    expect(
      await File(
        '${project.path}/tool/api_mapping/backend_track_mapping_template.xlsx',
      ).readAsBytes(),
      await backendTemplate.readAsBytes(),
    );
    expect(
      await File('${project.path}/tool/api_mapping/sensor_mapping.lock.yaml')
          .exists(),
      isTrue,
    );
    expect(
      await File(
        '${project.path}/tool/api_mapping/backend_track_mapping.lock.yaml',
      ).exists(),
      isTrue,
    );
    final sensorLock = const SensorMappingLockCodec().parse(
      await File('${project.path}/tool/api_mapping/sensor_mapping.lock.yaml')
          .readAsString(),
      sourceName: 'sensor lock',
    );
    final backendLock = const BackendTrackMappingLockCodec().parse(
      await File(
        '${project.path}/tool/api_mapping/backend_track_mapping.lock.yaml',
      ).readAsString(),
      sourceName: 'backend lock',
    );
    expect(sensorLock.mappings.values.first.localName, startsWith('s_custom_'));
    expect(backendLock.events.values.first.localName, startsWith('t_custom_'));
  });

  test('returns drift status and lists affected paths', () async {
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
      check: (_) async => CheckResult(
        differences: <FileDifference>[
          FileDifference(
            path: 'lib/api_mapping/generated/endpoint_parameters.g.dart',
            kind: DifferenceKind.changed,
          ),
        ],
      ),
    );

    final exitCode = await runner.run(<String>['check']);

    expect(exitCode, 2);
    expect(stdout.toString(),
        contains('lib/api_mapping/generated/endpoint_parameters.g.dart'));
  });

  test('runs sync and check when their workflows succeed', () async {
    var syncCalls = 0;
    var checkCalls = 0;
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
      sync: (_) async {
        syncCalls += 1;
        return _syncResult();
      },
      check: (_) async {
        checkCalls += 1;
        return CheckResult(differences: <FileDifference>[]);
      },
    );

    expect(await runner.run(<String>['sync']), 0);
    expect(await runner.run(<String>['check']), 0);
    expect(syncCalls, 1);
    expect(checkCalls, 1);
  });

  test('resolves relative contracts from the invocation directory', () async {
    final originalCurrentDirectory = Directory.current;
    addTearDown(() => Directory.current = originalCurrentDirectory);
    await Directory(p.join(project.path, 'consumer_app_a')).create();
    await Directory(p.join(project.path, 'contracts/endpoints')).create(
      recursive: true,
    );
    Directory.current = project.path;
    final invocationDirectory = Directory.current.path;
    late SyncRequest captured;
    final runner = CliRunner(
      stdout: stdout,
      stderr: stderr,
      sync: (request) async {
        captured = request;
        return _syncResult();
      },
    );

    expect(
      await runner.run(<String>[
        'sync',
        '--project',
        'consumer_app_a',
        '--contracts',
        'contracts/endpoints',
      ]),
      0,
    );
    expect(
      captured.projectRoot,
      p.join(invocationDirectory, 'consumer_app_a'),
    );
    expect(
      captured.contractDirectory,
      p.join(invocationDirectory, 'contracts/endpoints'),
    );
  });

  test('returns usage status for a missing required option', () async {
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
    );

    final exitCode = await runner.run(<String>[
      'init',
      '--app',
      'ai_listen',
      '--template',
      'source.csv',
    ]);

    expect(exitCode, 64);
    expect(stderr.toString(), contains('Missing required option: --version'));
    expect(stderr.toString(), contains('Usage:'));
  });

  test('requires Dart generation options during init', () async {
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
    );

    final exitCode = await runner.run(<String>[
      'init',
      '--app',
      'ai_listen',
      '--version',
      '1.0.0',
    ]);

    expect(exitCode, 64);
    expect(
      stderr.toString(),
      contains('Missing required option: --dart-output'),
    );
  });

  test('prints stable ToolFailure codes as validation failures', () async {
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
      sync: (_) => throw const ToolFailure(
        code: 'contract.unverified',
        message: 'Contract must be verified.',
        details: <String, Object?>{},
      ),
    );

    final exitCode = await runner.run(<String>['sync']);

    expect(exitCode, 2);
    expect(stderr.toString(), contains('contract.unverified'));
  });

  test('hides unexpected exception stack traces unless verbose', () async {
    Future<SyncResult> explode(SyncRequest _) => throw StateError('broken');
    final runner = CliRunner(
      projectRoot: project.path,
      stdout: stdout,
      stderr: stderr,
      sync: explode,
    );

    expect(await runner.run(<String>['sync']), 70);
    expect(stderr.toString(), isNot(contains('#0')));

    stderr.clear();
    expect(await runner.run(<String>['sync', '--verbose']), 70);
    expect(stderr.toString(), contains('#0'));
  });
}

const _generationArguments = <String>[
  '--dart-output',
  'lib/generated/ai_listen_api.g.dart',
  '--class-prefix',
  'AiListen',
  '--class-suffix',
  'RequestParameters',
  '--mapped-name-member',
  'apiName',
];

SyncResult _syncResult() => SyncResult(
      bundle: ArtifactBundle(const <String, String>{}),
      apiPlan: MappingPlan(
        lock: MappingLock(
          schemaVersion: 1,
          app: 'test',
          seedFingerprint: 'sha256:test',
          parameters: <String, MappingEntry>{},
        ),
        endpoints: const <ResolvedEndpoint>[],
        newStandardNames: const <String>[],
        retainedStandardNames: const <String>[],
        warnings: const <String>[],
      ),
    );
