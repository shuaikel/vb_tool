import 'package:path/path.dart' as p;

import '../errors/tool_failure.dart';
import '../model/app_config.dart';

final class DartGenerationConfigValidator {
  const DartGenerationConfigValidator();

  void validate(
    DartGenerationConfig config, {
    required String sourceName,
  }) {
    validateOutputPath(config.dartOutput, sourceName: sourceName);
    validateIdentifier(
      config.classPrefix,
      field: 'generation.classPrefix',
      sourceName: sourceName,
    );
    validateIdentifier(
      config.classSuffix,
      field: 'generation.classSuffix',
      sourceName: sourceName,
    );
    validateIdentifier(
      config.mappedNameMember,
      field: 'generation.mappedNameMember',
      sourceName: sourceName,
    );
    if (_reservedGeneratedMembers.contains(config.mappedNameMember)) {
      throw _failure(
        'app.generation.mapped_name_member.reserved',
        'The mapped endpoint member conflicts with a generated API member.',
        sourceName,
        field: 'generation.mappedNameMember',
        value: config.mappedNameMember,
      );
    }
  }

  void validateOutputPath(
    String value, {
    required String sourceName,
  }) {
    final pathSegments = p.split(value);
    final normalized = p.normalize(value);
    if (p.isAbsolute(value) ||
        normalized == '.' ||
        normalized == '..' ||
        normalized.startsWith('../') ||
        pathSegments.contains('..')) {
      throw _failure(
        'app.generation.dart_output.outside_project',
        'The Dart output must be a project-relative path without parent traversal.',
        sourceName,
        field: 'generation.dartOutput',
        value: value,
      );
    }
    if (!normalized.endsWith('.dart')) {
      throw _failure(
        'app.generation.dart_output.extension',
        'The Dart output path must end in .dart.',
        sourceName,
        field: 'generation.dartOutput',
        value: value,
      );
    }
  }

  void validateIdentifier(
    String value, {
    required String field,
    required String sourceName,
  }) {
    if (!_isDartIdentifier(value)) {
      throw _failure(
        'app.generation.identifier.invalid',
        'Generation identifiers must be valid non-keyword Dart identifiers.',
        sourceName,
        field: field,
        value: value,
      );
    }
  }

  bool _isDartIdentifier(String value) {
    return RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(value) &&
        !_dartKeywords.contains(value);
  }

  ToolFailure _failure(
    String code,
    String message,
    String sourceName, {
    required String field,
    required String value,
  }) {
    return ToolFailure(
      code: code,
      message: message,
      details: <String, Object?>{
        'sourceName': sourceName,
        'field': field,
        'value': value,
      },
    );
  }
}

const _reservedGeneratedMembers = <String>{
  'hashCode',
  'noSuchMethod',
  'runtimeType',
  'toMappedMap',
  'toString',
};

const _dartKeywords = <String>{
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'base',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'Function',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'new',
  'null',
  'of',
  'on',
  'operator',
  'part',
  'required',
  'rethrow',
  'return',
  'sealed',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'typedef',
  'var',
  'void',
  'when',
  'while',
  'with',
  'yield',
};
