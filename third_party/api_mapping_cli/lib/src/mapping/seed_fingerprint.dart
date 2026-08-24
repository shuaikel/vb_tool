import 'dart:convert';

import 'package:crypto/crypto.dart';

String seedFingerprint(String seed) {
  return 'sha256:${sha256.convert(utf8.encode(seed))}';
}
