import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test(
      'all bundled endpoint contracts define optional request and response parameters',
      () {
    final files = Directory('contracts/endpoints')
        .listSync()
        .whereType<File>()
        .where((file) => p.extension(file.path) == '.yaml')
        .toList()
      ..sort((left, right) => left.path.compareTo(right.path));

    expect(files, hasLength(784));
    final standardNames = <String>{};
    for (final file in files) {
      final contract = const EndpointContractLoader().parse(
        file.readAsStringSync(),
        sourceName: file.path,
      );
      expect(contract.schemaVersion, 2, reason: file.path);
      expect(contract.response, isNotNull, reason: file.path);
      expect(
        <ParameterContract>[
          ...contract.parameters,
          ...contract.response!.parameters,
        ].every((parameter) {
          standardNames.add(parameter.standardName);
          return !parameter.required;
        }),
        isTrue,
        reason: file.path,
      );
    }
    final template =
        TemplateCsv.parse(File('legacy_mapping.csv').readAsStringSync());
    expect(
      template.standardNames.toSet(),
      containsAll(standardNames),
      reason: 'The bundled CSV template must cover request and response names.',
    );
  });

  test('selected attribution endpoints include nested trackInfo parameters',
      () {
    const fileNames = <String>[
      'callbackEvent.yaml',
      'doMatchChannel.yaml',
      'doGdtMatch.yaml',
      'doOeMatch.yaml',
      'doCommonUserInfo.yaml',
    ];
    const trackInfoNames = <String>{
      'bootTimeInSec',
      'carrierInfo',
      'countryCode',
      'deviceInitTime',
      'deviceName',
      'disk',
      'language',
      'machine',
      'memory',
      'mntId',
      'model',
      'sysFileTime',
      'systemVersion',
      'timeZone',
    };

    for (final fileName in fileNames) {
      final contract = const EndpointContractLoader().parse(
        File('contracts/endpoints/$fileName').readAsStringSync(),
        sourceName: fileName,
      );
      final names = contract.parameters
          .map((parameter) => parameter.standardName)
          .toList();
      expect(names.toSet(), containsAll(trackInfoNames), reason: fileName);
      for (final name in trackInfoNames) {
        expect(
          names.where((candidate) => candidate == name),
          hasLength(1),
          reason: '$fileName: $name',
        );
      }
    }
  });
}
