import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('EndpointContractLoader', () {
    test('parses a verified endpoint contract', () {
      const yaml = '''
schemaVersion: 1
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: true
    description: Application identifier
    verified: true
''';

      final contract = const EndpointContractLoader().parse(
        yaml,
        sourceName: 'interface_a.yaml',
      );

      expect(contract.endpoint, 'interfaceA');
      expect(contract.verified, isTrue);
      expect(contract.parameters.single.standardName, 'appId');
      expect(contract.parameters.single.dartType, 'String');
      expect(contract.parameters.single.required, isTrue);
    });

    test('exposes an unmodifiable parameter list', () {
      const yaml = '''
schemaVersion: 1
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: true
    description: Application identifier
    verified: true
''';

      final contract = const EndpointContractLoader().parse(
        yaml,
        sourceName: 'interface_a.yaml',
      );

      expect(
        () => contract.parameters.add(
          const ParameterContract(
            standardName: 'token',
            dartType: 'String',
            required: false,
            description: 'Access token',
            verified: true,
          ),
        ),
        throwsUnsupportedError,
      );
    });

    test('parses schema 2 response parameters as optional mappings', () {
      const yaml = '''
schemaVersion: 2
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: false
    description: Application identifier
    verified: true
response:
  dartType: Map<String, dynamic>
  parameters:
    - standardName: status
      dartType: int
      required: false
      description: Response status
      verified: true
''';

      final contract = const EndpointContractLoader().parse(
        yaml,
        sourceName: 'interface_a.yaml',
      );

      expect(contract.schemaVersion, 2);
      expect(contract.parameters.single.required, isFalse);
      expect(contract.response?.dartType, 'Map<String, dynamic>');
      expect(contract.response?.parameters.single.standardName, 'status');
      expect(contract.response?.parameters.single.required, isFalse);
    });

    test('requires every schema 2 parameter to be optional', () {
      const yaml = '''
schemaVersion: 2
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: true
    description: Application identifier
    verified: true
response:
  dartType: dynamic
  parameters: []
''';

      expect(
        () => const EndpointContractLoader().parse(
          yaml,
          sourceName: 'interface_a.yaml',
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'contract.parameter.required.must_be_false',
          ),
        ),
      );
    });

    test('rejects an unknown required value', () {
      const yaml = '''
schemaVersion: 1
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: unknown
    description: Application identifier
    verified: true
''';

      expect(
        () => const EndpointContractLoader().parse(
          yaml,
          sourceName: 'interface_a.yaml',
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'contract.parameter.required.invalid',
          ),
        ),
      );
    });

    test('rejects a custom runtime type in the MVP', () {
      const yaml = '''
schemaVersion: 1
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: profile
    dartType: UserProfile
    required: true
    description: User profile
    verified: true
''';

      expect(
        () => const EndpointContractLoader().parse(
          yaml,
          sourceName: 'interface_a.yaml',
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'contract.parameter.type.unsupported',
          ),
        ),
      );
    });
  });
}
