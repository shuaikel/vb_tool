import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:archive/archive.dart';
import 'package:test/test.dart';

void main() {
  const sensorHeaders = <String>['应用appkey', '数据类型', '本地命名', '上报命名'];
  const backendHeaders = <String>['应用appkey', '事件id-本地命名', '事件id-上报命名'];

  test('decodes the supplied sensor template', () {
    final sensor = OpenXmlWorkbook.parse(
      File('sensor_mapping.xlsx').readAsBytesSync(),
      sourceName: 'sensor_mapping.xlsx',
    );
    final sheet = sensor.selectSingleSheetByHeaders(sensorHeaders);

    expect(sheet.name, 'Sheet1');
    expect(sheet.rows.length, 110);
    expect(sheet.cell('B2').text, '元事件');
    expect(sheet.cell('D2').text, 'Attribution');
  });

  test('keeps backend numeric lexical values exact', () {
    final workbook = OpenXmlWorkbook.parse(
      File('backend_track_mapping.xlsx').readAsBytesSync(),
      sourceName: 'backend_track_mapping.xlsx',
    );
    final sheet = workbook.selectSingleSheetByHeaders(backendHeaders);

    expect(sheet.cell('C2').lexicalValue, '9000000135');
    expect(sheet.cell('C2').type, OpenXmlCellType.number);
  });

  test('patches strings deterministically without changing unrelated cells',
      () {
    final original = File('sensor_mapping.xlsx').readAsBytesSync();
    final workbook =
        OpenXmlWorkbook.parse(original, sourceName: 'sensor_mapping.xlsx');
    final sheet = workbook.selectSingleSheetByHeaders(sensorHeaders);
    final values = <String, String>{'A2': 'sample-app-key', 'C2': 's_example'};

    final rendered = workbook.writeStrings(sheet, values);
    expect(workbook.writeStrings(sheet, values), rendered);

    final reparsed =
        OpenXmlWorkbook.parse(rendered, sourceName: 'rendered.xlsx');
    final renderedSheet = reparsed.selectSingleSheetByHeaders(sensorHeaders);
    expect(renderedSheet.cell('A2').text, 'sample-app-key');
    expect(renderedSheet.cell('C2').text, 's_example');
    expect(renderedSheet.cell('D2').text, 'Attribution');

    final originalParts = _parts(original);
    final renderedParts = _parts(rendered);
    for (final path in originalParts.keys) {
      if (path == 'xl/worksheets/sheet1.xml') continue;
      expect(renderedParts[path], originalParts[path], reason: path);
    }
    expect(
      _withoutCells(originalParts['xl/worksheets/sheet1.xml']!, {'A2', 'C2'}),
      _withoutCells(renderedParts['xl/worksheets/sheet1.xml']!, {'A2', 'C2'}),
    );
  });

  test('preserves ordered directory entries in a strictly valid ZIP', () {
    final archive = ZipDecoder().decodeBytes(
      File('sensor_mapping.xlsx').readAsBytesSync(),
    );
    archive.add(ArchiveFile.directory('custom-directory/'));
    final originalOrder = archive.map((entry) => entry.name).toList();
    final workbook = OpenXmlWorkbook.parse(
      ZipEncoder().encodeBytes(archive, modified: DateTime.utc(1980, 1, 1)),
      sourceName: 'with-directory.xlsx',
    );
    final sheet = workbook.selectSingleSheetByHeaders(sensorHeaders);
    final rendered = workbook.writeStrings(sheet, const {'A2': 'app-key'});
    final renderedArchive = ZipDecoder().decodeBytes(rendered);
    expect(renderedArchive.map((entry) => entry.name), originalOrder);
    expect(renderedArchive.last.name, 'custom-directory/');
    expect(renderedArchive.last.isFile, isFalse);

    final directory = Directory.systemTemp.createTempSync('xlsx_zip_test_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final output = File('${directory.path}/rendered.xlsx')
      ..writeAsBytesSync(rendered);
    final verification = Process.runSync('unzip', <String>['-t', output.path]);
    expect(
      verification.exitCode,
      0,
      reason: '${verification.stdout}\n${verification.stderr}',
    );
  });

  test('inserts cells into a row whose number is derived from its cells', () {
    final original = _withoutRowNumber(
      File('sensor_mapping.xlsx').readAsBytesSync(),
      2,
    );
    final workbook =
        OpenXmlWorkbook.parse(original, sourceName: 'missing-row-number.xlsx');
    final sheet = workbook.selectSingleSheetByHeaders(sensorHeaders);

    final rendered = workbook.writeStrings(
      sheet,
      const <String, String>{
        'A2': 'sample-app-key',
        'C2': 's_example',
      },
    );
    final reparsed =
        OpenXmlWorkbook.parse(rendered, sourceName: 'rendered.xlsx');
    final renderedSheet = reparsed.selectSingleSheetByHeaders(sensorHeaders);

    expect(renderedSheet.cell('A2').text, 'sample-app-key');
    expect(renderedSheet.cell('C2').text, 's_example');
    expect(renderedSheet.cell('B2').text, '元事件');
    expect(renderedSheet.cell('D2').text, 'Attribution');
  });

  test('reports stable failures for invalid workbook structure', () {
    expect(
      () => OpenXmlWorkbook.parse(const <int>[0, 1, 2], sourceName: 'bad.xlsx'),
      throwsA(isA<ToolFailure>()
          .having((failure) => failure.code, 'code', 'xlsx.archive.invalid')),
    );
    expect(
      () => OpenXmlWorkbook.parse(
        _zip(<String, String>{'xl/workbook.xml': _workbookXml}),
        sourceName: 'no-rels.xlsx',
      ),
      throwsA(isA<ToolFailure>().having(
          (failure) => failure.code, 'code', 'xlsx.relationships.missing')),
    );
  });

  test('rejects missing and ambiguous header sheets', () {
    final backend = OpenXmlWorkbook.parse(
      File('backend_track_mapping.xlsx').readAsBytesSync(),
      sourceName: 'backend_track_mapping.xlsx',
    );
    expect(
      () => backend.selectSingleSheetByHeaders(sensorHeaders),
      throwsA(isA<ToolFailure>().having(
          (failure) => failure.code, 'code', 'xlsx.sheet.headers.missing')),
    );
    final ambiguous = OpenXmlWorkbook.parse(_twoSheetWorkbook(),
        sourceName: 'ambiguous.xlsx');
    expect(
      () => ambiguous.selectSingleSheetByHeaders(sensorHeaders),
      throwsA(isA<ToolFailure>().having(
          (failure) => failure.code, 'code', 'xlsx.sheet.headers.ambiguous')),
    );
  });
}

Map<String, List<int>> _parts(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  return <String, List<int>>{
    for (final entry in archive)
      if (entry.isFile) entry.name: entry.readBytes()!,
  };
}

List<int> _withoutCells(List<int> bytes, Set<String> addresses) {
  var source = String.fromCharCodes(bytes);
  for (final address in addresses) {
    final tag = RegExp('<c\\b[^>]*\\br=["\\\']$address["\\\'][^>]*>');
    final match = tag.firstMatch(source);
    if (match == null) continue;
    final end = match.group(0)!.endsWith('/>')
        ? match.end
        : match.end +
            RegExp(r'</c\s*>').firstMatch(source.substring(match.end))!.end;
    source = source.replaceRange(match.start, end, '');
  }
  return source.codeUnits;
}

List<int> _zip(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.add(ArchiveFile.string(entry.key, entry.value));
  }
  return ZipEncoder().encodeBytes(archive, modified: DateTime.utc(1980, 1, 1));
}

List<int> _twoSheetWorkbook() => _zip(<String, String>{
      'xl/workbook.xml': '''<?xml version="1.0" encoding="UTF-8"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="first" sheetId="1" r:id="rId1"/><sheet name="second" sheetId="2" r:id="rId2"/></sheets></workbook>''',
      'xl/_rels/workbook.xml.rels': '''<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/></Relationships>''',
      'xl/worksheets/sheet1.xml': _headerSheetXml,
      'xl/worksheets/sheet2.xml': _headerSheetXml,
    });

const _workbookXml = '''<?xml version="1.0" encoding="UTF-8"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheets/></workbook>''';

const _headerSheetXml = '''<?xml version="1.0" encoding="UTF-8"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>应用appkey</t></is></c><c r="B1" t="inlineStr"><is><t>数据类型</t></is></c><c r="C1" t="inlineStr"><is><t>本地命名</t></is></c><c r="D1" t="inlineStr"><is><t>上报命名</t></is></c></row></sheetData></worksheet>''';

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
