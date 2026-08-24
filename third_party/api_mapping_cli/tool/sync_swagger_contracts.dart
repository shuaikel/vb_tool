import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

void main(List<String> arguments) {
  final options = _Options.parse(arguments);
  final swagger = jsonDecode(File(options.swaggerPath).readAsStringSync())
      as Map<String, dynamic>;
  final definitions = (swagger['definitions'] as Map<String, dynamic>?) ??
      const <String, dynamic>{};
  final contractDirectory = Directory(options.contractDirectory);
  final catalogFile =
      File(p.join(contractDirectory.path, 'ENDPOINT_CONTRACTS.md'));
  final existingNames = _readCatalogNames(catalogFile);
  final usedFileNames = <String>{...existingNames.values};
  final contracts = <_GeneratedContract>[];

  final paths = swagger['paths'] as Map<String, dynamic>;
  for (final pathEntry in paths.entries) {
    final methods = pathEntry.value as Map<String, dynamic>;
    for (final methodEntry in methods.entries) {
      final method = methodEntry.key.toUpperCase();
      final operation = methodEntry.value as Map<String, dynamic>;
      final identity = '$method ${pathEntry.key}';
      final fileName = existingNames[identity] ??
          _allocateFileName(operation, pathEntry.key, method, usedFileNames);
      usedFileNames.add(fileName);
      contracts.add(
        _buildContract(
          path: pathEntry.key,
          method: method,
          fileName: fileName,
          operation: operation,
          definitions: definitions,
        ),
      );
    }
  }
  contracts.sort((left, right) => left.fileName.compareTo(right.fileName));

  if (options.analyzeOnly) {
    _analyzeRequestDifferences(contracts, contractDirectory);
    stdout.writeln('operations=${contracts.length}');
    stdout.writeln(
      'requestParameters=${contracts.fold<int>(0, (sum, item) => sum + item.requestParameters.length)}',
    );
    stdout.writeln(
      'responseParameters=${contracts.fold<int>(0, (sum, item) => sum + item.responseParameters.length)}',
    );
    final templateNames = _templateStandardNames(File(options.templatePath));
    final contractNames = _contractStandardNames(contracts);
    stdout.writeln(
      'templateMissingParameters=${contractNames.difference(templateNames).length}',
    );
    return;
  }

  if (!contractDirectory.existsSync()) {
    contractDirectory.createSync(recursive: true);
  }
  var changed = 0;
  for (final contract in contracts) {
    final file = File(p.join(contractDirectory.path, contract.fileName));
    final generated = contract.toYaml();
    if (!file.existsSync() || file.readAsStringSync() != generated) {
      changed += 1;
      if (!options.checkOnly) {
        file.writeAsStringSync(generated);
      }
    }
  }
  final catalog = _catalog(contracts);
  if (!catalogFile.existsSync() || catalogFile.readAsStringSync() != catalog) {
    changed += 1;
    if (!options.checkOnly) {
      catalogFile.writeAsStringSync(catalog);
    }
  }
  final templateFile = File(options.templatePath);
  final template = _synchronizedTemplate(templateFile, contracts);
  if (!templateFile.existsSync() ||
      templateFile.readAsStringSync() != template) {
    changed += 1;
    if (!options.checkOnly) {
      templateFile.writeAsStringSync(template);
    }
  }

  final generatedFileNames = contracts.map((item) => item.fileName).toSet();
  final stale = contractDirectory
      .listSync()
      .whereType<File>()
      .map((file) => p.basename(file.path))
      .where((name) => name.endsWith('.yaml'))
      .where((name) => !generatedFileNames.contains(name))
      .toList()
    ..sort();
  if (stale.isNotEmpty) {
    stderr.writeln(
      'Stale YAML contracts were not deleted: ${stale.join(', ')}',
    );
    exitCode = 2;
    return;
  }
  if (options.checkOnly && changed != 0) {
    stderr.writeln('$changed generated contract artifacts are out of date.');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    '${options.checkOnly ? 'Checked' : 'Synchronized'} '
    '${contracts.length} Swagger endpoint contracts; changed=$changed.',
  );
}

final class _Options {
  const _Options({
    required this.swaggerPath,
    required this.contractDirectory,
    required this.templatePath,
    required this.checkOnly,
    required this.analyzeOnly,
  });

  final String swaggerPath;
  final String contractDirectory;
  final String templatePath;
  final bool checkOnly;
  final bool analyzeOnly;

  static _Options parse(List<String> arguments) {
    String? swaggerPath;
    var contractDirectory = 'contracts/endpoints';
    var templatePath = 'legacy_mapping.csv';
    var checkOnly = false;
    var analyzeOnly = false;
    for (var index = 0; index < arguments.length; index += 1) {
      switch (arguments[index]) {
        case '--swagger':
          swaggerPath = arguments[++index];
        case '--contracts':
          contractDirectory = arguments[++index];
        case '--template':
          templatePath = arguments[++index];
        case '--check':
          checkOnly = true;
        case '--analyze':
          analyzeOnly = true;
        default:
          throw ArgumentError('Unknown argument: ${arguments[index]}');
      }
    }
    if (swaggerPath == null) {
      throw ArgumentError('Missing required --swagger <path>.');
    }
    return _Options(
      swaggerPath: swaggerPath,
      contractDirectory: contractDirectory,
      templatePath: templatePath,
      checkOnly: checkOnly,
      analyzeOnly: analyzeOnly,
    );
  }
}

Set<String> _contractStandardNames(List<_GeneratedContract> contracts) =>
    <String>{
      for (final contract in contracts)
        for (final parameter in <_Parameter>[
          ...contract.requestParameters,
          ...contract.responseParameters,
        ])
          parameter.standardName,
    };

Set<String> _templateStandardNames(File file) {
  if (!file.existsSync()) {
    return <String>{};
  }
  final text = file.readAsStringSync();
  final rows = CsvToListConverter(
    eol: _recordEol(text),
    shouldParseNumbers: false,
  ).convert(text);
  if (rows.isEmpty) {
    return <String>{};
  }
  final headers = rows.first.map((cell) => cell.toString()).toList();
  final standardNameColumn = headers.indexOf('标准字段英文名称');
  if (standardNameColumn == -1) {
    throw StateError('Template is missing 标准字段英文名称: ${file.path}');
  }
  return <String>{
    for (final row in rows.skip(1))
      if (standardNameColumn < row.length) row[standardNameColumn].toString(),
  };
}

String _synchronizedTemplate(
  File file,
  List<_GeneratedContract> contracts,
) {
  final sourceText =
      file.existsSync() ? file.readAsStringSync() : '"标准字段英文名称","映射字段名"\n';
  final existingNames =
      file.existsSync() ? _templateStandardNames(file) : const <String>{};
  final missingNames = _contractStandardNames(contracts)
      .difference(existingNames)
      .toList()
    ..sort();
  if (missingNames.isEmpty) {
    return sourceText;
  }
  final output = StringBuffer(sourceText);
  if (!sourceText.endsWith('\n')) {
    output.writeln();
  }
  for (final standardName in missingNames) {
    output.writeln('${jsonEncode(standardName)},');
  }
  return output.toString();
}

String _recordEol(String text) => text.contains('\r\n') ? '\r\n' : '\n';

Map<String, String> _readCatalogNames(File catalogFile) {
  if (!catalogFile.existsSync()) {
    return <String, String>{};
  }
  final row = RegExp(
    r'^\| `([^`]*)` \| `([^`]*)` \| `([^`]*)` \|',
    multiLine: true,
  );
  return <String, String>{
    for (final match in row.allMatches(catalogFile.readAsStringSync()))
      '${match.group(2)} ${match.group(1)}': match.group(3)!,
  };
}

String _allocateFileName(
  Map<String, dynamic> operation,
  String path,
  String method,
  Set<String> used,
) {
  final operationId = operation['operationId'] as String? ?? '';
  var baseName = operationId.replaceFirst(
    RegExp('Using$method(?:_\\d+)?\$'),
    '',
  );
  if (baseName.isEmpty) {
    baseName = path.split('/').where((part) => part.isNotEmpty).lastOrNull ??
        'endpoint';
  }
  baseName = baseName.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
  var fileName = '$baseName.yaml';
  var suffix = 1;
  while (used.contains(fileName)) {
    fileName = '${baseName}_${suffix++}.yaml';
  }
  return fileName;
}

_GeneratedContract _buildContract({
  required String path,
  required String method,
  required String fileName,
  required Map<String, dynamic> operation,
  required Map<String, dynamic> definitions,
}) {
  final summary = _text(operation['summary'], 'Swagger接口');
  final tags = (operation['tags'] as List<dynamic>? ?? const <dynamic>[])
      .map((tag) => tag.toString())
      .join(',');
  final requestParameters = _requestParameters(operation, definitions);
  final responseSchema =
      ((operation['responses'] as Map<String, dynamic>?)?['200']
          as Map<String, dynamic>?)?['schema'] as Map<String, dynamic>?;
  final responseParameters = <String, _Parameter>{};
  if (responseSchema != null) {
    _collectResponseParameters(
      responseSchema,
      definitions,
      responseParameters,
      <String>{},
    );
  }
  return _GeneratedContract(
    path: path,
    method: method,
    fileName: fileName,
    endpoint: p.basenameWithoutExtension(fileName),
    description: '$method $path；$summary；标签：${tags.isEmpty ? 'default' : tags}',
    summary: summary,
    requestParameters: requestParameters.values.toList(),
    responseDartType:
        responseSchema == null ? 'dynamic' : _dartType(responseSchema),
    responseParameters: responseParameters.values.toList(),
  );
}

Map<String, _Parameter> _requestParameters(
  Map<String, dynamic> operation,
  Map<String, dynamic> definitions,
) {
  final result = <String, _Parameter>{};
  final parameters =
      operation['parameters'] as List<dynamic>? ?? const <dynamic>[];
  for (final value in parameters) {
    final parameter = value as Map<String, dynamic>;
    if (parameter['in'] == 'body') {
      final schema = parameter['schema'] as Map<String, dynamic>?;
      if (schema == null) {
        continue;
      }
      final businessSchema = _requestBusinessSchema(schema, definitions);
      _collectRequestParameters(
        businessSchema,
        definitions,
        result,
        <String>{},
      );
      continue;
    }
    final name = parameter['name'] as String?;
    if (name == null || name.isEmpty) {
      continue;
    }
    _mergeParameter(
      result,
      _Parameter(
        standardName: name,
        dartType: _dartType(parameter),
        description: _text(parameter['description'], 'Swagger请求参数'),
      ),
    );
  }
  return result;
}

void _collectRequestParameters(
  Map<String, dynamic> schema,
  Map<String, dynamic> definitions,
  Map<String, _Parameter> output,
  Set<String> visitedDefinitions,
) {
  final reference = schema[r'$ref'] as String?;
  if (reference != null) {
    final name = _referenceName(reference);
    if (!visitedDefinitions.add(name)) {
      return;
    }
    final definition = definitions[name] as Map<String, dynamic>?;
    if (definition != null) {
      _collectRequestParameters(
        definition,
        definitions,
        output,
        visitedDefinitions,
      );
    }
    return;
  }
  if (schema['type'] == 'array') {
    final items = schema['items'] as Map<String, dynamic>?;
    if (items != null) {
      _collectRequestParameters(
        items,
        definitions,
        output,
        visitedDefinitions,
      );
    }
    return;
  }
  final properties = schema['properties'] as Map<String, dynamic>?;
  if (properties == null) {
    return;
  }
  for (final property in properties.entries) {
    final propertySchema = property.value as Map<String, dynamic>;
    _mergeParameter(
      output,
      _Parameter(
        standardName: property.key,
        dartType: _dartType(propertySchema),
        description: _text(
          propertySchema['description'],
          'Swagger请求参数',
        ),
      ),
    );
    _collectRequestParameters(
      propertySchema,
      definitions,
      output,
      visitedDefinitions,
    );
  }
}

Map<String, dynamic> _requestBusinessSchema(
  Map<String, dynamic> schema,
  Map<String, dynamic> definitions,
) {
  final resolved = _resolve(schema, definitions);
  final properties = resolved['properties'] as Map<String, dynamic>?;
  final param = properties?['param'] as Map<String, dynamic>?;
  if (param != null) {
    return param;
  }
  return schema;
}

void _collectResponseParameters(
  Map<String, dynamic> schema,
  Map<String, dynamic> definitions,
  Map<String, _Parameter> output,
  Set<String> visitedDefinitions,
) {
  final reference = schema[r'$ref'] as String?;
  if (reference != null) {
    final name = _referenceName(reference);
    if (!visitedDefinitions.add(name)) {
      return;
    }
    final definition = definitions[name] as Map<String, dynamic>?;
    if (definition != null) {
      _collectResponseParameters(
        definition,
        definitions,
        output,
        visitedDefinitions,
      );
    }
    return;
  }
  if (schema['type'] == 'array') {
    final items = schema['items'] as Map<String, dynamic>?;
    if (items != null) {
      _collectResponseParameters(
        items,
        definitions,
        output,
        visitedDefinitions,
      );
    }
    return;
  }
  final properties = schema['properties'] as Map<String, dynamic>?;
  if (properties == null) {
    return;
  }
  for (final property in properties.entries) {
    final propertySchema = property.value as Map<String, dynamic>;
    _mergeParameter(
      output,
      _Parameter(
        standardName: property.key,
        dartType: _dartType(propertySchema),
        description: _text(
          propertySchema['description'],
          'Swagger响应参数',
        ),
      ),
    );
    _collectResponseParameters(
      propertySchema,
      definitions,
      output,
      visitedDefinitions,
    );
  }
}

Map<String, dynamic> _resolve(
  Map<String, dynamic> schema,
  Map<String, dynamic> definitions,
) {
  final reference = schema[r'$ref'] as String?;
  if (reference == null) {
    return schema;
  }
  return definitions[_referenceName(reference)] as Map<String, dynamic>? ??
      schema;
}

String _referenceName(String reference) => reference.split('/').last;

String _dartType(Map<String, dynamic> schema) {
  if (schema[r'$ref'] != null) {
    return 'Map<String, dynamic>';
  }
  return switch (schema['type']) {
    'string' => 'String',
    'integer' => 'int',
    'number' => 'double',
    'boolean' => 'bool',
    'array' => _arrayDartType(schema['items'] as Map<String, dynamic>?),
    'object' => 'Map<String, dynamic>',
    _ => 'dynamic',
  };
}

String _arrayDartType(Map<String, dynamic>? items) {
  if (items == null) {
    return 'List<dynamic>';
  }
  if (items[r'$ref'] != null || items['type'] == 'object') {
    return 'List<Map<String, dynamic>>';
  }
  return switch (items['type']) {
    'string' => 'List<String>',
    'integer' => 'List<int>',
    'number' => 'List<double>',
    'boolean' => 'List<bool>',
    _ => 'List<dynamic>',
  };
}

void _mergeParameter(Map<String, _Parameter> output, _Parameter incoming) {
  final existing = output[incoming.standardName];
  if (existing == null) {
    output[incoming.standardName] = incoming;
    return;
  }
  output[incoming.standardName] = _Parameter(
    standardName: existing.standardName,
    dartType: _mergeDartTypes(existing.dartType, incoming.dartType),
    description: existing.description == 'Swagger响应参数' ||
            existing.description == 'Swagger请求参数'
        ? incoming.description
        : existing.description,
  );
}

String _mergeDartTypes(String first, String second) {
  if (first == second) {
    return first;
  }
  if ({first, second}.containsAll(<String>{'int', 'double'})) {
    return 'double';
  }
  if (first.startsWith('List<') && second.startsWith('List<')) {
    return 'List<dynamic>';
  }
  return 'dynamic';
}

String _text(Object? value, String fallback) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

void _analyzeRequestDifferences(
  List<_GeneratedContract> contracts,
  Directory directory,
) {
  var mismatches = 0;
  for (final contract in contracts) {
    final file = File(p.join(directory.path, contract.fileName));
    if (!file.existsSync()) {
      stdout.writeln(
          'NEW ${contract.method} ${contract.path} ${contract.fileName}');
      continue;
    }
    final document = loadYaml(file.readAsStringSync()) as YamlMap;
    final current = <String>{
      for (final item in document['parameters'] as YamlList)
        (item as YamlMap)['standardName'] as String,
    };
    final generated = contract.requestParameters
        .map((parameter) => parameter.standardName)
        .toSet();
    if (current.length != generated.length || !current.containsAll(generated)) {
      mismatches += 1;
      if (mismatches <= 40) {
        final removed = current.difference(generated).toList()..sort();
        final added = generated.difference(current).toList()..sort();
        stdout.writeln(
          'REQUEST_DIFF ${contract.fileName} removed=$removed added=$added',
        );
      }
    }
  }
  stdout.writeln('requestDefinitionMismatches=$mismatches');
}

String _catalog(List<_GeneratedContract> contracts) {
  final output = StringBuffer()
    ..writeln('# 内置接口 contract 对照表')
    ..writeln()
    ..writeln(
      '本表由 `contracts/endpoints/*.yaml` 中的 ${contracts.length} 个接口契约整理而成，'
      '供配置 `app_contract.yaml` 的 `contract` 字段时查询。可使用 `Ctrl/Cmd + F` '
      '按接口路径、方法、contract 文件名或描述搜索。',
    )
    ..writeln()
    ..writeln(
      '“描述”取自原始 YAML 的 `description` 字段，即第一个与第二个中文分号之间的内容。'
      '非标准参数结构的接口请同时查看[接口契约例外报告](EXTRACTION_EXCEPTIONS.md)。',
    )
    ..writeln()
    ..writeln('| 接口路径 | 方法 | contract | 描述 |')
    ..writeln('| --- | --- | --- | --- |');
  for (final contract in contracts) {
    output.writeln(
      '| `${_markdownCell(contract.path)}` '
      '| `${contract.method}` '
      '| `${contract.fileName}` '
      '| ${_markdownCell(contract.summary)} |',
    );
  }
  return output.toString();
}

String _markdownCell(String value) => value.replaceAll('|', r'\|');

final class _GeneratedContract {
  const _GeneratedContract({
    required this.path,
    required this.method,
    required this.fileName,
    required this.endpoint,
    required this.description,
    required this.summary,
    required this.requestParameters,
    required this.responseDartType,
    required this.responseParameters,
  });

  final String path;
  final String method;
  final String fileName;
  final String endpoint;
  final String description;
  final String summary;
  final List<_Parameter> requestParameters;
  final String responseDartType;
  final List<_Parameter> responseParameters;

  String toYaml() {
    final output = StringBuffer()
      ..writeln('schemaVersion: 2')
      ..writeln('endpoint: ${jsonEncode(endpoint)}')
      ..writeln('description: ${jsonEncode(description)}')
      ..writeln('verified: true');
    _writeParameters(output, 'parameters', requestParameters);
    output.writeln('response:');
    output.writeln('  dartType: ${jsonEncode(responseDartType)}');
    _writeParameters(output, '  parameters', responseParameters);
    return output.toString();
  }
}

void _writeParameters(
  StringBuffer output,
  String field,
  List<_Parameter> parameters,
) {
  if (parameters.isEmpty) {
    output.writeln('$field: []');
    return;
  }
  output.writeln('$field:');
  final indent = field.startsWith('  ') ? '    ' : '  ';
  for (final parameter in parameters) {
    output
      ..writeln('$indent- standardName: ${jsonEncode(parameter.standardName)}')
      ..writeln('$indent  dartType: ${jsonEncode(parameter.dartType)}')
      ..writeln('$indent  required: false')
      ..writeln('$indent  description: ${jsonEncode(parameter.description)}')
      ..writeln('$indent  verified: true');
  }
}

final class _Parameter {
  const _Parameter({
    required this.standardName,
    required this.dartType,
    required this.description,
  });

  final String standardName;
  final String dartType;
  final String description;
}

extension<T> on Iterable<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
