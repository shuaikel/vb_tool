import 'package:xml/xml.dart';

import '../errors/tool_failure.dart';
import '../model/tracking_mapping.dart';
import 'open_xml_workbook.dart';

const _headers = <String>['应用appkey', '数据类型', '本地命名', '上报命名'];
const _namespace = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';

final class SensorMappingWorkbook {
  SensorMappingWorkbook._({
    required OpenXmlWorkbook workbook,
    required OpenXmlSheet sheet,
    required List<SensorTemplateRow> rows,
    required Map<String, String> columns,
    required this.sourceName,
  })  : _workbook = workbook,
        _sheet = sheet,
        _columns = columns,
        rows = List<SensorTemplateRow>.unmodifiable(rows);

  final OpenXmlWorkbook _workbook;
  final OpenXmlSheet _sheet;
  final List<SensorTemplateRow> rows;
  final Map<String, String> _columns;
  final String sourceName;

  static SensorMappingWorkbook parse(List<int> bytes,
      {required String sourceName}) {
    final workbook = OpenXmlWorkbook.parse(bytes, sourceName: sourceName);
    final sheet = workbook.selectSingleSheetByHeaders(_headers);
    final columns = _headerColumns(sheet, sourceName);
    final rows = <SensorTemplateRow>[];
    final identities = <SensorMappingIdentity>{};
    final appKeys = <String>{};
    final localNames = <String>{};

    for (final row in sheet.rows) {
      final rowNumber = _rowNumber(row, sourceName);
      if (rowNumber == null || rowNumber == 1) continue;
      final dataTypeLabel = sheet.cell('${columns['数据类型']}$rowNumber').text;
      final dataType = SensorDataType.fromLabel(dataTypeLabel);
      if (dataType == null) {
        throw _failure('sensor_workbook.data_type.invalid', sourceName,
            rowNumber: rowNumber);
      }
      final reportName = sheet.cell('${columns['上报命名']}$rowNumber').text;
      if (reportName.isEmpty) {
        throw _failure('sensor_workbook.report_name.blank', sourceName,
            rowNumber: rowNumber);
      }
      final identity = SensorMappingIdentity(
        dataType: dataType,
        reportName: reportName,
      );
      if (!identities.add(identity)) {
        throw _failure('sensor_workbook.identity.duplicate', sourceName,
            rowNumber: rowNumber);
      }
      final appKey =
          _optional(sheet.cell('${columns['应用appkey']}$rowNumber').text);
      if (appKey != null) appKeys.add(appKey);
      final localName =
          _optional(sheet.cell('${columns['本地命名']}$rowNumber').text);
      if (localName != null) {
        if (localName != localName.trim()) {
          throw _failure('sensor_workbook.local_name.whitespace', sourceName,
              rowNumber: rowNumber);
        }
        if (!localNames.add(localName)) {
          throw _failure('sensor_workbook.local_name.duplicate', sourceName,
              rowNumber: rowNumber);
        }
      }
      rows.add(SensorTemplateRow(
        rowNumber: rowNumber,
        dataType: dataType,
        reportName: reportName,
        importedAppKey: appKey,
        importedLocalName: localName,
      ));
    }
    if (appKeys.length > 1) {
      throw _failure('sensor_workbook.app_key.duplicate', sourceName);
    }
    return SensorMappingWorkbook._(
      workbook: workbook,
      sheet: sheet,
      rows: rows,
      columns: columns,
      sourceName: sourceName,
    );
  }

  List<int> render({
    required String appKey,
    required Map<SensorMappingIdentity, String> localNames,
  }) {
    final values = <String, String>{};
    for (final row in rows) {
      final name = localNames[row.identity];
      if (name == null) {
        throw _failure('sensor_workbook.local_name.missing', sourceName,
            rowNumber: row.rowNumber);
      }
      values['${_columns['应用appkey']}${row.rowNumber}'] = appKey;
      values['${_columns['本地命名']}${row.rowNumber}'] = name;
    }
    return _workbook.writeStrings(_sheet, values);
  }
}

Map<String, String> _headerColumns(OpenXmlSheet sheet, String sourceName) {
  final headerRows = sheet.rows
      .where((row) => _rowNumber(row, sourceName) == 1)
      .toList(growable: false);
  if (headerRows.length != 1) {
    throw _failure('sensor_workbook.header.invalid', sourceName);
  }
  final header = headerRows.single;
  final columns = <String, String>{};
  for (final cell in header.findElements('c', namespace: _namespace)) {
    final address = cell.getAttribute('r') ?? '';
    final column = RegExp(r'^([A-Z]+)1$').firstMatch(address)?.group(1);
    if (column == null) continue;
    final value = sheet.cell(address).text;
    if (_headers.contains(value)) columns[value] = column;
  }
  if (_headers.any((header) => !columns.containsKey(header))) {
    throw _failure('sensor_workbook.header.invalid', sourceName);
  }
  return Map<String, String>.unmodifiable(columns);
}

String? _optional(String value) => value.isEmpty ? null : value;

int? _rowNumber(XmlElement row, String sourceName) {
  final declared = row.getAttribute('r');
  if (declared != null) {
    final rowNumber = int.tryParse(declared);
    if (rowNumber == null || rowNumber < 1) {
      throw _failure('sensor_workbook.row_number.invalid', sourceName);
    }
    return rowNumber;
  }
  final numbers = <int>{};
  for (final cell in row.findElements('c', namespace: _namespace)) {
    final reference = cell.getAttribute('r') ?? '';
    final match = RegExp(r'^[A-Z]+([1-9][0-9]*)$').firstMatch(reference);
    if (match == null) {
      throw _failure('sensor_workbook.row_number.invalid', sourceName);
    }
    numbers.add(int.parse(match.group(1)!));
  }
  if (numbers.isEmpty) return null;
  if (numbers.length != 1) {
    throw _failure('sensor_workbook.row_number.invalid', sourceName);
  }
  return numbers.single;
}

ToolFailure _failure(String code, String sourceName, {int? rowNumber}) =>
    ToolFailure(
      code: code,
      message: 'The Sensors Analytics workbook is invalid.',
      details: <String, Object?>{
        'source': sourceName,
        if (rowNumber != null) 'row': rowNumber,
      },
    );
