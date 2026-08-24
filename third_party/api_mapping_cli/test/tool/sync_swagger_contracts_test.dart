import 'dart:convert';
import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  test('recursively extracts nested request object parameters once', () async {
    final temporaryDirectory =
        await Directory.systemTemp.createTemp('swagger-contract-sync-');
    addTearDown(() => temporaryDirectory.delete(recursive: true));
    final swaggerFile = File('${temporaryDirectory.path}/swagger.json');
    final contractDirectory = Directory('${temporaryDirectory.path}/contracts');
    final templateFile = File('${temporaryDirectory.path}/mapping.csv');
    await swaggerFile.writeAsString(jsonEncode(_swaggerFixture));

    final result = await Process.run(
      Platform.resolvedExecutable,
      <String>[
        'run',
        'tool/sync_swagger_contracts.dart',
        '--swagger',
        swaggerFile.path,
        '--contracts',
        contractDirectory.path,
        '--template',
        templateFile.path,
      ],
      workingDirectory: Directory.current.path,
    );

    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final contract = const EndpointContractLoader().parse(
      await File('${contractDirectory.path}/nested.yaml').readAsString(),
      sourceName: 'nested.yaml',
    );
    final names =
        contract.parameters.map((parameter) => parameter.standardName).toList();
    expect(
      names,
      <String>['language', 'trackInfo', 'bootTimeInSec', 'timeZone'],
    );
    expect(names.where((name) => name == 'language'), hasLength(1));
    expect(
      contract.parameters.every((parameter) => !parameter.required),
      isTrue,
    );
  });
}

const _swaggerFixture = <String, Object>{
  'paths': <String, Object>{
    '/api/nested': <String, Object>{
      'post': <String, Object>{
        'operationId': 'nestedUsingPOST',
        'summary': 'Nested request',
        'parameters': <Object>[
          <String, Object>{
            'in': 'body',
            'name': 'request',
            'schema': <String, Object>{
              r'$ref': '#/definitions/Wrapper',
            },
          },
        ],
        'responses': <String, Object>{
          '200': <String, Object>{'description': 'OK'},
        },
      },
    },
  },
  'definitions': <String, Object>{
    'Wrapper': <String, Object>{
      'type': 'object',
      'properties': <String, Object>{
        'param': <String, Object>{
          r'$ref': '#/definitions/BusinessRequest',
        },
      },
    },
    'BusinessRequest': <String, Object>{
      'type': 'object',
      'properties': <String, Object>{
        'language': <String, Object>{'type': 'string'},
        'trackInfo': <String, Object>{
          r'$ref': '#/definitions/TrackInfo',
        },
      },
    },
    'TrackInfo': <String, Object>{
      'type': 'object',
      'properties': <String, Object>{
        'bootTimeInSec': <String, Object>{'type': 'string'},
        'language': <String, Object>{'type': 'string'},
        'timeZone': <String, Object>{'type': 'string'},
      },
    },
  },
};
