import 'package:csv/csv.dart';

import '../errors/tool_failure.dart';

final class TemplateCsv {
  TemplateCsv._({
    required List<String> headers,
    required List<List<String>> dataRows,
    required this.standardNameColumn,
    required this.mappedNameColumn,
    required List<String> standardNames,
    required Map<String, String> existingMappings,
    required Map<String, Set<String>> sharedAliasGroups,
  })  : headers = List<String>.unmodifiable(headers),
        dataRows = List<List<String>>.unmodifiable(
          dataRows.map(List<String>.unmodifiable),
        ),
        standardNames = List<String>.unmodifiable(standardNames),
        existingMappings = Map<String, String>.unmodifiable(existingMappings),
        sharedAliasGroups = Map<String, Set<String>>.unmodifiable(
          sharedAliasGroups.map(
            (alias, names) => MapEntry<String, Set<String>>(
              alias,
              Set<String>.unmodifiable(names),
            ),
          ),
        );

  final List<String> headers;
  final List<List<String>> dataRows;
  final int standardNameColumn;
  final int mappedNameColumn;
  final List<String> standardNames;
  final Map<String, String> existingMappings;
  final Map<String, Set<String>> sharedAliasGroups;

  static TemplateCsv parse(String text) {
    final normalizedText = text.startsWith('\uFEFF') ? text.substring(1) : text;
    final parsedRows = CsvToListConverter(
      eol: _recordEol(normalizedText),
      shouldParseNumbers: false,
    ).convert(normalizedText);
    final rows = parsedRows
        .map(
          (row) => row
              .map((value) => value is String ? value : value.toString())
              .toList(),
        )
        .toList();
    if (rows.isEmpty) {
      throw _failure('csv.header.standard_name.missing');
    }

    final headers = rows.first;
    final standardNameColumn = headers.indexOf('标准字段英文名称');
    if (standardNameColumn == -1) {
      throw _failure('csv.header.standard_name.missing');
    }
    final mappedNameColumn = headers.indexOf('映射字段名');
    if (mappedNameColumn == -1) {
      throw _failure('csv.header.mapped_name.missing');
    }

    final dataRows = rows.skip(1).toList();
    final standardNames = <String>[];
    final existingMappings = <String, String>{};
    final mappedNames = <String, Set<String>>{};
    final seenStandardNames = <String>{};
    for (final row in dataRows) {
      final standardName = _cell(row, standardNameColumn);
      if (!seenStandardNames.add(standardName)) {
        throw _failure('csv.standard_name.duplicate');
      }
      standardNames.add(standardName);

      final mappedName = _cell(row, mappedNameColumn);
      if (mappedName.isEmpty) {
        continue;
      }
      existingMappings[standardName] = mappedName;
      mappedNames.putIfAbsent(mappedName, () => <String>{}).add(standardName);
    }

    final sharedAliasGroups = <String, Set<String>>{
      for (final entry in mappedNames.entries)
        if (entry.value.length > 1) entry.key: entry.value,
    };
    return TemplateCsv._(
      headers: headers,
      dataRows: dataRows,
      standardNameColumn: standardNameColumn,
      mappedNameColumn: mappedNameColumn,
      standardNames: standardNames,
      existingMappings: existingMappings,
      sharedAliasGroups: sharedAliasGroups,
    );
  }

  static String _cell(List<String> row, int column) {
    return column < row.length ? row[column] : '';
  }

  static String _recordEol(String text) {
    var insideQuotes = false;
    for (var index = 0; index < text.length; index += 1) {
      final character = text[index];
      if (character == '"') {
        if (insideQuotes && index + 1 < text.length && text[index + 1] == '"') {
          index += 1;
        } else {
          insideQuotes = !insideQuotes;
        }
        continue;
      }
      if (!insideQuotes &&
          character == '\r' &&
          index + 1 < text.length &&
          text[index + 1] == '\n') {
        return '\r\n';
      }
      if (!insideQuotes && character == '\n') {
        return '\n';
      }
    }
    return '\n';
  }

  static ToolFailure _failure(String code) {
    return ToolFailure(
      code: code,
      message: 'The CSV template is invalid.',
      details: const <String, Object?>{},
    );
  }
}
