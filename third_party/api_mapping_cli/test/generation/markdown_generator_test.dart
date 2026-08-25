import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

const _dartIdentifierPattern = r'[A-Za-z][A-Za-z0-9]{0,2}_[A-Za-z0-9]{6,12}';

void main() {
  group('MarkdownGenerator', () {
    test('generates current mappings, retained mappings, and warnings golden',
        () {
      final markdown = const MarkdownGenerator().generate(_plan());

      expect(
          markdown, File('test/goldens/generated_docs.md').readAsStringSync());
      expect(
          markdown.indexOf('## 警告'), lessThan(markdown.indexOf('## 当前接口映射')));
      expect(markdown, contains('## 保留的历史映射'));
    });

    test('escapes pipe characters in parameter descriptions', () {
      final markdown = const MarkdownGenerator().generate(_plan());

      expect(markdown, contains('包含 \\|。'));
    });

    test('shows generated Dart fields separately from network keys', () {
      final markdown = const MarkdownGenerator().generate(
        _plan(
          parameters: const <ResolvedParameter>[
            ResolvedParameter(
              standardName: 'appId',
              wireName: 'old-key',
              dartType: 'String',
              required: true,
              description: 'Application identifier',
            ),
          ],
        ),
      );

      expect(markdown, contains('| 接口映射名 | Dart 字段 | 网络参数 |'));
      expect(
        markdown,
        contains(
          RegExp(r'\| x7r2 \| ' + _dartIdentifierPattern + r' \| old-key \|'),
        ),
      );
    });

    test('documents response mappings separately from request mappings', () {
      final markdown = const MarkdownGenerator().generate(
        _plan(
          endpoints: <ResolvedEndpoint>[
            ResolvedEndpoint(
              contract: 'contract',
              mappedName: 'x7r2',
              parameters: const <ResolvedParameter>[],
              responseDartType: 'Map<String, dynamic>',
              responseParameters: const <ResolvedParameter>[
                ResolvedParameter(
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

      expect(markdown, contains('#### 请求参数'));
      expect(markdown, contains('#### 响应参数'));
      expect(markdown, contains('响应根类型：`Map<String, dynamic>`'));
      expect(
        markdown,
        contains(
          RegExp(
            r'\| x7r2 \| ' +
                _dartIdentifierPattern +
                r' \| p_status \| status \| int \| 否 \|',
          ),
        ),
      );
    });
  });
}

MappingPlan _plan({
  List<ResolvedParameter>? parameters,
  List<ResolvedEndpoint>? endpoints,
}) {
  final resolvedParameters = parameters ??
      const <ResolvedParameter>[
        ResolvedParameter(
          standardName: 'appId',
          wireName: 'p_q7mce2nab4dk',
          dartType: 'String',
          required: true,
          description: '应用标识。',
        ),
        ResolvedParameter(
          standardName: 'userId',
          wireName: 'p_q7mx7db2ef4a',
          dartType: 'String',
          required: false,
          description: '用户标识，包含 |。',
        ),
      ];
  return MappingPlan(
    lock: MappingLock(
      schemaVersion: 1,
      app: 'test-app',
      seedFingerprint: 'sha256:test',
      parameters: <String, MappingEntry>{
        for (final parameter in resolvedParameters)
          parameter.standardName: _entry(parameter.wireName, '1.0.0'),
        'legacyId': _entry('old_legacy', '0.9.0'),
      },
    ),
    endpoints: endpoints ??
        <ResolvedEndpoint>[
          ResolvedEndpoint(
            contract: 'contract',
            mappedName: 'x7r2',
            parameters: resolvedParameters,
          ),
        ],
    newStandardNames: const <String>[],
    retainedStandardNames: const <String>['legacyId'],
    warnings: const <String>['已审核的历史映射需要保留。'],
  );
}

MappingEntry _entry(String wireName, String introducedIn) {
  return MappingEntry(
    wireName: wireName,
    introducedIn: introducedIn,
    source: MappingSource.imported,
    retained: true,
  );
}
