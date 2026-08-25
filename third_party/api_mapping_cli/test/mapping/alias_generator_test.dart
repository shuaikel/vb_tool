import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

const _aliasPattern = r'^[A-Za-z][A-Za-z0-9]{0,2}_[A-Za-z0-9]{6,12}$';

void main() {
  group('AliasGenerator', () {
    test('derives a short deterministic alias for a standard name', () {
      const generator = AliasGenerator();

      final alias = generator.generate(
        seed: 'app-a-seed',
        standardName: 'appId',
        reserved: const <String>{},
      );

      expect(alias, matches(RegExp(_aliasPattern)));
    });

    test('is deterministic and seed-specific', () {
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
      expect(first, matches(RegExp(_aliasPattern)));
    });

    test('uses appKey as an additional project-specific random factor', () {
      const generator = AliasGenerator();

      final appA = generator.generate(
        seed: 'shared-seed',
        appKey: 'app-a-key',
        standardName: 'appId',
        reserved: const <String>{},
      );
      final appARepeated = generator.generate(
        seed: 'shared-seed',
        appKey: 'app-a-key',
        standardName: 'appId',
        reserved: const <String>{},
      );
      final appB = generator.generate(
        seed: 'shared-seed',
        appKey: 'app-b-key',
        standardName: 'appId',
        reserved: const <String>{},
      );

      expect(appA, appARepeated);
      expect(appA, isNot(appB));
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

      expect(collided, isNot(initial));
      expect(collided, matches(RegExp(_aliasPattern)));
    });

    test('delegates seed fingerprints to the shared fingerprint function', () {
      const generator = AliasGenerator();

      expect(
        generator.seedFingerprint('app-a-seed'),
        'sha256:47c54c7284f3b35ff3cc9141d0ac8fc478058282b2067407b69d0a4f0a6d48b1',
      );
    });

    test('includes appKey in seed fingerprints when provided', () {
      const generator = AliasGenerator();

      final appA = generator.seedFingerprint(
        'shared-seed',
        appKey: 'app-a-key',
      );
      final appB = generator.seedFingerprint(
        'shared-seed',
        appKey: 'app-b-key',
      );

      expect(appA, isNot(generator.seedFingerprint('shared-seed')));
      expect(appA, isNot(appB));
      expect(appA, startsWith('sha256:'));
    });
  });
}
