import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('MappingPlanner', () {
    test('retains historical names and appends current parameters in order',
        () {
      final plan = const MappingPlanner().plan(
        config: _config(),
        contracts: <String, EndpointContract>{
          'interfaceA': _contract(
            'interfaceA',
            <ParameterContract>[_parameter('appId'), _parameter('token')],
          ),
          'interfaceB': _contract(
            'interfaceB',
            <ParameterContract>[_parameter('appId')],
          ),
        },
        lock: _lock(
          parameters: <String, MappingEntry>{
            'appId': _entry('p_existing_app_id'),
            'userId': _entry('p_existing_user_id'),
          },
        ),
      );

      expect(plan.lock.parameters.keys,
          containsAll(<String>['appId', 'userId', 'token']));
      expect(plan.lock.parameters['appId']?.wireName, 'p_existing_app_id');
      expect(plan.lock.parameters['userId']?.wireName, 'p_existing_user_id');
      expect(plan.lock.parameters['token']?.source, MappingSource.generated);
      expect(plan.lock.parameters['token']?.introducedIn, '1.2.0');
      expect(
        plan.endpoints
            .expand((endpoint) => endpoint.parameters)
            .where((parameter) => parameter.standardName == 'appId')
            .map((parameter) => parameter.wireName)
            .toSet(),
        hasLength(1),
      );
      expect(
        plan.endpoints.map((endpoint) => endpoint.mappedName),
        <String>['mappedA', 'mappedB'],
      );
      expect(
        plan.endpoints.first.parameters
            .map((parameter) => parameter.standardName),
        <String>['appId', 'token'],
      );
      expect(plan.retainedStandardNames, <String>['userId']);
      expect(plan.newStandardNames, <String>['token']);
    });

    test('treats case-sensitive standard names as distinct mapping keys', () {
      final plan = const MappingPlanner().plan(
        config: _config(contractNames: <String>['interfaceA']),
        contracts: <String, EndpointContract>{
          'interfaceA': _contract(
            'interfaceA',
            <ParameterContract>[_parameter('appId'), _parameter('app_id')],
          ),
        },
        lock: _lock(),
      );

      expect(
          plan.lock.parameters.keys, containsAll(<String>['appId', 'app_id']));
      expect(
        plan.lock.parameters['appId']?.wireName,
        isNot(plan.lock.parameters['app_id']?.wireName),
      );
    });

    test('generates different aliases for the same field in different appKeys',
        () {
      final contracts = <String, EndpointContract>{
        'interfaceA': _contract(
          'interfaceA',
          <ParameterContract>[_parameter('appId')],
        ),
      };

      final appA = const MappingPlanner().plan(
        config: _config(
          appKey: 'app-a-key',
          contractNames: <String>['interfaceA'],
        ),
        contracts: contracts,
        lock: _lock(appKey: 'app-a-key'),
      );
      final appB = const MappingPlanner().plan(
        config: _config(
          appKey: 'app-b-key',
          contractNames: <String>['interfaceA'],
        ),
        contracts: contracts,
        lock: _lock(appKey: 'app-b-key'),
      );

      expect(
        appA.lock.parameters['appId']?.wireName,
        isNot(appB.lock.parameters['appId']?.wireName),
      );
    });

    test('keeps a legacy seed-only lock mode after appKey is set', () {
      final plan = const MappingPlanner().plan(
        config: _config(
          appKey: 'app-key',
          contractNames: <String>['interfaceA'],
        ),
        contracts: <String, EndpointContract>{
          'interfaceA': _contract(
            'interfaceA',
            <ParameterContract>[_parameter('appId')],
          ),
        },
        lock: _lock(
          parameters: <String, MappingEntry>{
            'legacyParameter': _entry('p_legacyparameter'),
          },
        ),
      );

      expect(
        plan.lock.seedFingerprint,
        seedFingerprint('fixed-seed'),
      );
      expect(
        plan.lock.parameters['appId']?.wireName,
        const AliasGenerator().generateLegacy(
          seed: 'fixed-seed',
          standardName: 'appId',
          reserved: const <String>{},
        ),
      );
    });

    test('plans response parameters into the shared mapping lock', () {
      final plan = const MappingPlanner().plan(
        config: _config(contractNames: <String>['interfaceA']),
        contracts: <String, EndpointContract>{
          'interfaceA': _contract(
            'interfaceA',
            <ParameterContract>[_parameter('appId')],
            response: ResponseContract(
              dartType: 'Map<String, dynamic>',
              parameters: <ParameterContract>[_parameter('status')],
            ),
          ),
        },
        lock: _lock(),
      );

      expect(
          plan.lock.parameters.keys, containsAll(<String>['appId', 'status']));
      expect(plan.newStandardNames, <String>['appId', 'status']);
      expect(plan.endpoints.single.responseDartType, 'Map<String, dynamic>');
      expect(
        plan.endpoints.single.responseParameters.single.standardName,
        'status',
      );
    });

    test('filters request and response parameters per app endpoint config', () {
      final plan = const MappingPlanner().plan(
        config: _config(
          endpoints: <AppEndpointConfig>[
            AppEndpointConfig(
              contract: 'interfaceA',
              mappedName: 'mappedA',
              includeRequest: <String>{'appId'},
              excludeResponse: <String>{'debugConfig'},
            ),
          ],
        ),
        contracts: <String, EndpointContract>{
          'interfaceA': _contract(
            'interfaceA',
            <ParameterContract>[_parameter('appId'), _parameter('token')],
            response: ResponseContract(
              dartType: 'Map<String, dynamic>',
              parameters: <ParameterContract>[
                _parameter('skuList'),
                _parameter('debugConfig'),
              ],
            ),
          ),
        },
        lock: _lock(),
      );

      expect(plan.lock.parameters.keys, <String>['appId', 'skuList']);
      expect(
        plan.endpoints.single.parameters.map((item) => item.standardName),
        <String>['appId'],
      );
      expect(
        plan.endpoints.single.responseParameters.map(
          (item) => item.standardName,
        ),
        <String>['skuList'],
      );
    });

    test('rejects endpoint filters for unknown contract parameters', () {
      expect(
        () => const MappingPlanner().plan(
          config: _config(
            endpoints: <AppEndpointConfig>[
              AppEndpointConfig(
                contract: 'interfaceA',
                mappedName: 'mappedA',
                includeResponse: <String>{'missingField'},
              ),
            ],
          ),
          contracts: <String, EndpointContract>{
            'interfaceA': _contract(
              'interfaceA',
              <ParameterContract>[_parameter('appId')],
              response: ResponseContract(
                dartType: 'Map<String, dynamic>',
                parameters: <ParameterContract>[_parameter('status')],
              ),
            ),
          },
          lock: _lock(),
        ),
        _throwsCode('app.endpoint.filter.unknown_parameter'),
      );
    });

    test('uses custom parameter pool only when an endpoint selects it', () {
      final plan = const MappingPlanner().plan(
        config: _config(
          endpoints: <AppEndpointConfig>[
            AppEndpointConfig(
              contract: 'interfaceA',
              mappedName: 'mappedA',
              includeRequest: <String>{'appId', 'customToken'},
            ),
            AppEndpointConfig(contract: 'interfaceB', mappedName: 'mappedB'),
          ],
          customParameters: <AppCustomParameterConfig>[
            AppCustomParameterConfig(
              standardName: 'customToken',
              dartType: 'String',
              description: 'Custom token',
            ),
          ],
        ),
        contracts: <String, EndpointContract>{
          'interfaceA': _contract(
            'interfaceA',
            <ParameterContract>[_parameter('appId')],
          ),
          'interfaceB': _contract(
            'interfaceB',
            <ParameterContract>[_parameter('appId')],
          ),
        },
        lock: _lock(),
      );

      expect(plan.lock.parameters.keys, contains('customToken'));
      expect(
        plan.endpoints.first.parameters.map((item) => item.standardName),
        <String>['appId', 'customToken'],
      );
      expect(
        plan.endpoints.last.parameters.map((item) => item.standardName),
        <String>['appId'],
      );
    });

    test('defensively copies and exposes immutable mapping plan lists', () {
      final sourceParameters = <ResolvedParameter>[
        const ResolvedParameter(
          standardName: 'appId',
          wireName: 'p_app_id',
          dartType: 'String',
          required: true,
          description: 'Application identifier',
        ),
      ];
      final endpoint = ResolvedEndpoint(
        contract: 'interfaceA',
        mappedName: 'mappedA',
        parameters: sourceParameters,
      );
      final sourceEndpoints = <ResolvedEndpoint>[endpoint];
      final sourceNewNames = <String>['token'];
      final sourceRetainedNames = <String>['userId'];
      final sourceWarnings = <String>['reviewed legacy alias'];
      final plan = MappingPlan(
        lock: _lock(),
        endpoints: sourceEndpoints,
        newStandardNames: sourceNewNames,
        retainedStandardNames: sourceRetainedNames,
        warnings: sourceWarnings,
      );

      sourceParameters.add(_resolvedParameter('userId'));
      sourceEndpoints.add(endpoint);
      sourceNewNames.add('other');
      sourceRetainedNames.add('other');
      sourceWarnings.add('other');

      expect(endpoint.parameters, hasLength(1));
      expect(plan.endpoints, hasLength(1));
      expect(plan.newStandardNames, <String>['token']);
      expect(plan.retainedStandardNames, <String>['userId']);
      expect(plan.warnings, <String>['reviewed legacy alias']);
      expect(
        () => endpoint.parameters.add(_resolvedParameter('userId')),
        throwsUnsupportedError,
      );
      expect(() => plan.endpoints.add(endpoint), throwsUnsupportedError);
      expect(
        () => plan.newStandardNames.add('other'),
        throwsUnsupportedError,
      );
      expect(
        () => plan.retainedStandardNames.add('other'),
        throwsUnsupportedError,
      );
      expect(() => plan.warnings.add('other'), throwsUnsupportedError);
    });

    test('rejects a lock from a different App', () {
      expect(
        () => const MappingPlanner().plan(
          config: _config(),
          contracts: <String, EndpointContract>{},
          lock: MappingLock(
            schemaVersion: 1,
            app: 'another_app',
            seedFingerprint: seedFingerprint('fixed-seed'),
            parameters: const <String, MappingEntry>{},
          ),
        ),
        _throwsCode('mapping_lock.app.mismatch'),
      );
    });

    test('rejects a lock created with a different naming seed', () {
      expect(
        () => const MappingPlanner().plan(
          config: _config(),
          contracts: <String, EndpointContract>{},
          lock: MappingLock(
            schemaVersion: 1,
            app: 'test_app',
            seedFingerprint: seedFingerprint('different-seed'),
            parameters: const <String, MappingEntry>{},
          ),
        ),
        _throwsCode('mapping_lock.seed.changed'),
      );
    });

    test(
        'rejects duplicate wire aliases without a reviewed compatibility group',
        () {
      expect(
        () => const MappingPlanner().plan(
          config: _config(),
          contracts: <String, EndpointContract>{},
          lock: _lock(
            parameters: <String, MappingEntry>{
              'appId': _entry('legacy_shared'),
              'userId': _entry('legacy_shared'),
            },
          ),
        ),
        _throwsCode('mapping_lock.wire_name.duplicate'),
      );
    });

    test('accepts a reviewed legacy shared alias and records a warning', () {
      final plan = const MappingPlanner().plan(
        config: _config(
          contractNames: const <String>[],
          legacySharedAliases: <String, Set<String>>{
            'legacy_shared': <String>{'appId', 'userId'},
          },
        ),
        contracts: <String, EndpointContract>{},
        lock: _lock(
          parameters: <String, MappingEntry>{
            'appId': _entry('legacy_shared'),
            'userId': _entry('legacy_shared'),
          },
        ),
      );

      expect(plan.warnings, isNotEmpty);
      expect(plan.warnings.single, contains('legacy_shared'));
      expect(plan.warnings.single, contains('appId'));
      expect(plan.warnings.single, contains('userId'));
    });

    test('rejects an endpoint whose contract is missing', () {
      expect(
        () => const MappingPlanner().plan(
          config: _config(contractNames: <String>['interfaceA']),
          contracts: const <String, EndpointContract>{},
          lock: _lock(),
        ),
        _throwsCode('mapping_contract.missing'),
      );
    });

    test('rejects an unverified endpoint contract', () {
      expect(
        () => const MappingPlanner().plan(
          config: _config(contractNames: <String>['interfaceA']),
          contracts: <String, EndpointContract>{
            'interfaceA': _contract(
              'interfaceA',
              <ParameterContract>[_parameter('appId')],
              verified: false,
            ),
          },
          lock: _lock(),
        ),
        _throwsCode('mapping_contract.unverified'),
      );
    });

    test('rejects an unverified contract parameter', () {
      expect(
        () => const MappingPlanner().plan(
          config: _config(contractNames: <String>['interfaceA']),
          contracts: <String, EndpointContract>{
            'interfaceA': _contract(
              'interfaceA',
              <ParameterContract>[_parameter('appId', verified: false)],
            ),
          },
          lock: _lock(),
        ),
        _throwsCode('mapping_contract.parameter.unverified'),
      );
    });
  });
}

AppConfig _config({
  String appKey = '',
  List<String> contractNames = const <String>['interfaceA', 'interfaceB'],
  List<AppEndpointConfig>? endpoints,
  List<AppCustomParameterConfig> customParameters =
      const <AppCustomParameterConfig>[],
  Map<String, Set<String>> legacySharedAliases = const <String, Set<String>>{},
}) {
  return AppConfig(
    schemaVersion: 1,
    app: 'test_app',
    appVersion: '1.2.0',
    appKey: appKey,
    namingSeed: 'fixed-seed',
    templatePath: 'template.csv',
    generation: const DartGenerationConfig(
      dartOutput: 'lib/generated/api.g.dart',
      classPrefix: 'Test',
      classSuffix: 'RequestParameters',
      mappedNameMember: 'apiName',
    ),
    sensorMapping: const SensorMappingConfig(
      localNamePrefix: 's_',
      dartOutput: 'lib/generated/sensor_mapping.g.dart',
      eventClassName: 'TestSensorEvents',
      eventPropertyClassName: 'TestSensorEventProperties',
      userPropertyClassName: 'TestSensorUserProperties',
    ),
    backendTrackMapping: const BackendTrackMappingConfig(
      localNamePrefix: 't_',
      dartOutput: 'lib/generated/backend_track_mapping.g.dart',
      eventClassName: 'TestBackendTrackEvents',
    ),
    endpoints: endpoints ??
        <AppEndpointConfig>[
          for (final contractName in contractNames)
            AppEndpointConfig(
              contract: contractName,
              mappedName: contractName == 'interfaceA' ? 'mappedA' : 'mappedB',
            ),
        ],
    customParameters: customParameters,
    legacySharedAliases: legacySharedAliases,
  );
}

EndpointContract _contract(
  String endpoint,
  List<ParameterContract> parameters, {
  bool verified = true,
  ResponseContract? response,
}) {
  return EndpointContract(
    schemaVersion: 1,
    endpoint: endpoint,
    description: '$endpoint description',
    verified: verified,
    parameters: parameters,
    response: response,
  );
}

ParameterContract _parameter(String standardName, {bool verified = true}) {
  return ParameterContract(
    standardName: standardName,
    dartType: 'String',
    required: true,
    description: '$standardName description',
    verified: verified,
  );
}

MappingLock _lock(
    {String appKey = '',
    Map<String, MappingEntry> parameters = const <String, MappingEntry>{}}) {
  return MappingLock(
    schemaVersion: 1,
    app: 'test_app',
    seedFingerprint: seedFingerprint(
      appKey.isEmpty ? 'fixed-seed' : 'fixed-seed\nappKey:$appKey',
    ),
    parameters: parameters,
  );
}

MappingEntry _entry(String wireName) {
  return MappingEntry(
    wireName: wireName,
    introducedIn: '1.0.0',
    source: MappingSource.imported,
    retained: true,
  );
}

ResolvedParameter _resolvedParameter(String standardName) {
  return ResolvedParameter(
    standardName: standardName,
    wireName: 'p_$standardName',
    dartType: 'String',
    required: true,
    description: '$standardName description',
  );
}

Matcher _throwsCode(String code) {
  return throwsA(
    isA<ToolFailure>().having((failure) => failure.code, 'code', code),
  );
}
