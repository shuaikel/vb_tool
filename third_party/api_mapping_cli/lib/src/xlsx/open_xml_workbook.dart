import 'dart:collection';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../errors/tool_failure.dart';

const _spreadsheetNamespace =
    'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _officeRelationshipsNamespace =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

enum OpenXmlCellType { sharedString, inlineString, string, number }

final class OpenXmlCellValue {
  const OpenXmlCellValue({
    required this.text,
    required this.lexicalValue,
    required this.type,
  });

  final String text;
  final String lexicalValue;
  final OpenXmlCellType type;
}

final class OpenXmlSheet {
  OpenXmlSheet._({
    required this.name,
    required this.path,
    required this.document,
    required this.xmlSource,
    required this.sharedStrings,
  }) : rows = List<XmlElement>.unmodifiable(
          document
              .findAllElements('row', namespace: _spreadsheetNamespace)
              .toList(growable: false),
        );

  final String name;
  final String path;
  final XmlDocument document;
  final String xmlSource;
  final List<String> sharedStrings;
  final List<XmlElement> rows;

  OpenXmlCellValue cell(String address) {
    final element = document
        .findAllElements('c', namespace: _spreadsheetNamespace)
        .where((cell) => cell.getAttribute('r') == address)
        .cast<XmlElement?>()
        .firstWhere((cell) => cell != null, orElse: () => null);
    if (element == null) {
      return const OpenXmlCellValue(
        text: '',
        lexicalValue: '',
        type: OpenXmlCellType.number,
      );
    }
    return _decodeCell(element, sharedStrings);
  }
}

final class OpenXmlWorkbook {
  OpenXmlWorkbook._({
    required this.sourceName,
    required Map<String, _PackageEntry> packageEntries,
    required List<_SheetDescriptor> sheets,
    required this.sharedStrings,
  })  : _packageEntries = packageEntries,
        _sheets = sheets;

  final String sourceName;
  final Map<String, _PackageEntry> _packageEntries;
  final List<_SheetDescriptor> _sheets;
  final List<String> sharedStrings;

  static OpenXmlWorkbook parse(List<int> bytes, {required String sourceName}) {
    final archive = _decodeArchive(bytes, sourceName);
    final entries = <String, _PackageEntry>{};
    try {
      for (final entry in archive) {
        entries[entry.name] = _PackageEntry(
          bytes: List<int>.unmodifiable(entry.readBytes() ?? const <int>[]),
          isFile: entry.isFile,
        );
      }
    } catch (_) {
      throw _failure(
          'xlsx.archive.invalid', 'The XLSX archive is invalid.', sourceName);
    }

    final workbook = _parseEntry(
        entries, 'xl/workbook.xml', 'xlsx.workbook.missing', sourceName);
    final relationships = _parseEntry(
      entries,
      'xl/_rels/workbook.xml.rels',
      'xlsx.relationships.missing',
      sourceName,
    );
    final relationshipTargets = <String, String>{};
    try {
      for (final relationship
          in relationships.rootElement.children.whereType<XmlElement>()) {
        if (_localName(relationship) != 'Relationship') {
          continue;
        }
        final id = relationship.getAttribute('Id');
        final target = relationship.getAttribute('Target');
        if (id != null && target != null) {
          relationshipTargets[id] = _worksheetPath(target);
        }
      }
    } catch (_) {
      throw _failure('xlsx.relationships.missing',
          'Workbook relationships are invalid.', sourceName);
    }

    final descriptors = <_SheetDescriptor>[];
    try {
      for (final sheet in workbook.findAllElements('sheet',
          namespace: _spreadsheetNamespace)) {
        final name = sheet.getAttribute('name');
        final relationshipId =
            sheet.getAttribute('id', namespace: _officeRelationshipsNamespace);
        final target =
            relationshipId == null ? null : relationshipTargets[relationshipId];
        if (name == null || target == null || !entries.containsKey(target)) {
          throw StateError('Missing worksheet relationship.');
        }
        descriptors.add(_SheetDescriptor(name: name, path: target));
      }
    } catch (_) {
      throw _failure('xlsx.worksheet.missing',
          'A worksheet relationship is missing.', sourceName);
    }

    final sharedStrings = _readSharedStrings(entries, sourceName);
    return OpenXmlWorkbook._(
      sourceName: sourceName,
      packageEntries: entries,
      sheets: List<_SheetDescriptor>.unmodifiable(descriptors),
      sharedStrings: List<String>.unmodifiable(sharedStrings),
    );
  }

  OpenXmlSheet selectSingleSheetByHeaders(List<String> headers) {
    final matches = <OpenXmlSheet>[];
    for (final descriptor in _sheets) {
      final sheet = _loadSheet(descriptor);
      XmlElement? firstRow;
      for (final row in sheet.rows) {
        if (_rowNumber(row, sourceName) == 1) {
          if (firstRow != null) {
            throw _failure('xlsx.sheet.row_number.invalid',
                'More than one row has number 1.', sourceName);
          }
          firstRow = row;
        }
      }
      if (firstRow == null) continue;
      final values = firstRow
          .findElements('c', namespace: _spreadsheetNamespace)
          .map((cell) => _decodeCell(cell, sharedStrings).text)
          .toSet();
      if (headers.every(values.contains)) matches.add(sheet);
    }
    if (matches.isEmpty) {
      throw _failure('xlsx.sheet.headers.missing',
          'No worksheet has the required headers.', sourceName);
    }
    if (matches.length > 1) {
      throw _failure('xlsx.sheet.headers.ambiguous',
          'More than one worksheet has the required headers.', sourceName);
    }
    return matches.single;
  }

  List<int> writeStrings(OpenXmlSheet sheet, Map<String, String> values) {
    if (!_sheets.any((descriptor) => descriptor.path == sheet.path)) {
      throw ArgumentError.value(
          sheet, 'sheet', 'The sheet does not belong to this workbook.');
    }
    var patchedXml = sheet.xmlSource;
    for (final entry in values.entries.toList()
      ..sort((a, b) => _compareAddress(a.key, b.key))) {
      final parsed = _CellAddress.parse(entry.key);
      final row = sheet.document
          .findAllElements('row', namespace: _spreadsheetNamespace)
          .where((row) => _rowNumber(row, sourceName) == parsed.row)
          .cast<XmlElement?>()
          .firstWhere((row) => row != null, orElse: () => null);
      if (row == null) {
        throw ArgumentError.value(
            entry.key, 'values', 'Target row does not exist.');
      }
      final existing = row
          .findElements('c', namespace: _spreadsheetNamespace)
          .where((cell) => cell.getAttribute('r') == entry.key)
          .cast<XmlElement?>()
          .firstWhere((cell) => cell != null, orElse: () => null);
      final replacement = _inlineStringCell(
        entry.key,
        entry.value,
        style: existing?.getAttribute('s') ??
            _columnStyle(sheet.document, parsed.column),
      );
      patchedXml = _patchCellXml(
        patchedXml,
        address: entry.key,
        rowNumber: parsed.row,
        replacement: replacement.toXmlString(pretty: false),
      );
    }
    final updated = LinkedHashMap<String, _PackageEntry>.from(_packageEntries);
    updated[sheet.path] = _PackageEntry(
      bytes: utf8.encode(patchedXml),
      isFile: true,
    );
    final archive = Archive();
    for (final entry in updated.entries) {
      final file = ArchiveFile.bytes(
        entry.key,
        entry.value.isFile ? entry.value.bytes : const <int>[],
      );
      if (!entry.value.isFile) {
        file
          ..isFile = false
          ..compression = CompressionType.none;
      }
      file.mode = 0x1a4;
      archive.add(file);
    }
    return List<int>.unmodifiable(
      ZipEncoder().encodeBytes(archive, modified: DateTime.utc(1980, 1, 1)),
    );
  }

  OpenXmlSheet _loadSheet(_SheetDescriptor descriptor) {
    try {
      return OpenXmlSheet._(
        name: descriptor.name,
        path: descriptor.path,
        document: XmlDocument.parse(
          utf8.decode(_packageEntries[descriptor.path]!.bytes),
        ),
        xmlSource: utf8.decode(_packageEntries[descriptor.path]!.bytes),
        sharedStrings: sharedStrings,
      );
    } catch (_) {
      throw _failure('xlsx.worksheet.missing', 'The worksheet XML is invalid.',
          sourceName);
    }
  }
}

Archive _decodeArchive(List<int> bytes, String sourceName) {
  try {
    if (bytes.length < 4 ||
        bytes[0] != 0x50 ||
        bytes[1] != 0x4b ||
        (bytes[2] != 0x03 && bytes[2] != 0x05 && bytes[2] != 0x07)) {
      throw const FormatException('Not a ZIP stream.');
    }
    return ZipDecoder().decodeBytes(bytes, verify: true);
  } catch (_) {
    throw _failure(
        'xlsx.archive.invalid', 'The XLSX archive is invalid.', sourceName);
  }
}

XmlDocument _parseEntry(
  Map<String, _PackageEntry> entries,
  String path,
  String code,
  String sourceName,
) {
  final entry = entries[path];
  if (entry == null || !entry.isFile) {
    throw _failure(code, 'Required XLSX part is missing.', sourceName);
  }
  try {
    return XmlDocument.parse(utf8.decode(entry.bytes));
  } catch (_) {
    throw _failure(code, 'Required XLSX part is invalid.', sourceName);
  }
}

List<String> _readSharedStrings(
    Map<String, _PackageEntry> entries, String sourceName) {
  final entry = entries['xl/sharedStrings.xml'];
  if (entry == null || !entry.isFile) return const <String>[];
  try {
    final document = XmlDocument.parse(utf8.decode(entry.bytes));
    return document
        .findAllElements('si', namespace: _spreadsheetNamespace)
        .map((element) => element
            .findAllElements('t', namespace: _spreadsheetNamespace)
            .map((t) => t.innerText)
            .join())
        .toList(growable: false);
  } catch (_) {
    throw _failure('xlsx.shared_string.invalid',
        'Shared strings XML is invalid.', sourceName);
  }
}

OpenXmlCellValue _decodeCell(XmlElement cell, List<String> sharedStrings) {
  final type = cell.getAttribute('t');
  final value = cell
      .findElements('v', namespace: _spreadsheetNamespace)
      .map((element) => element.innerText)
      .join();
  if (type == 's') {
    final index = int.tryParse(value);
    final text = index != null && index >= 0 && index < sharedStrings.length
        ? sharedStrings[index]
        : '';
    return OpenXmlCellValue(
        text: text, lexicalValue: value, type: OpenXmlCellType.sharedString);
  }
  if (type == 'inlineStr') {
    final text = cell
        .findAllElements('t', namespace: _spreadsheetNamespace)
        .map((element) => element.innerText)
        .join();
    return OpenXmlCellValue(
        text: text, lexicalValue: value, type: OpenXmlCellType.inlineString);
  }
  if (type == 'str') {
    return OpenXmlCellValue(
        text: value, lexicalValue: value, type: OpenXmlCellType.string);
  }
  return OpenXmlCellValue(
      text: value, lexicalValue: value, type: OpenXmlCellType.number);
}

XmlElement _inlineStringCell(String address, String value, {String? style}) {
  final attributes = <XmlAttribute>[XmlAttribute(XmlName('r'), address)];
  if (style != null) attributes.add(XmlAttribute(XmlName('s'), style));
  attributes.add(XmlAttribute(XmlName('t'), 'inlineStr'));
  final textAttributes = RegExp(r'^\s|\s$').hasMatch(value)
      ? <XmlAttribute>[XmlAttribute(XmlName('space', 'xml'), 'preserve')]
      : const <XmlAttribute>[];
  return XmlElement(
    XmlName('c'),
    attributes,
    <XmlNode>[
      XmlElement(XmlName('is'), const <XmlAttribute>[], <XmlNode>[
        XmlElement(XmlName('t'), textAttributes, <XmlNode>[XmlText(value)])
      ])
    ],
  );
}

String _patchCellXml(
  String source, {
  required String address,
  required int rowNumber,
  required String replacement,
}) {
  final existing = _findElement(source, 'c', address: address);
  if (existing != null) {
    return source.replaceRange(existing.start, existing.end, replacement);
  }
  final row = _findRowElement(source, rowNumber);
  if (row == null) {
    throw ArgumentError.value(address, 'values', 'Target row does not exist.');
  }
  final rowContent = source.substring(row.openEnd, row.closeStart);
  final parsed = _CellAddress.parse(address);
  var insertAt = row.closeStart;
  for (final match
      in RegExp(r'<(?:[A-Za-z_][\w.-]*:)?c\b[^>]*>').allMatches(rowContent)) {
    final candidate = _attributeValue(match.group(0)!, 'r');
    if (candidate != null &&
        _CellAddress.parse(candidate).column > parsed.column) {
      insertAt = row.openEnd + match.start;
      break;
    }
  }
  return source.replaceRange(insertAt, insertAt, replacement);
}

_XmlSpan? _findRowElement(String source, int rowNumber) {
  final tag = RegExp(r'<(?:[A-Za-z_][\w.-]*:)?row\b[^>]*>');
  for (final match in tag.allMatches(source)) {
    final openTag = match.group(0)!;
    final openEnd = match.end;
    final isSelfClosing = openTag.endsWith('/>');
    final close = isSelfClosing
        ? null
        : RegExp(r'</(?:[A-Za-z_][\w.-]*:)?row\s*>')
            .firstMatch(source.substring(openEnd));
    if (!isSelfClosing && close == null) {
      throw const FormatException('Unclosed XML element.');
    }
    final closeStart = isSelfClosing ? match.end : openEnd + close!.start;
    final end = isSelfClosing ? match.end : openEnd + close!.end;
    final declared = _attributeValue(openTag, 'r');
    if (declared == rowNumber.toString()) {
      return _XmlSpan(match.start, end, openEnd, closeStart);
    }
    if (declared != null || isSelfClosing) {
      continue;
    }
    final inferred = <int>{};
    final content = source.substring(openEnd, closeStart);
    for (final cell
        in RegExp(r'<(?:[A-Za-z_][\w.-]*:)?c\b[^>]*>').allMatches(content)) {
      final address = _attributeValue(cell.group(0)!, 'r');
      if (address != null) {
        inferred.add(_CellAddress.parse(address).row);
      }
    }
    if (inferred.length == 1 && inferred.single == rowNumber) {
      return _XmlSpan(match.start, end, openEnd, closeStart);
    }
  }
  return null;
}

_XmlSpan? _findElement(String source, String localName,
    {required String address}) {
  final tag = RegExp('<(?:[A-Za-z_][\\w.-]*:)?$localName\\b[^>]*>');
  for (final match in tag.allMatches(source)) {
    if (_attributeValue(match.group(0)!, 'r') != address) {
      continue;
    }
    final openEnd = match.end;
    if (match.group(0)!.endsWith('/>')) {
      return _XmlSpan(match.start, match.end, openEnd, match.end);
    }
    final close = RegExp('</(?:[A-Za-z_][\\w.-]*:)?$localName\\s*>')
        .firstMatch(source.substring(openEnd));
    if (close == null) {
      throw const FormatException('Unclosed XML element.');
    }
    final closeStart = openEnd + close.start;
    return _XmlSpan(match.start, openEnd + close.end, openEnd, closeStart);
  }
  return null;
}

String? _attributeValue(String tag, String name) {
  final match = RegExp('\\b$name\\s*=\\s*(["\\\'])(.*?)\\1').firstMatch(tag);
  return match?.group(2);
}

String? _columnStyle(XmlDocument document, int column) {
  for (final col
      in document.findAllElements('col', namespace: _spreadsheetNamespace)) {
    final min = int.tryParse(col.getAttribute('min') ?? '');
    final max = int.tryParse(col.getAttribute('max') ?? '');
    if (min != null && max != null && min <= column && column <= max) {
      return col.getAttribute('style');
    }
  }
  return null;
}

String _worksheetPath(String target) {
  final normalized = target.replaceAll('\\', '/');
  if (normalized.startsWith('/')) {
    return normalized.substring(1);
  }
  final parts = <String>['xl'];
  for (final part in normalized.split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      if (parts.length > 1) {
        parts.removeLast();
      }
    } else {
      parts.add(part);
    }
  }
  return parts.join('/');
}

String _localName(XmlElement element) => element.name.local;

ToolFailure _failure(String code, String message, String sourceName) =>
    ToolFailure(
      code: code,
      message: message,
      details: <String, Object?>{'source': sourceName},
    );

int? _rowNumber(XmlElement row, String sourceName) {
  final declared = row.getAttribute('r');
  if (declared != null) {
    final number = int.tryParse(declared);
    if (number == null || number < 1) {
      throw _failure('xlsx.sheet.row_number.invalid',
          'A worksheet row number is invalid.', sourceName);
    }
    return number;
  }
  final numbers = <int>{};
  for (final cell in row.findElements('c', namespace: _spreadsheetNamespace)) {
    final reference = cell.getAttribute('r') ?? '';
    final match = RegExp(r'^[A-Z]+([1-9][0-9]*)$').firstMatch(reference);
    if (match == null) {
      throw _failure('xlsx.sheet.row_number.invalid',
          'A worksheet cell reference is invalid.', sourceName);
    }
    numbers.add(int.parse(match.group(1)!));
  }
  if (numbers.isEmpty) return null;
  if (numbers.length != 1) {
    throw _failure('xlsx.sheet.row_number.invalid',
        'Worksheet cells disagree about their row number.', sourceName);
  }
  return numbers.single;
}

int _compareAddress(String left, String right) {
  final a = _CellAddress.parse(left);
  final b = _CellAddress.parse(right);
  final row = a.row.compareTo(b.row);
  return row == 0 ? a.column.compareTo(b.column) : row;
}

final class _SheetDescriptor {
  const _SheetDescriptor({required this.name, required this.path});
  final String name;
  final String path;
}

final class _PackageEntry {
  const _PackageEntry({required this.bytes, required this.isFile});
  final List<int> bytes;
  final bool isFile;
}

final class _XmlSpan {
  const _XmlSpan(this.start, this.end, this.openEnd, this.closeStart);
  final int start;
  final int end;
  final int openEnd;
  final int closeStart;
}

final class _CellAddress {
  const _CellAddress(this.column, this.row);
  final int column;
  final int row;

  static _CellAddress parse(String value) {
    final match = RegExp(r'^([A-Z]+)([1-9][0-9]*)$').firstMatch(value);
    if (match == null) {
      throw ArgumentError.value(
          value, 'address', 'Expected an A1 cell address.');
    }
    var column = 0;
    for (final codeUnit in match.group(1)!.codeUnits) {
      column = column * 26 + codeUnit - 64;
    }
    return _CellAddress(column, int.parse(match.group(2)!));
  }
}
