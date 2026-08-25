import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

const _dartIdentifierPattern = r'[A-Za-z][A-Za-z0-9]{0,2}_[A-Za-z0-9]{6,12}';

void main() {
  group('DartModelGenerator', () {
    test('generates the typed parameter model golden', () {
      final source = _generate(_plan());

      expect(source,
          File('test/goldens/endpoint_parameters.g.dart').readAsStringSync());
      final withoutDocumentation = source
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('///'))
          .join('\n');
      expect(withoutDocumentation, isNot(contains('appId')));
      expect(withoutDocumentation, isNot(contains('userId')));
    });

    test('preserves direct Dart fields for legacy p_ aliases', () {
      final source = _generate(_plan());

      expect(source, contains('final String p_q7mce2nab4dk;'));
      expect(source, contains('final String? p_q7mx7db2ef4a;'));
      expect(
        source,
        contains("'p_q7mce2nab4dk': p_q7mce2nab4dk,"),
      );
    });

    test('creates a PascalCase class name for mapped endpoints', () {
      final source = _generate(
        _plan(mappedName: 'x7r2'),
      );

      expect(
        source,
        contains('final class AiListenX7r2RequestParameters'),
      );
      expect(source, contains("static const String apiName = 'x7r2';"));
    });

    test('generates response key mappings from resolved response parameters',
        () {
      final source = _generate(
        _plan(
          endpoints: <ResolvedEndpoint>[
            ResolvedEndpoint(
              contract: 'contract',
              mappedName: 'x7r2',
              parameters: <ResolvedParameter>[_parameter(required: false)],
              responseDartType: 'Map<String, dynamic>',
              responseParameters: <ResolvedParameter>[
                _parameter(
                  standardName: 'status',
                  wireName: 'p_status',
                  dartType: 'int',
                  required: false,
                  description: 'Response status',
                ),
              ],
            ),
          ],
        ),
      );

      expect(source, contains('final class AiListenX7r2ResponseParameters'));
      expect(
        source,
        isNot(contains('abstract final class AiListenX7r2ResponseParameters')),
      );
      expect(
          source,
          contains(
              "static const String responseDartType = 'Map<String, dynamic>';"));
      expect(
        source,
        contains(
          RegExp(
            "static const String $_dartIdentifierPattern = 'p_status';",
          ),
        ),
      );
    });

    test('prefixes a digit-leading mapped endpoint class with E', () {
      final source = _generate(
        _plan(mappedName: '7r2'),
      );

      expect(
        source,
        contains('final class AiListenE7r2RequestParameters'),
      );
    });

    test('rejects mapped endpoints that sanitize to the same class name', () {
      final plan = _plan(endpoints: <ResolvedEndpoint>[
        _endpoint('first-contract', 'same-name'),
        _endpoint('second-contract', 'same_name'),
      ]);

      expect(
        () => _generate(plan),
        _throwsCode('generation.class_name.duplicate'),
      );
    });

    test('uses a short generated Dart field instead of the wire name', () {
      final source = _generate(
        _plan(parameters: <ResolvedParameter>[
          _parameter(standardName: 'appId', wireName: 'p_valid_wire'),
        ]),
      );

      expect(source, isNot(contains('final String p_valid_wire;')));
      expect(source, contains(RegExp('final String $_dartIdentifierPattern;')));
      expect(
        source,
        contains(RegExp("'p_valid_wire': $_dartIdentifierPattern,")),
      );
    });

    test('uses a short generated Dart field for an invalid imported wire name',
        () {
      final source = _generate(
        _plan(parameters: <ResolvedParameter>[
          _parameter(standardName: 'appId', wireName: 'old-key'),
        ]),
      );

      expect(
        source,
        contains(RegExp('final String $_dartIdentifierPattern;')),
      );
      expect(source, contains(RegExp("'old-key': $_dartIdentifierPattern,")));
      expect(source, isNot(contains('legacyField_')));
    });

    test('gives distinct wire names distinct generated Dart fields', () {
      final source = _generate(
        _plan(parameters: <ResolvedParameter>[
          _parameter(standardName: 'appId', wireName: 'old-key'),
          _parameter(standardName: 'userId', wireName: 'old_key!'),
        ]),
      );
      final fields = RegExp('final String ($_dartIdentifierPattern);')
          .allMatches(source)
          .map((match) => match.group(1))
          .toSet();

      expect(fields, hasLength(2));
    });

    test('does not duplicate a nullable type for optional parameters', () {
      final source = _generate(
        _plan(parameters: <ResolvedParameter>[
          _parameter(
            standardName: 'userId',
            wireName: 'p_user_id',
            dartType: 'String?',
            required: false,
          ),
        ]),
      );

      expect(source, isNot(contains('final String? p_user_id;')));
      expect(
          source, contains(RegExp('final String\\? $_dartIdentifierPattern;')));
      expect(source, isNot(contains('String??')));
    });

    test('escapes the mapped endpoint in the configured static member', () {
      final source = _generate(_plan(mappedName: r"x'\route"));

      expect(source, contains(r"static const String apiName = 'x\'\\route';"));
    });

    test('uses a compatibility field when wire name conflicts with api member',
        () {
      final source = _generate(
        _plan(parameters: <ResolvedParameter>[
          _parameter(standardName: 'api', wireName: 'apiName'),
        ]),
      );

      expect(source, contains('static const String apiName ='));
      expect(
        source,
        contains(RegExp('final String $_dartIdentifierPattern;')),
      );
      expect(source, contains(RegExp("'apiName': $_dartIdentifierPattern,")));
    });
  });
}

String _generate(
  MappingPlan plan, {
  DartGenerationConfig generation = _generation,
}) {
  return const DartModelGenerator().generate(
    plan,
    generation: generation,
  );
}

const _generation = DartGenerationConfig(
  dartOutput: 'lib/generated/ai_listen_api.g.dart',
  classPrefix: 'AiListen',
  classSuffix: 'RequestParameters',
  mappedNameMember: 'apiName',
);

Matcher _throwsCode(String code) {
  return throwsA(
    isA<ToolFailure>().having((failure) => failure.code, 'code', code),
  );
}

MappingPlan _plan({
  String mappedName = 'x7r2',
  List<ResolvedParameter>? parameters,
  List<ResolvedEndpoint>? endpoints,
}) {
  final resolvedParameters = parameters ??
      <ResolvedParameter>[
        _parameter(
          standardName: 'appId',
          wireName: 'p_q7mce2nab4dk',
          description: '应用标识。',
        ),
        _parameter(
          standardName: 'userId',
          wireName: 'p_q7mx7db2ef4a',
          required: false,
          description: '用户标识。',
        ),
      ];
  return MappingPlan(
    lock: MappingLock(
      schemaVersion: 1,
      app: 'test-app',
      seedFingerprint: 'sha256:test',
      parameters: <String, MappingEntry>{
        for (final parameter in resolvedParameters)
          parameter.standardName: MappingEntry(
            wireName: parameter.wireName,
            introducedIn: '1.0.0',
            source: MappingSource.imported,
            retained: true,
          ),
      },
    ),
    endpoints: endpoints ??
        <ResolvedEndpoint>[
          _endpoint('contract', mappedName, resolvedParameters)
        ],
    newStandardNames: const <String>[],
    retainedStandardNames: const <String>[],
    warnings: const <String>[],
  );
}

ResolvedEndpoint _endpoint(
  String contract,
  String mappedName, [
  List<ResolvedParameter>? parameters,
]) {
  return ResolvedEndpoint(
    contract: contract,
    mappedName: mappedName,
    parameters: parameters ?? <ResolvedParameter>[_parameter()],
  );
}

ResolvedParameter _parameter({
  String standardName = 'appId',
  String wireName = 'p_app_id',
  String dartType = 'String',
  bool required = true,
  String description = '应用标识。',
}) {
  return ResolvedParameter(
    standardName: standardName,
    wireName: wireName,
    dartType: dartType,
    required: required,
    description: description,
  );
}
