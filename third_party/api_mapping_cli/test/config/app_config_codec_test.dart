import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('AppConfigCodec', () {
    test('round-trips a complete schema 1 tracking configuration', () {
      const codec = AppConfigCodec();
      final config = codec.parse(_configYaml, sourceName: 'app.yaml');

      expect(config.schemaVersion, 1);
      expect(config.appKey, isEmpty);
      expect(config.sensorMapping.localNamePrefix, 's_');
      expect(config.sensorMapping.dartOutput, 'lib/generated/sensor.g.dart');
      expect(config.sensorMapping.eventClassName, 'SampleSensorEvents');
      expect(
        config.sensorMapping.eventPropertyClassName,
        'SampleSensorEventProperties',
      );
      expect(
        config.sensorMapping.userPropertyClassName,
        'SampleSensorUserProperties',
      );
      expect(config.backendTrackMapping.localNamePrefix, 't_');
      expect(
        config.backendTrackMapping.dartOutput,
        'lib/generated/backend_track.g.dart',
      );
      expect(
        config.backendTrackMapping.eventClassName,
        'SampleBackendTrackEvents',
      );

      final encoded = codec.encode(config);
      expect(encoded, contains('同一项目的应用 appKey'));
      expect(encoded, contains('神策本地命名前缀'));
      expect(encoded, contains('后台埋点本地命名前缀'));
      expect(encoded, contains('神策常量类的生成文件位置'));
      expect(encoded, contains('后台埋点常量类的生成文件位置'));
      expect(encoded, contains('元事件对应的常量类名'));
      expect(encoded, contains('事件属性对应的常量类名'));
      expect(encoded, contains('用户属性对应的常量类名'));
      expect(encoded, contains('后台埋点事件对应的常量类名'));

      final reparsed = codec.parse(encoded, sourceName: 'app.yaml');
      expect(reparsed.appKey, config.appKey);
      expect(
          reparsed.sensorMapping.dartOutput, config.sensorMapping.dartOutput);
      expect(
        reparsed.backendTrackMapping.dartOutput,
        config.backendTrackMapping.dartOutput,
      );
    });

    test('rejects schema version 2', () {
      expectFailure(
          _configYaml.replaceFirst('schemaVersion: 1', 'schemaVersion: 2'),
          'app.schema.unsupported');
    });

    test('rejects a missing sensor mapping', () {
      expectFailure(
          _configYaml.replaceFirst('sensorMapping:', 'sensorMappingMissing:'),
          'app.sensor_mapping.missing');
    });

    test('round-trips endpoint field filters', () {
      const codec = AppConfigCodec();
      final config = codec.parse(
        _configYaml.replaceFirst(
          'endpoints: []',
          '''
endpoints:
  - contract: "getAppConfig.yaml"
    mappedName: "/config/fetchNew"
    includeRequest:
      - "appId"
    includeResponse:
      - "skuList"
      - "paywallConfig"
''',
        ),
        sourceName: 'app.yaml',
      );

      expect(config.endpoints.single.includeRequest, <String>{'appId'});
      expect(
        config.endpoints.single.includeResponse,
        <String>{'skuList', 'paywallConfig'},
      );

      final reparsed =
          codec.parse(codec.encode(config), sourceName: 'app.yaml');
      expect(reparsed.endpoints.single.includeRequest, <String>{'appId'});
      expect(
        reparsed.endpoints.single.includeResponse,
        <String>{'paywallConfig', 'skuList'},
      );
    });

    test('rejects endpoint include and exclude conflicts', () {
      expectFailure(
        _configYaml.replaceFirst(
          'endpoints: []',
          '''
endpoints:
  - contract: "getAppConfig.yaml"
    mappedName: "/config/fetchNew"
    includeResponse:
      - "skuList"
    excludeResponse:
      - "debugConfig"
''',
        ),
        'app.endpoint.filter.conflict',
      );
    });

    test('round-trips custom parameter pool', () {
      const codec = AppConfigCodec();
      final config = codec.parse(
        _configYaml.replaceFirst(
          'legacySharedAliases: {}',
          '''
customParameters:
  - standardName: "skuList"
    dartType: "List<dynamic>"
    description: "SKU list"
    required: false
    scope: "response"
legacySharedAliases: {}
''',
        ),
        sourceName: 'app.yaml',
      );

      expect(config.customParameters.single.standardName, 'skuList');
      expect(config.customParameters.single.dartType, 'List<dynamic>');
      expect(
        config.customParameters.single.scope,
        AppCustomParameterScope.response,
      );
      final reparsed =
          codec.parse(codec.encode(config), sourceName: 'app.yaml');
      expect(reparsed.customParameters.single.description, 'SKU list');
      expect(reparsed.customParameters.single.scope,
          AppCustomParameterScope.response);
    });

    test('defaults legacy custom parameter scope to request', () {
      const codec = AppConfigCodec();
      final config = codec.parse(
        _configYaml.replaceFirst(
          'legacySharedAliases: {}',
          '''
customParameters:
  - standardName: "routerName1"
    dartType: "String"
    description: "legacy request field"
    required: false
legacySharedAliases: {}
''',
        ),
        sourceName: 'app.yaml',
      );

      expect(
        config.customParameters.single.scope,
        AppCustomParameterScope.request,
      );
    });

    test('rejects a missing backend tracking mapping', () {
      expectFailure(
        _configYaml.replaceFirst(
            'backendTrackMapping:', 'backendTrackMappingMissing:'),
        'app.backend_track_mapping.missing',
      );
    });

    test('rejects duplicate tracking class names', () {
      expectFailure(
        _configYaml.replaceFirst(
          'SampleBackendTrackEvents',
          'SampleSensorEvents',
        ),
        'app.tracking.class_name.duplicate',
      );
    });

    test('rejects equal API and sensor output paths', () {
      expectFailure(
        _configYaml.replaceFirst(
          'lib/generated/sensor.g.dart',
          'lib/generated/api.g.dart',
        ),
        'app.tracking.dart_output.duplicate',
      );
    });

    test('rejects an invalid tracking prefix', () {
      expectFailure(
        _configYaml.replaceFirst(
            'localNamePrefix: "s_"', 'localNamePrefix: "9bad"'),
        'app.tracking.prefix.invalid',
      );
    });

    test('rejects a tracking class name that is a Dart keyword', () {
      expectFailure(
        _configYaml.replaceFirst('SampleSensorEvents', 'class'),
        'app.generation.identifier.invalid',
      );
    });
  });
}

void expectFailure(String yaml, String code) {
  expect(
    () => const AppConfigCodec().parse(yaml, sourceName: 'app.yaml'),
    throwsA(
      isA<ToolFailure>().having((failure) => failure.code, 'code', code),
    ),
  );
}

const _configYaml = '''
schemaVersion: 1
app: "sample"
appVersion: "1.0.0"
appKey: ""
namingSeed: "fixed-seed"
template: "tool/api_mapping/parameter_template.csv"
generation:
  dartOutput: "lib/generated/api.g.dart"
  classPrefix: "Sample"
  classSuffix: "Parameters"
  mappedNameMember: "apiName"
sensorMapping:
  localNamePrefix: "s_"
  dartOutput: "lib/generated/sensor.g.dart"
  eventClassName: "SampleSensorEvents"
  eventPropertyClassName: "SampleSensorEventProperties"
  userPropertyClassName: "SampleSensorUserProperties"
backendTrackMapping:
  localNamePrefix: "t_"
  dartOutput: "lib/generated/backend_track.g.dart"
  eventClassName: "SampleBackendTrackEvents"
endpoints: []
legacySharedAliases: {}
''';
