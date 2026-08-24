import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../errors/tool_failure.dart';
import '../model/mapping_plan.dart';

final class ResolvedDartField {
  const ResolvedDartField({
    required this.parameter,
    required this.name,
  });

  final ResolvedParameter parameter;
  final String name;

  bool get usesCompatibilityName => name != parameter.wireName;
}

final class DartFieldNameResolver {
  const DartFieldNameResolver();

  List<ResolvedDartField> resolve(
    List<ResolvedParameter> parameters, {
    Set<String> reservedNames = const <String>{},
  }) {
    final directNames = <String>{};
    final validWireNames = <String>{};
    for (final parameter in parameters) {
      if (!_isDartIdentifier(parameter.wireName)) {
        continue;
      }
      if (!validWireNames.add(parameter.wireName)) {
        throw ToolFailure(
          code: 'generation.field_name.duplicate',
          message: 'Wire names must produce unique Dart fields per endpoint.',
          details: <String, Object?>{'fieldName': parameter.wireName},
        );
      }
      if (!reservedNames.contains(parameter.wireName)) {
        directNames.add(parameter.wireName);
      }
    }

    final usedNames = <String>{...directNames, ...reservedNames};
    final fields = <ResolvedDartField>[];
    for (final parameter in parameters) {
      if (_isDartIdentifier(parameter.wireName) &&
          !reservedNames.contains(parameter.wireName)) {
        fields.add(
            ResolvedDartField(parameter: parameter, name: parameter.wireName));
        continue;
      }

      var attempt = 0;
      var fieldName = _legacyFieldName(parameter.wireName, attempt);
      while (!usedNames.add(fieldName)) {
        attempt++;
        fieldName = _legacyFieldName(parameter.wireName, attempt);
      }
      fields.add(ResolvedDartField(parameter: parameter, name: fieldName));
    }
    return List<ResolvedDartField>.unmodifiable(fields);
  }

  bool _isDartIdentifier(String value) {
    return RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(value) &&
        !_dartKeywords.contains(value);
  }

  String _legacyFieldName(String wireName, int attempt) {
    final input = attempt == 0 ? wireName : '$wireName#$attempt';
    final digest = sha256.convert(utf8.encode(input)).toString();
    return 'legacyField_${digest.substring(0, 8)}';
  }
}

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
