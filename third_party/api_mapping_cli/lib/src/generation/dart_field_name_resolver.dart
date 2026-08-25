import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../errors/tool_failure.dart';
import '../model/mapping_plan.dart';

const _firstCharacterAlphabet =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _nextCharacterAlphabet =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
const _bodyAlphabet =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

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
    bool preferWireNames = false,
  }) {
    final wireNames = <String>{};
    for (final parameter in parameters) {
      if (!wireNames.add(parameter.wireName)) {
        throw ToolFailure(
          code: 'generation.field_name.duplicate',
          message: 'Wire names must produce unique Dart fields per endpoint.',
          details: <String, Object?>{'fieldName': parameter.wireName},
        );
      }
    }

    final directNames = preferWireNames
        ? parameters
            .map((parameter) => parameter.wireName)
            .where(
              (wireName) =>
                  _isDartIdentifier(wireName) &&
                  !reservedNames.contains(wireName),
            )
            .toSet()
        : const <String>{};
    final usedNames = <String>{...directNames, ...reservedNames};
    final fields = <ResolvedDartField>[];
    for (final parameter in parameters) {
      if (directNames.contains(parameter.wireName)) {
        fields.add(
          ResolvedDartField(parameter: parameter, name: parameter.wireName),
        );
        continue;
      }
      var attempt = 0;
      var fieldName = _shortFieldName(parameter, attempt);
      while (!usedNames.add(fieldName)) {
        attempt++;
        fieldName = _shortFieldName(parameter, attempt);
      }
      fields.add(ResolvedDartField(parameter: parameter, name: fieldName));
    }
    return List<ResolvedDartField>.unmodifiable(fields);
  }

  bool _isDartIdentifier(String value) {
    return RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(value) &&
        !_dartKeywords.contains(value);
  }

  String _shortFieldName(ResolvedParameter parameter, int attempt) {
    final input = attempt == 0
        ? '${parameter.wireName}\n${parameter.standardName}'
        : '${parameter.wireName}\n${parameter.standardName}#$attempt';
    final bytes = sha256.convert(utf8.encode(input)).bytes;
    final prefixLength = 1 + bytes[0] % 3;
    final bodyLength = 6 + bytes[1] % 7;
    final prefix = String.fromCharCodes(<int>[
      _firstCharacterAlphabet.codeUnitAt(
        bytes[2] % _firstCharacterAlphabet.length,
      ),
      for (final byte in bytes.skip(3).take(prefixLength - 1))
        _nextCharacterAlphabet.codeUnitAt(
          byte % _nextCharacterAlphabet.length,
        ),
    ]);
    final body = String.fromCharCodes(
      bytes.skip(5).take(bodyLength).map(
            (byte) => _bodyAlphabet.codeUnitAt(byte % _bodyAlphabet.length),
          ),
    );
    final name = '${prefix}_$body';
    if (_dartKeywords.contains(name)) {
      return _shortFieldName(parameter, attempt + 1);
    }
    return name;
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
