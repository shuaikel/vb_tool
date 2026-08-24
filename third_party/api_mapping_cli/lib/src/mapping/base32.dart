const String _alphabet = 'abcdefghijklmnopqrstuvwxyz234567';

String base32Encode(List<int> bytes) {
  final buffer = StringBuffer();
  var value = 0;
  var bitCount = 0;

  for (final byte in bytes) {
    value = (value << 8) | byte;
    bitCount += 8;
    while (bitCount >= 5) {
      buffer.write(_alphabet[(value >> (bitCount - 5)) & 31]);
      bitCount -= 5;
    }
  }

  if (bitCount > 0) {
    buffer.write(_alphabet[(value << (5 - bitCount)) & 31]);
  }
  return buffer.toString();
}
