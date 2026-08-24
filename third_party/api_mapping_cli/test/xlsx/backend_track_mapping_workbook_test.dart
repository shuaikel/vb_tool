import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:archive/archive.dart';
import 'package:test/test.dart';

void main() {
  test('parses supplied backend IDs without numeric conversion', () {
    final workbook = BackendTrackMappingWorkbook.parse(
      File('backend_track_mapping.xlsx').readAsBytesSync(),
      sourceName: 'backend_track_mapping.xlsx',
    );
    expect(
      workbook.rows.map((row) => row.reportEventId),
      <String>['9000000135', '9000000136', '2000000009', '2000000008'],
    );
  });

  test('parses inline-string and shared-string backend IDs as text', () {
    final original = File('backend_track_mapping.xlsx').readAsBytesSync();
    final source = OpenXmlWorkbook.parse(original, sourceName: 'source.xlsx');
    final sheet = source.selectSingleSheetByHeaders(
      const ['应用appkey', '事件id-本地命名', '事件id-上报命名'],
    );

    final inline = BackendTrackMappingWorkbook.parse(
      source.writeStrings(sheet, const {'C2': '00123'}),
      sourceName: 'inline-string.xlsx',
    );
    expect(inline.rows.first.reportEventId, '00123');

    final shared = BackendTrackMappingWorkbook.parse(
      _replaceWithSharedString(original, 'C2', '00456'),
      sourceName: 'shared-string.xlsx',
    );
    expect(shared.rows.first.reportEventId, '00456');
  });

  test('renders only app key and local name', () {
    final original = File('backend_track_mapping.xlsx').readAsBytesSync();
    final workbook = BackendTrackMappingWorkbook.parse(
      original,
      sourceName: 'backend_track_mapping.xlsx',
    );
    final names = <String, String>{
      for (final row in workbook.rows) row.reportEventId: 't_${row.rowNumber}',
    };
    final rendered = workbook.render(appKey: 'sample-key', localNames: names);
    final reparsed = BackendTrackMappingWorkbook.parse(
      rendered,
      sourceName: 'rendered.xlsx',
    );
    for (final row in reparsed.rows) {
      expect(row.importedAppKey, 'sample-key');
      expect(row.importedLocalName, names[row.reportEventId]);
    }
    final openXml =
        OpenXmlWorkbook.parse(rendered, sourceName: 'rendered.xlsx');
    final renderedSheet = openXml.selectSingleSheetByHeaders(
      const ['应用appkey', '事件id-本地命名', '事件id-上报命名'],
    );
    expect(renderedSheet.cell('C2').type, OpenXmlCellType.number);
    expect(renderedSheet.cell('C2').lexicalValue, '9000000135');
  });

  test('rejects invalid IDs and imported values with stable failures', () {
    final original = File('backend_track_mapping.xlsx').readAsBytesSync();
    final source = OpenXmlWorkbook.parse(original, sourceName: 'source.xlsx');
    final sheet = source.selectSingleSheetByHeaders(
      const ['应用appkey', '事件id-本地命名', '事件id-上报命名'],
    );
    void expectFailure(List<int> bytes, String code) {
      expect(
        () => BackendTrackMappingWorkbook.parse(bytes,
            sourceName: 'invalid.xlsx'),
        throwsA(isA<ToolFailure>().having((error) => error.code, 'code', code)),
      );
    }

    for (final value in ['', '-1', '1.5', '1E3']) {
      expectFailure(_replaceNumericCell(original, 'C2', value),
          'backend_track_workbook.report_event_id.invalid');
    }
    expectFailure(
      _replaceNumericCell(original, 'C3', '9000000135'),
      'backend_track_workbook.report_event_id.duplicate',
    );
    expectFailure(source.writeStrings(sheet, {'A2': 'one', 'A3': 'two'}),
        'backend_track_workbook.app_key.duplicate');
    expectFailure(source.writeStrings(sheet, {'B2': 't_same', 'B3': 't_same'}),
        'backend_track_workbook.local_name.duplicate');
    expectFailure(source.writeStrings(sheet, {'B2': ' t_name '}),
        'backend_track_workbook.local_name.whitespace');
  });

  test('derives a data-row number from cell addresses when row r is absent',
      () {
    final workbook = BackendTrackMappingWorkbook.parse(
      _withoutRowNumber(
          File('backend_track_mapping.xlsx').readAsBytesSync(), 2),
      sourceName: 'missing-row-number.xlsx',
    );

    expect(workbook.rows.first.rowNumber, 2);
    expect(workbook.rows, hasLength(4));
  });

  test('derives a header row and rejects cross-row header cells', () {
    final original = File('backend_track_mapping.xlsx').readAsBytesSync();
    final missingHeaderNumber = _withoutRowNumber(original, 1);
    expect(
      BackendTrackMappingWorkbook.parse(
        missingHeaderNumber,
        sourceName: 'missing-header-number.xlsx',
      ).rows,
      hasLength(4),
    );
    expect(
      () => BackendTrackMappingWorkbook.parse(
        _replaceCellReference(missingHeaderNumber, 'B1', 'B2'),
        sourceName: 'cross-row-header.xlsx',
      ),
      throwsA(isA<ToolFailure>()),
    );
  });
}

List<int> _replaceNumericCell(List<int> bytes, String address, String value) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final output = Archive();
  for (final entry in archive) {
    if (!entry.isFile) {
      output.add(ArchiveFile.directory(entry.name));
      continue;
    }
    List<int> content = entry.readBytes()!;
    if (entry.name == 'xl/worksheets/sheet1.xml') {
      final xml = String.fromCharCodes(content);
      final target = RegExp(
        '<c\\b[^>]*\\br=["\\\']$address["\\\'][^>]*>.*?</c>',
        dotAll: true,
      );
      content = xml
          .replaceFirst(target, '<c r="$address"><v>$value</v></c>')
          .codeUnits;
    }
    output.add(ArchiveFile.bytes(entry.name, content));
  }
  return ZipEncoder().encodeBytes(output, modified: DateTime.utc(1980, 1, 1));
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

List<int> _replaceWithSharedString(
  List<int> bytes,
  String address,
  String value,
) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final output = Archive();
  for (final entry in archive) {
    if (!entry.isFile) {
      output.add(ArchiveFile.directory(entry.name));
      continue;
    }
    List<int> content = entry.readBytes()!;
    if (entry.name == 'xl/sharedStrings.xml') {
      content = String.fromCharCodes(content)
          .replaceFirst('</sst>', '<si><t>$value</t></si></sst>')
          .codeUnits;
    }
    if (entry.name == 'xl/worksheets/sheet1.xml') {
      final xml = String.fromCharCodes(content);
      final target = RegExp(
        '<c\\b([^>]*\\br=["\\\']$address["\\\'][^>]*)>.*?</c>',
        dotAll: true,
      );
      content = xml
          .replaceFirstMapped(
            target,
            (match) => '<c${match.group(1)} t="s"><v>3</v></c>',
          )
          .codeUnits;
    }
    output.add(ArchiveFile.bytes(entry.name, content));
  }
  return ZipEncoder().encodeBytes(output, modified: DateTime.utc(1980, 1, 1));
}
