import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:xw_tool/src/domestic_tts_service.dart';

void main() {
  test('MP3 needs complete frames, including the last frame', () {
    final frame = Uint8List(417)..setRange(0, 4, [255, 251, 144, 0]);
    expect(DomesticTtsAudio(frame, 0).extension, 'mp3');
    for (final invalid in [
      [255, 251, 144, 0],
      frame.sublist(0, 416),
      [...frame, 255, 251, 144, 0],
      [...frame, 99],
    ]) {
      expect(
        () => DomesticTtsAudio(Uint8List.fromList(invalid), 0).extension,
        throwsA(isA<DomesticTtsException>()),
      );
    }
  });

  test('MP3 accepts MPEG2 and MPEG2.5 sample rates', () {
    // MPEG2: 128kbps, 24kHz, 72*128000/24000 = 384 bytes.
    final mpeg2 = Uint8List(384)..setRange(0, 4, [255, 243, 196, 0]);
    // MPEG2.5: 64kbps, 12kHz, 72*64000/12000 = 384 bytes.
    final mpeg25 = Uint8List(384)..setRange(0, 4, [255, 227, 132, 0]);
    expect(DomesticTtsAudio(mpeg2, 0).extension, 'mp3');
    expect(DomesticTtsAudio(mpeg25, 0).extension, 'mp3');
  });

  test('ID3 metadata alone or with missing tag body is not playable audio', () {
    final frame = Uint8List(417)..setRange(0, 4, [255, 251, 144, 0]);
    const tag = [73, 68, 51, 4, 0, 0, 0, 0, 0, 0];
    expect(
      DomesticTtsAudio(Uint8List.fromList([...tag, ...frame]), 0).extension,
      'mp3',
    );
    final tail = Uint8List(128)..setRange(0, 3, [84, 65, 71]);
    expect(
      DomesticTtsAudio(Uint8List.fromList([...frame, ...tail]), 0).extension,
      'mp3',
    );
    for (final invalid in [
      tag,
      [73, 68, 51, 4, 0, 0, 0, 0, 0, 20, 1, 2],
    ]) {
      expect(
        () => DomesticTtsAudio(Uint8List.fromList(invalid), 0).extension,
        throwsA(isA<DomesticTtsException>()),
      );
    }
  });

  test('WAV must contain complete format and audio data chunks', () {
    final wav = Uint8List(46);
    wav.setRange(0, 4, 'RIFF'.codeUnits);
    wav.setRange(8, 12, 'WAVE'.codeUnits);
    wav.setRange(12, 16, 'fmt '.codeUnits);
    wav.setRange(36, 40, 'data'.codeUnits);
    final data = ByteData.sublistView(wav);
    data.setUint32(4, 38, Endian.little);
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, 24000, Endian.little);
    data.setUint32(28, 48000, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    data.setUint32(40, 2, Endian.little);
    expect(DomesticTtsAudio(wav, 0).extension, 'wav');
    data.setUint32(40, 4, Endian.little);
    expect(
      () => DomesticTtsAudio(wav, 0).extension,
      throwsA(isA<DomesticTtsException>()),
    );
    data.setUint32(40, 0, Endian.little);
    expect(
      () => DomesticTtsAudio(wav, 0).extension,
      throwsA(isA<DomesticTtsException>()),
    );
  });
}
