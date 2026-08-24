import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('MappingLockCodec', () {
    test('round-trips a lock with sorted parameter keys', () {
      final lock = MappingLock(
        schemaVersion: 1,
        app: 'ai_listen',
        seedFingerprint: 'sha256:abc',
        parameters: {
          'userId': const MappingEntry(
            wireName: 'p_q7mx7db2ef4a',
            introducedIn: '1.0.0',
            source: MappingSource.generated,
            retained: true,
          ),
          'appId': const MappingEntry(
            wireName: 'p_q7mce2nab4dk',
            introducedIn: '1.0.0',
            source: MappingSource.imported,
            retained: true,
          ),
        },
      );

      const codec = MappingLockCodec();
      final encoded = codec.encode(lock);
      final decoded = codec.parse(
        encoded,
        sourceName: 'parameter_alias.lock.yaml',
      );

      expect(encoded.indexOf('"appId"'), lessThan(encoded.indexOf('"userId"')));
      expect(decoded.parameters['appId']?.wireName, 'p_q7mce2nab4dk');
      expect(decoded.parameters['userId']?.source, MappingSource.generated);
    });
  });
}
