import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:archive/archive.dart';
import 'package:test/test.dart';

void main() {
  test('parses the supplied sensor template with typed identities', () {
    final workbook = SensorMappingWorkbook.parse(
      File('sensor_mapping.xlsx').readAsBytesSync(),
      sourceName: 'sensor_mapping.xlsx',
    );

    expect(workbook.rows, hasLength(109));
    expect(workbook.rows.where((row) => row.dataType == SensorDataType.event),
        hasLength(20));
    expect(
      workbook.rows
          .where((row) => row.dataType == SensorDataType.eventProperty),
      hasLength(56),
    );
    expect(
      workbook.rows.where((row) => row.dataType == SensorDataType.userProperty),
      hasLength(33),
    );
    final appIds = workbook.rows.where((row) => row.reportName == 'app_id');
    expect(appIds, hasLength(2));
    expect(appIds.first.identity, isNot(appIds.last.identity));
  });

  test('renders shared app key and resolved names without changing contract',
      () {
    final original = File('sensor_mapping.xlsx').readAsBytesSync();
    final workbook = SensorMappingWorkbook.parse(
      original,
      sourceName: 'sensor_mapping.xlsx',
    );
    final names = <SensorMappingIdentity, String>{
      for (final row in workbook.rows) row.identity: 's_${row.rowNumber}',
    };

    final rendered = workbook.render(appKey: 'sample-key', localNames: names);
    final reparsed = SensorMappingWorkbook.parse(
      rendered,
      sourceName: 'rendered.xlsx',
    );
    for (final row in reparsed.rows) {
      expect(row.importedAppKey, 'sample-key');
      expect(row.importedLocalName, names[row.identity]);
    }
    expect(
      reparsed.rows.map((row) => '${row.dataType.label}:${row.reportName}'),
      workbook.rows.map((row) => '${row.dataType.label}:${row.reportName}'),
    );
  });

  test('rejects invalid imported cells with stable failures', () {
    final source = OpenXmlWorkbook.parse(
      File('sensor_mapping.xlsx').readAsBytesSync(),
      sourceName: 'source.xlsx',
    );
    final sheet = source.selectSingleSheetByHeaders(
      const ['应用appkey', '数据类型', '本地命名', '上报命名'],
    );
    void expectFailure(Map<String, String> values, String code) {
      expect(
        () => SensorMappingWorkbook.parse(
          source.writeStrings(sheet, values),
          sourceName: 'invalid.xlsx',
        ),
        throwsA(isA<ToolFailure>().having((error) => error.code, 'code', code)),
      );
    }

    expectFailure({'B2': '未知类型'}, 'sensor_workbook.data_type.invalid');
    expectFailure({'D2': ''}, 'sensor_workbook.report_name.blank');
    expectFailure(
      {'B3': sheet.cell('B2').text, 'D3': sheet.cell('D2').text},
      'sensor_workbook.identity.duplicate',
    );
    expectFailure(
      {'A2': 'one', 'A3': 'two'},
      'sensor_workbook.app_key.duplicate',
    );
    expectFailure(
      {'C2': 's_same', 'C3': 's_same'},
      'sensor_workbook.local_name.duplicate',
    );
    expectFailure({'C2': ' s_name '}, 'sensor_workbook.local_name.whitespace');
  });

  test('derives a data-row number from cell addresses when row r is absent',
      () {
    final workbook = SensorMappingWorkbook.parse(
      _withoutRowNumber(File('sensor_mapping.xlsx').readAsBytesSync(), 2),
      sourceName: 'missing-row-number.xlsx',
    );

    expect(workbook.rows.first.rowNumber, 2);
    expect(workbook.rows, hasLength(109));
  });

  test('derives a header row and rejects cross-row header cells', () {
    final original = File('sensor_mapping.xlsx').readAsBytesSync();
    final missingHeaderNumber = _withoutRowNumber(original, 1);
    expect(
      SensorMappingWorkbook.parse(
        missingHeaderNumber,
        sourceName: 'missing-header-number.xlsx',
      ).rows,
      hasLength(109),
    );
    expect(
      () => SensorMappingWorkbook.parse(
        _replaceCellReference(missingHeaderNumber, 'B1', 'B2'),
        sourceName: 'cross-row-header.xlsx',
      ),
      throwsA(isA<ToolFailure>()),
    );
  });
}

List<int> _withoutRowNumber(List<int> bytes, int rowNumber) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final output = Archive();
  for (final entry in archive) {
    if (!entry.isFile) {
      output.add(ArchiveFile.directory(entry.name));
      continue;
    }
    List<int> content = entry.readBytes()!;
    if (entry.name == 'xl/worksheets/sheet1.xml') {
      content = String.fromCharCodes(content)
          .replaceFirst('<row r="$rowNumber"', '<row')
          .codeUnits;
    }
    output.add(ArchiveFile.bytes(entry.name, content));
  }
  return ZipEncoder().encodeBytes(output, modified: DateTime.utc(1980, 1, 1));
}

List<int> _replaceCellReference(List<int> bytes, String from, String to) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final output = Archive();
  for (final entry in archive) {
    if (!entry.isFile) {
      output.add(ArchiveFile.directory(entry.name));
      continue;
    }
    List<int> content = entry.readBytes()!;
    if (entry.name == 'xl/worksheets/sheet1.xml') {
      content = String.fromCharCodes(content)
          .replaceFirst('r="$from"', 'r="$to"')
          .codeUnits;
    }
    output.add(ArchiveFile.bytes(entry.name, content));
  }
  return ZipEncoder().encodeBytes(output, modified: DateTime.utc(1980, 1, 1));
}
