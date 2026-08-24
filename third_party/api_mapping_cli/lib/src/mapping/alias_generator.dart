import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'base32.dart';
import 'seed_fingerprint.dart' as fingerprint;

final class AliasGenerator {
  const AliasGenerator();

  String generate({
    required String seed,
    required String standardName,
    required Set<String> reserved,
  }) {
    return generateWithPrefix(
      seed: seed,
      identity: standardName,
      prefix: 'p_',
      reserved: reserved,
    );
  }

  String generateWithPrefix({
    required String seed,
    required String identity,
    required String prefix,
    required Set<String> reserved,
  }) {
    final digest =
        Hmac(sha256, utf8.encode(seed)).convert(utf8.encode(identity));
    final encodedDigest = base32Encode(digest.bytes);

    for (var length = 12; length <= encodedDigest.length; length += 2) {
      final candidate = '$prefix${encodedDigest.substring(0, length)}';
      if (!reserved.contains(candidate)) {
        return candidate;
      }
    }

    throw StateError(
      'No available alias remains for identity "$identity".',
    );
  }

  String seedFingerprint(String seed) {
    return fingerprint.seedFingerprint(seed);
  }
}
