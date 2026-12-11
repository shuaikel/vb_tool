import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' as archive;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:xw_tool/main.dart';

Uint8List? iccChunk(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  for (var offset = 12; offset + 8 <= bytes.length;) {
    final size = data.getUint32(offset + 4, Endian.little);
    if (offset + 8 + size > bytes.length) return null;
    if (ascii.decode(bytes.sublist(offset, offset + 4)) == 'ICCP') {
      return bytes.sublist(offset + 8, offset + 8 + size);
    }
    offset += 8 + size + size % 2;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('xw_tool/webp');
  final probe = Platform.environment['XW_WEBP_NATIVE_PROBE'];
  late Directory temporary;
  late Uint8List profile;
  var nativeCalls = 0;
  final nativeFailures = <String>[];

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('webp-color-');
    profile = img
        .decodePng(File('test/fixtures/display_p3.png').readAsBytesSync())!
        .iccProfile!
        .decompressed();
    nativeCalls = 0;
    nativeFailures.clear();
    // Normally exercise the Dart fallback. With a compiled probe, bridge only
    // the channel transport and call the actual production Swift encoder.
    if (probe != null) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            nativeCalls++;
            try {
              final arguments = call.arguments as Map;
              final input = File(path.join(temporary.path, 'native-input.png'))
                ..writeAsBytesSync(arguments['bytes'] as Uint8List);
              final output = File(
                path.join(temporary.path, 'native-output.webp'),
              );
              final process = await Process.run(probe, [
                '--convert',
                input.path,
                output.path,
                '${arguments['quality']}',
              ]);
              if (process.exitCode != 0) {
                throw StateError('${process.stdout}\n${process.stderr}');
              }
              return output.readAsBytesSync();
            } catch (error) {
              nativeFailures.add('$error');
              rethrow;
            }
          });
    }
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    temporary.deleteSync(recursive: true);
  });

  Uint8List p3Png({required bool alpha}) {
    final image = img.Image(width: 128, height: 128, numChannels: alpha ? 4 : 3)
      ..iccProfile = img.IccProfile(
        'Display P3',
        img.IccProfileCompression.none,
        profile,
      );
    final random = Random(42);
    for (final pixel in image) {
      pixel.setRgba(
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
        alpha ? 191 : 255,
      );
    }
    return img.encodePng(image);
  }

  void expectProfile(Uint8List output) {
    expect(iccChunk(output), orderedEquals(profile));
    if (probe != null) {
      // Native errors must fail the test even if the service falls back.
      expect(nativeFailures, isEmpty);
      expect(nativeCalls, 1);
    }
    // The native probe fully decodes with libwebp before returning. image 4.10.2
    // throws in its compressed-alpha decoder for some valid native WebPs, so
    // use its header parser for dimensions in that case.
    if (probe == null) expect(img.decodeWebP(output), isNotNull);
    final decoded = img.WebPDecoder().startDecode(output)!;
    expect(decoded.width, 128);
    expect(decoded.height, 128);
  }

  for (final alpha in [false, true]) {
    test('image conversion retains P3 ICC (alpha=$alpha)', () async {
      final input = File(path.join(temporary.path, 'photo.png'))
        ..writeAsBytesSync(p3Png(alpha: alpha));
      final output = Directory(path.join(temporary.path, 'out'));
      final result = await ImageWebpConverterService().convert(
        inputPaths: [input.path],
        outputDirectory: output.path,
        quality: 85,
      );
      expect(result.convertedCount, 1);
      expect(result.failedCount, 0);
      expectProfile(
        File(path.join(output.path, 'photo.webp')).readAsBytesSync(),
      );
    });

    test('Lottie embeds converted WebP with P3 ICC (alpha=$alpha)', () async {
      final folder = Directory(path.join(temporary.path, 'animation'))
        ..createSync();
      Directory(path.join(folder.path, 'images')).createSync();
      File(
        path.join(folder.path, 'images', 'photo.png'),
      ).writeAsBytesSync(p3Png(alpha: alpha));
      File(path.join(folder.path, 'data.json')).writeAsStringSync(
        jsonEncode({
          'v': '5.12.1',
          'fr': 30,
          'ip': 0,
          'op': 90,
          'w': 128,
          'h': 128,
          'layers': <Object>[],
          'assets': [
            {
              'id': 'image_0',
              'w': 128,
              'h': 128,
              'u': 'images/',
              'p': 'photo.png',
              'e': 0,
            },
          ],
        }),
      );
      final outputPath = path.join(temporary.path, 'out.lottie');
      final result = await LottieConverterService().convert(
        inputPath: folder.path,
        outputPath: outputPath,
        convertImagesToWebp: true,
        webpQuality: 85,
      );
      // Ensure we checked a real conversion, rather than an unchanged PNG.
      expect(result.webpConvertedCount, 1);
      final zip = archive.ZipDecoder().decodeBytes(
        File(outputPath).readAsBytesSync(),
      );
      final image = zip.files.singleWhere((file) => file.name.startsWith('i/'));
      expect(image.name, endsWith('.webp'));
      expectProfile(Uint8List.fromList(image.content as List<int>));
      final animation =
          jsonDecode(
                utf8.decode(
                  zip.files
                          .singleWhere((file) => file.name.startsWith('a/'))
                          .content
                      as List<int>,
                ),
              )
              as Map;
      final asset = (animation['assets'] as List).single as Map;
      expect(asset['u'], '/i/');
      expect(asset['p'], endsWith('.webp'));
    });
  }
}
