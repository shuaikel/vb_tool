import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('CsvGenerator', () {
    test('overlays every locked mapping in template order', () {
      final csv = const CsvGenerator().generate(
        template: TemplateCsv.parse(
          '"标准字段英文名称","映射字段名"\n'
          '"appId","old-app"\n'
          '"userId","old-user"\n'
          '"page","old-page"\n'
          '"token","old-token"\n',
        ),
        lock: _lock(<String, String>{
          'appId': 'p_q7mce2nab4dk',
          'userId': 'p_q7mx7db2ef4a',
          'token': 'p_q7mtoken2abc',
        }),
      );

      expect(
        csv,
        File('test/goldens/full_parameter_mapping.csv').readAsStringSync(),
      );
    });

    test('appends locked parameters missing from an older template', () {
      final csv = const CsvGenerator().generate(
        template: TemplateCsv.parse(
          '"标准字段英文名称","映射字段名"\n"appId",""\n',
        ),
        lock: _lock(<String, String>{
          'appId': 'p_app',
          'userId': 'p_user',
          'status': 'p_status',
        }),
      );

      expect(
        csv,
        '"标准字段英文名称","映射字段名"\n'
        '"appId","p_app"\n'
        '"status","p_status"\n'
        '"userId","p_user"\n',
      );
    });

    test('leaves an unknown template parameter blank', () {
      final csv = const CsvGenerator().generate(
        template: TemplateCsv.parse(
          '"标准字段英文名称","映射字段名"\n'
          '"appId","old-app"\n'
          '"unknown","existing-value"\n',
        ),
        lock: _lock(<String, String>{'appId': 'p_app'}),
      );

      expect(
        csv,
        '"标准字段英文名称","映射字段名"\n'
        '"appId","p_app"\n'
        '"unknown",""\n',
      );
    });

    test('preserves other columns and quoted values while replacing mappings',
        () {
      final csv = const CsvGenerator().generate(
        template: TemplateCsv.parse(
          '"备注","映射字段名","标准字段英文名称"\n'
          '"a, ""quoted"" note","old,""value","appId"\n',
        ),
        lock: _lock(<String, String>{'appId': 'p_new'}),
      );

      expect(
        csv,
        '"备注","映射字段名","标准字段英文名称"\n'
        '"a, ""quoted"" note","p_new","appId"\n',
      );
      final reparsed = TemplateCsv.parse(csv);
      expect(reparsed.dataRows.single,
          <String>['a, "quoted" note', 'p_new', 'appId']);
    });
  });
}

MappingLock _lock(Map<String, String> mappings) {
  return MappingLock(
    schemaVersion: 1,
    app: 'test-app',
    seedFingerprint: 'sha256:test',
    parameters: <String, MappingEntry>{
      for (final entry in mappings.entries)
        entry.key: MappingEntry(
          wireName: entry.value,
          introducedIn: '1.0.0',
          source: MappingSource.imported,
          retained: entry.key == 'userId',
        ),
    },
  );
}
