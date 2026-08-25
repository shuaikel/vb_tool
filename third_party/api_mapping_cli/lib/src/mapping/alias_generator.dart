import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'base32.dart';
import 'seed_fingerprint.dart' as fingerprint;

const _prefixFirstAlphabet =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _prefixNextAlphabet =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
const _bodyAlphabet =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

final class AliasGenerator {
  const AliasGenerator();

  String generate({
    required String seed,
    String appKey = '',
    required String standardName,
    required Set<String> reserved,
  }) {
    return generateWithPrefix(
      seed: seed,
      appKey: appKey,
      identity: standardName,
      prefix: '',
      reserved: reserved,
    );
  }

  String generateWithPrefix({
    required String seed,
    String appKey = '',
    required String identity,
    required String prefix,
    required Set<String> reserved,
  }) {
    for (var attempt = 0; attempt < 1024; attempt += 1) {
      final digest = Hmac(sha256, utf8.encode(effectiveSeed(seed, appKey)))
          .convert(utf8.encode(attempt == 0 ? identity : '$identity#$attempt'));
      final candidate = '$prefix${_compoundAlias(digest.bytes)}';
      if (!reserved.contains(candidate)) {
        return candidate;
      }
    }

    throw StateError(
      'No available alias remains for identity "$identity".',
    );
  }

  String generateLegacy({
    required String seed,
    required String standardName,
    required Set<String> reserved,
  }) {
    final digest = Hmac(sha256, utf8.encode(seed)).convert(
      utf8.encode(standardName),
    );
    final encodedDigest = base32Encode(digest.bytes);
    for (var length = 12; length <= encodedDigest.length; length += 2) {
      final candidate = 'p_${encodedDigest.substring(0, length)}';
      if (!reserved.contains(candidate)) {
        return candidate;
      }
    }
    throw StateError(
      'No legacy alias remains for standard name "$standardName".',
    );
  }

  String seedFingerprint(String seed, {String appKey = ''}) {
    return fingerprint.seedFingerprint(effectiveSeed(seed, appKey));
  }

  String effectiveSeed(String seed, String appKey) {
    final trimmedAppKey = appKey.trim();
    if (trimmedAppKey.isEmpty) {
      return seed;
    }
    return '$seed\nappKey:$trimmedAppKey';
  }

  String _compoundAlias(List<int> bytes) {
    final prefixLength = 1 + bytes[0] % 3;
    final bodyLength = 6 + bytes[1] % 7;
    final prefix = String.fromCharCodes(<int>[
      _prefixFirstAlphabet.codeUnitAt(
        bytes[2] % _prefixFirstAlphabet.length,
      ),
      for (final byte in bytes.skip(3).take(prefixLength - 1))
        _prefixNextAlphabet.codeUnitAt(byte % _prefixNextAlphabet.length),
    ]);
    final body = String.fromCharCodes(
      bytes.skip(5).take(bodyLength).map(
            (byte) => _bodyAlphabet.codeUnitAt(byte % _bodyAlphabet.length),
          ),
    );
    return '${prefix}_$body';
  }
}
