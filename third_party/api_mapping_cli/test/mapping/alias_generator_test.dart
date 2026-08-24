import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('AliasGenerator', () {
    test('derives the lowercase RFC 4648 HMAC alias for a standard name', () {
      const generator = AliasGenerator();

      final alias = generator.generate(
        seed: 'app-a-seed',
        standardName: 'appId',
        reserved: const <String>{},
      );

      expect(alias, 'p_tuvcrdjxdpma');
    });

    test('is deterministic, Dart-safe, and App-specific', () {
      const generator = AliasGenerator();

      final first = generator.generate(
        seed: 'app-a-seed',
        standardName: 'appId',
        reserved: const <String>{},
      );
      final repeated = generator.generate(
        seed: 'app-a-seed',
        standardName: 'appId',
        reserved: const <String>{},
      );
      final otherApp = generator.generate(
        seed: 'app-b-seed',
        standardName: 'appId',
        reserved: const <String>{},
      );

      expect(first, repeated);
      expect(first, isNot(otherApp));
      expect(first, matches(RegExp(r'^p_[a-z2-7]{12,}$')));
    });

    test('extends the digest by two characters when the first alias collides',
        () {
      const generator = AliasGenerator();
      final initial = generator.generate(
        seed: 'app-a-seed',
        standardName: 'appId',
        reserved: const <String>{},
      );

      final collided = generator.generate(
        seed: 'app-a-seed',
        standardName: 'appId',
        reserved: <String>{initial},
      );

      expect(collided, 'p_tuvcrdjxdpmaeo');
      expect(collided, hasLength(16));
    });

    test('delegates seed fingerprints to the shared fingerprint function', () {
      const generator = AliasGenerator();

      expect(
        generator.seedFingerprint('app-a-seed'),
        'sha256:47c54c7284f3b35ff3cc9141d0ac8fc478058282b2067407b69d0a4f0a6d48b1',
      );
    });
  });
}
