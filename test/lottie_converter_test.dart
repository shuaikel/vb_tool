import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' as archive;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:xw_tool/main.dart';

void main() {
  late Directory tempDirectory;

  setUp(() {
    tempDirectory = Directory.systemTemp.createTempSync(
      'lottie-converter-test-',
    );
  });

  tearDown(() {
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  Uint8List tinyPng() {
    final image = img.Image(width: 8, height: 8);
    img.fill(image, color: img.ColorRgba8(220, 60, 60, 255));
    return img.encodePng(image);
  }

  Directory createLottieFolder({String jsonFileName = 'data.json'}) {
    final folder = Directory(path.join(tempDirectory.path, 'animation'))
      ..createSync(recursive: true);
    Directory(path.join(folder.path, 'images')).createSync(recursive: true);
    File(
      path.join(folder.path, 'images', 'img_0.png'),
    ).writeAsBytesSync(tinyPng());
    File(path.join(folder.path, jsonFileName)).writeAsStringSync(
      jsonEncode({
        'v': '5.12.1',
        'fr': 30,
        'ip': 0,
        'op': 90,
        'w': 100,
        'h': 100,
        'layers': <Object>[],
        'assets': [
          {
            'id': 'image_0',
            'w': 8,
            'h': 8,
            'u': 'images/',
            'p': 'img_0.png',
            'e': 0,
          },
        ],
      }),
    );
    return folder;
  }

  Map<String, Object?> readAnimation(archive.Archive archiveFile) {
    final entry = archiveFile.files.firstWhere(
      (file) => file.name.startsWith('a/') && file.name.endsWith('.json'),
    );
    final decoded = jsonDecode(utf8.decode(entry.content as List<int>));
    return Map<String, Object?>.from(decoded as Map);
  }

  test('converts lottie folder without webp conversion', () async {
    final folder = createLottieFolder();
    final outputPath = path.join(tempDirectory.path, 'out.lottie');

    final result = await LottieConverterService().convert(
      inputPath: folder.path,
      outputPath: outputPath,
      convertImagesToWebp: false,
    );

    expect(File(outputPath).existsSync(), isTrue);
    expect(result.imageAssetCount, 1);
    expect(result.webpConvertedCount, 0);
    expect(result.originalKeptCount, 1);
    expect(result.width, 100);
    expect(result.frameCount, 90);

    final archiveFile = archive.ZipDecoder().decodeBytes(
      File(outputPath).readAsBytesSync(),
    );
    final names = archiveFile.files.map((file) => file.name).toList();
    expect(names, contains('manifest.json'));
    expect(names.any((name) => name.startsWith('a/')), isTrue);
    expect(names, contains('i/img_0.png'));

    final manifest = jsonDecode(
      utf8.decode(
        archiveFile.files
                .firstWhere((file) => file.name == 'manifest.json')
                .content
            as List<int>,
      ),
    );
    expect(manifest['version'], '2');

    final animation = readAnimation(archiveFile);
    final assets = animation['assets']! as List;
    final imageAsset = assets.first as Map;
    expect(imageAsset['u'], '/i/');
    expect(imageAsset['p'], 'img_0.png');
    expect(imageAsset['e'], 0);
  });

  test('converts images to webp when enabled', () async {
    final folder = createLottieFolder();
    final outputPath = path.join(tempDirectory.path, 'out-webp.lottie');

    final result = await LottieConverterService().convert(
      inputPath: folder.path,
      outputPath: outputPath,
      convertImagesToWebp: true,
      webpQuality: 80,
    );

    expect(result.webpConvertedCount, 1);
    expect(result.originalKeptCount, 0);

    final archiveFile = archive.ZipDecoder().decodeBytes(
      File(outputPath).readAsBytesSync(),
    );
    final imageEntry = archiveFile.files.firstWhere(
      (file) => file.name.startsWith('i/'),
    );
    expect(imageEntry.name, endsWith('.webp'));
    final bytes = imageEntry.content as List<int>;
    expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(bytes.sublist(8, 12)), 'WEBP');

    final animation = readAnimation(archiveFile);
    final imageAsset = (animation['assets']! as List).first as Map;
    expect(imageAsset['p'], endsWith('.webp'));
    expect(imageAsset['u'], '/i/');
  });

  test('accepts a json file as input', () async {
    final folder = createLottieFolder(jsonFileName: 'animation.json');
    final outputPath = path.join(tempDirectory.path, 'single.lottie');

    final result = await LottieConverterService().convert(
      inputPath: path.join(folder.path, 'animation.json'),
      outputPath: outputPath,
      convertImagesToWebp: false,
    );

    expect(File(outputPath).existsSync(), isTrue);
    expect(result.animationId, 'animation');
  });

  test('supports inline data uri image assets', () async {
    final folder = Directory(path.join(tempDirectory.path, 'inline'))
      ..createSync(recursive: true);
    final dataUri = 'data:image/png;base64,'
        '${base64Encode(tinyPng())}';
    File(path.join(folder.path, 'data.json')).writeAsStringSync(
      jsonEncode({
        'fr': 30,
        'ip': 0,
        'op': 30,
        'w': 8,
        'h': 8,
        'layers': <Object>[],
        'assets': [
          {
            'id': 'inline_image',
            'w': 8,
            'h': 8,
            'u': '',
            'p': dataUri,
            'e': 1,
          },
        ],
      }),
    );

    final outputPath = path.join(tempDirectory.path, 'inline.lottie');
    final result = await LottieConverterService().convert(
      inputPath: folder.path,
      outputPath: outputPath,
      convertImagesToWebp: false,
    );

    expect(result.imageAssetCount, 1);
    final archiveFile = archive.ZipDecoder().decodeBytes(
      File(outputPath).readAsBytesSync(),
    );
    expect(
      archiveFile.files.any(
        (file) => file.name == 'i/inline_image.png',
      ),
      isTrue,
    );
    final animation = readAnimation(archiveFile);
    final imageAsset = (animation['assets']! as List).first as Map;
    expect(imageAsset['p'], 'inline_image.png');
    expect(imageAsset['u'], '/i/');
  });

  test('reports missing image files', () async {
    final folder = createLottieFolder()..deleteSync(recursive: true);
    Directory(folder.path).createSync(recursive: true);
    File(path.join(folder.path, 'data.json')).writeAsStringSync(
      jsonEncode({
        'fr': 30,
        'ip': 0,
        'op': 30,
        'w': 8,
        'h': 8,
        'layers': <Object>[],
        'assets': [
          {
            'id': 'image_0',
            'w': 8,
            'h': 8,
            'u': 'images/',
            'p': 'img_0.png',
            'e': 0,
          },
        ],
      }),
    );

    await expectLater(
      LottieConverterService().convert(
        inputPath: folder.path,
        outputPath: path.join(tempDirectory.path, 'missing.lottie'),
        convertImagesToWebp: false,
      ),
      throwsA(
        isA<LottieConversionException>().having(
          (error) => error.message,
          'message',
          contains('缺少 1 个图片文件'),
        ),
      ),
    );
  });
}
