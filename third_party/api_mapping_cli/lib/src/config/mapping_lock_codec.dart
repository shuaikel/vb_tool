import 'dart:convert';

import 'package:yaml/yaml.dart';

import '../errors/tool_failure.dart';
import '../model/mapping_lock.dart';

final class MappingLockCodec {
  const MappingLockCodec();

  MappingLock parse(String yamlText, {required String sourceName}) {
    final document = loadYaml(yamlText);
    if (document is! YamlMap) {
      throw _failure(
        'lock.schema.unsupported',
        'The mapping lock must be a YAML mapping.',
        sourceName,
      );
    }
    final schemaVersion = document['schemaVersion'];
    if (schemaVersion is! int || schemaVersion != 1) {
      throw _failure(
        'lock.schema.unsupported',
        'Only schema version 1 is supported.',
        sourceName,
      );
    }

    final parameters = document['parameters'];
    if (parameters is! YamlMap) {
      throw _failure(
        'lock.schema.unsupported',
        'The lock parameters must be a YAML mapping.',
        sourceName,
      );
    }

    final entries = <String, MappingEntry>{};
    for (final parameter in parameters.entries) {
      final standardName = _requireText(
        parameter.key,
        code: 'lock.parameter.name.empty',
        field: 'parameters',
        sourceName: sourceName,
      );
      if (parameter.value is! YamlMap) {
        throw _failure(
          'lock.schema.unsupported',
          'Each lock parameter must be a YAML mapping.',
          sourceName,
        );
      }
      final node = parameter.value as YamlMap;
      final sourceValue = _requireText(
        node['source'],
        code: 'lock.parameter.source.invalid',
        field: 'parameters.$standardName.source',
        sourceName: sourceName,
      );
      final source = switch (sourceValue) {
        'imported' => MappingSource.imported,
        'generated' => MappingSource.generated,
        _ => throw _failure(
            'lock.parameter.source.invalid',
            'The parameter source must be imported or generated.',
            sourceName,
            field: 'parameters.$standardName.source',
            value: sourceValue,
          ),
      };
      final retained = node['retained'];
      if (retained is! bool) {
        throw _failure(
          'lock.parameter.retained.invalid',
          'The parameter retained value must be a boolean.',
          sourceName,
        );
      }
      entries[standardName] = MappingEntry(
        wireName: _requireText(
          node['wireName'],
          code: 'lock.parameter.wire_name.empty',
          field: 'parameters.$standardName.wireName',
          sourceName: sourceName,
        ),
        introducedIn: _requireText(
          node['introducedIn'],
          code: 'lock.parameter.introduced_in.empty',
          field: 'parameters.$standardName.introducedIn',
          sourceName: sourceName,
        ),
        source: source,
        retained: retained,
      );
    }

    return MappingLock(
      schemaVersion: schemaVersion,
      app: _requireText(
        document['app'],
        code: 'lock.app.empty',
        field: 'app',
        sourceName: sourceName,
      ),
      seedFingerprint: _requireText(
        document['seedFingerprint'],
        code: 'lock.seed_fingerprint.empty',
        field: 'seedFingerprint',
        sourceName: sourceName,
      ),
      parameters: entries,
    );
  }

  String encode(MappingLock lock) {
    final buffer = StringBuffer()
      ..writeln('schemaVersion: ${lock.schemaVersion}')
      ..writeln('app: ${jsonEncode(lock.app)}')
      ..writeln('seedFingerprint: ${jsonEncode(lock.seedFingerprint)}');
    if (lock.parameters.isEmpty) {
      buffer.writeln('parameters: {}');
      return buffer.toString();
    }

    buffer.writeln('parameters:');
    final standardNames = lock.parameters.keys.toList()..sort();
    for (final standardName in standardNames) {
      final entry = lock.parameters[standardName]!;
      buffer.writeln('  ${jsonEncode(standardName)}:');
      buffer.writeln('    wireName: ${jsonEncode(entry.wireName)}');
      buffer.writeln('    introducedIn: ${jsonEncode(entry.introducedIn)}');
      buffer.writeln('    source: ${jsonEncode(entry.source.name)}');
      buffer.writeln('    retained: ${entry.retained}');
    }
    return buffer.toString();
  }

  ToolFailure _failure(
    String code,
    String message,
    String sourceName, {
    String? field,
    Object? value,
  }) {
    return ToolFailure(
      code: code,
      message: message,
      details: <String, Object?>{
        'sourceName': sourceName,
        if (field != null) 'field': field,
        if (value != null) 'value': value,
      },
    );
  }

  String _requireText(
    Object? value, {
    required String code,
    required String field,
    required String sourceName,
  }) {
    if (value is! String || value.trim().isEmpty) {
      throw _failure(
        code,
        'The $field field must be non-empty.',
        sourceName,
        field: field,
      );
    }
    return value;
  }
}
