import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  test('response parameters flow into locks, CSV, docs, and Dart mappings', () {
    final contract = const EndpointContractLoader().parse(
      File('contracts/endpoints/heartbeat.yaml').readAsStringSync(),
      sourceName: 'contracts/endpoints/heartbeat.yaml',
    );
    final config = AppConfig(
      schemaVersion: 1,
      app: 'response-test',
      appVersion: '1.0.0',
      appKey: 'TEST_APP_KEY',
      namingSeed: 'response-test-seed',
      templatePath: 'legacy_mapping.csv',
      generation: const DartGenerationConfig(
        dartOutput: 'lib/generated/api.g.dart',
        classPrefix: 'Test',
        classSuffix: 'RequestParameters',
        mappedNameMember: 'apiName',
      ),
      sensorMapping: const SensorMappingConfig(
        localNamePrefix: 's_',
        dartOutput: 'lib/generated/sensor.g.dart',
        eventClassName: 'TestSensorEvents',
        eventPropertyClassName: 'TestSensorEventProperties',
        userPropertyClassName: 'TestSensorUserProperties',
      ),
      backendTrackMapping: const BackendTrackMappingConfig(
        localNamePrefix: 't_',
        dartOutput: 'lib/generated/backend.g.dart',
        eventClassName: 'TestBackendEvents',
      ),
      endpoints: <AppEndpointConfig>[
        AppEndpointConfig(contract: 'heartbeat.yaml', mappedName: 'heartbeat'),
      ],
      legacySharedAliases: const <String, Set<String>>{},
    );
    final plan = const MappingPlanner().plan(
      config: config,
      contracts: <String, EndpointContract>{'heartbeat.yaml': contract},
      lock: MappingLock(
        schemaVersion: 1,
        app: config.app,
        seedFingerprint:
            const AliasGenerator().seedFingerprint(config.namingSeed),
        parameters: const <String, MappingEntry>{},
      ),
    );

    expect(
      plan.endpoints.single.responseParameters
          .map((parameter) => parameter.standardName),
      containsAll(<String>['status', 'msg', 'data', 'result']),
    );
    expect(plan.lock.parameters, containsPair('result', isA<MappingEntry>()));

    final csv = const CsvGenerator().generate(
      template: TemplateCsv.parse(
        '"标准字段英文名称","映射字段名"\n'
        '"appId",""\n',
      ),
      lock: plan.lock,
    );
    final mappedCsv = TemplateCsv.parse(csv);
    expect(
      mappedCsv.existingMappings['result'],
      plan.lock.parameters['result']?.wireName,
    );

    final dart = const DartModelGenerator().generate(
      plan,
      generation: config.generation,
    );
    expect(dart, contains('final class TestHeartbeatRequestParameters'));
    expect(dart, contains('final class TestHeartbeatResponseParameters'));
    expect(dart, isNot(contains('abstract final class')));
    expect(dart, contains(plan.lock.parameters['result']!.wireName));

    final markdown = const MarkdownGenerator().generate(plan);
    expect(markdown, contains('#### 响应参数'));
    expect(markdown, contains('| result |'));
  });
}
