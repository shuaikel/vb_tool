import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('TemplateCsv', () {
    test('parses legacy mappings while preserving row order and aliases', () {
      final csvText =
          File('test/fixtures/legacy_template.csv').readAsStringSync();

      final template = TemplateCsv.parse('\uFEFF$csvText');

      expect(template.headers, ['标准字段英文名称', '映射字段名']);
      expect(template.dataRows, [
        ['appId', 'la_application_id'],
        ['userId', 'la_user_id'],
        ['androidID', 'la_device_id'],
        ['deviceId', 'la_device_id'],
        ['token', ''],
      ]);
      expect(template.standardNames, [
        'appId',
        'userId',
        'androidID',
        'deviceId',
        'token',
      ]);
      expect(template.existingMappings, {
        'appId': 'la_application_id',
        'userId': 'la_user_id',
        'androidID': 'la_device_id',
        'deviceId': 'la_device_id',
      });
      expect(template.sharedAliasGroups['la_device_id'], {
        'androidID',
        'deviceId',
      });
    });

    test('parses CRLF legacy mappings without retaining carriage returns', () {
      final csvText =
          File('test/fixtures/legacy_template_crlf.csv').readAsStringSync();

      final template = TemplateCsv.parse(csvText);

      expect(template.headers, ['标准字段英文名称', '映射字段名']);
      expect(template.dataRows, [
        ['appId', 'la_application_id'],
        ['userId', 'la_user_id'],
        ['androidID', 'la_device_id'],
        ['deviceId', 'la_device_id'],
        ['token', ''],
      ]);
      expect(template.existingMappings, {
        'appId': 'la_application_id',
        'userId': 'la_user_id',
        'androidID': 'la_device_id',
        'deviceId': 'la_device_id',
      });
      expect(template.sharedAliasGroups, {
        'la_device_id': {'androidID', 'deviceId'},
      });
    });

    test('uses LF records when a quoted mapping contains CRLF', () {
      final csvText = File(
        'test/fixtures/legacy_template_lf_with_quoted_crlf.csv',
      ).readAsStringSync();

      final template = TemplateCsv.parse(csvText);

      expect(template.headers, ['标准字段英文名称', '映射字段名']);
      expect(template.dataRows, [
        ['appId', 'la_application\r\nid'],
        ['userId', 'la_user_id'],
        ['androidID', 'la_device_id'],
        ['deviceId', 'la_device_id'],
        ['token', ''],
      ]);
      expect(template.existingMappings, {
        'appId': 'la_application\r\nid',
        'userId': 'la_user_id',
        'androidID': 'la_device_id',
        'deviceId': 'la_device_id',
      });
      expect(template.sharedAliasGroups, {
        'la_device_id': {'androidID', 'deviceId'},
      });
    });

    test('rejects a missing mapped name header', () {
      expect(
        () => TemplateCsv.parse('"标准字段英文名称"\n"appId"\n'),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'csv.header.mapped_name.missing',
          ),
        ),
      );
    });

    test('rejects duplicate standard field rows', () {
      const csvText = '''
"标准字段英文名称","映射字段名"
"appId","la_application_id"
"appId","la_other_application_id"
''';

      expect(
        () => TemplateCsv.parse(csvText),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'csv.standard_name.duplicate',
          ),
        ),
      );
    });
  });
}
