import 'package:csv/csv.dart';

import '../csv/template_csv.dart';
import '../model/mapping_lock.dart';

final class CsvGenerator {
  const CsvGenerator();

  String generate({
    required TemplateCsv template,
    required MappingLock lock,
  }) {
    final templateNames = template.standardNames.toSet();
    final rows = <List<String>>[List<String>.from(template.headers)];
    final requiredLength =
        template.standardNameColumn > template.mappedNameColumn
            ? template.standardNameColumn + 1
            : template.mappedNameColumn + 1;
    for (final originalRow in template.dataRows) {
      final row = List<String>.from(originalRow);
      while (row.length < requiredLength) {
        row.add('');
      }
      final standardName = row[template.standardNameColumn];
      row[template.mappedNameColumn] =
          lock.parameters[standardName]?.wireName ?? '';
      rows.add(row);
    }

    final missingNames = lock.parameters.keys
        .where((standardName) => !templateNames.contains(standardName))
        .toList()
      ..sort();
    for (final standardName in missingNames) {
      final row = List<String>.filled(template.headers.length, '');
      while (row.length < requiredLength) {
        row.add('');
      }
      row[template.standardNameColumn] = standardName;
      row[template.mappedNameColumn] = lock.parameters[standardName]!.wireName;
      rows.add(row);
    }

    return '${const ListToCsvConverter(eol: '\n', delimitAllFields: true).convert(rows)}\n';
  }
}
