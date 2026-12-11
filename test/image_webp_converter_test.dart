import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:xw_tool/main.dart';

void main() {
  late Directory tempDirectory;

  setUp(() {
    tempDirectory = Directory.systemTemp.createTempSync('image-webp-test-');
  });

  tearDown(() {
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  Uint8List tinyPng({int red = 20, int green = 120, int blue = 200}) {
    final image = img.Image(width: 16, height: 16);
    img.fill(image, color: img.ColorRgba8(red, green, blue, 255));
    return img.encodePng(image);
  }

  Uint8List tinyJpeg() {
    final image = img.Image(width: 16, height: 16);
    img.fill(image, color: img.ColorRgba8(200, 80, 40, 255));
    return img.encodeJpg(image);
  }

  void expectWebp(Uint8List bytes) {
    expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(bytes.sublist(8, 12)), 'WEBP');
  }

  test('converts a single image to webp', () async {
    final input = File(path.join(tempDirectory.path, 'cat.png'))
      ..writeAsBytesSync(tinyPng());
    final outputDirectory = Directory(path.join(tempDirectory.path, 'out'));

    final result = await ImageWebpConverterService().convert(
      inputPaths: [input.path],
      outputDirectory: outputDirectory.path,
      quality: 80,
    );

    expect(result.totalCount, 1);
    expect(result.convertedCount, 1);
    expect(result.failedCount, 0);
    expect(result.quality, 80);

    final output = File(path.join(outputDirectory.path, 'cat.webp'));
    expect(output.existsSync(), isTrue);
    final bytes = output.readAsBytesSync();
    expectWebp(bytes);
    expect(result.files.single.outputBytes, bytes.length);
  });

  test('converts multiple selected files and de-duplicates paths', () async {
    final first = File(path.join(tempDirectory.path, 'one.png'))
      ..writeAsBytesSync(tinyPng());
    final second = File(path.join(tempDirectory.path, 'two.jpg'))
      ..writeAsBytesSync(tinyJpeg());
    final outputDirectory = Directory(path.join(tempDirectory.path, 'multi'));

    final result = await ImageWebpConverterService().convert(
      inputPaths: [first.path, second.path, first.path],
      outputDirectory: outputDirectory.path,
    );

    expect(result.totalCount, 2);
    expect(result.convertedCount, 2);
    expect(
      File(path.join(outputDirectory.path, 'one.webp')).existsSync(),
      isTrue,
    );
    expect(
      File(path.join(outputDirectory.path, 'two.webp')).existsSync(),
      isTrue,
    );
  });

  test('walks subdirectories only when recursive is enabled', () async {
    File(path.join(tempDirectory.path, 'top.png')).writeAsBytesSync(tinyPng());
    final subdirectory = Directory(path.join(tempDirectory.path, 'nested'))
      ..createSync();
    File(
      path.join(subdirectory.path, 'inner.jpg'),
    ).writeAsBytesSync(tinyJpeg());

    final shallowDirectory = Directory(
      path.join(tempDirectory.path, 'shallow'),
    );
    final shallow = await ImageWebpConverterService().convert(
      inputPaths: [tempDirectory.path],
      outputDirectory: shallowDirectory.path,
      recursive: false,
    );
    expect(shallow.totalCount, 1);

    final deepDirectory = Directory(path.join(tempDirectory.path, 'deep'));
    final deep = await ImageWebpConverterService().convert(
      inputPaths: [tempDirectory.path],
      outputDirectory: deepDirectory.path,
      recursive: true,
    );
    expect(deep.totalCount, 2);
    expect(deep.convertedCount, 2);
    expect(
      File(path.join(deepDirectory.path, 'top.webp')).existsSync(),
      isTrue,
    );
    expect(
      File(path.join(deepDirectory.path, 'inner.webp')).existsSync(),
      isTrue,
    );
  });

  test('suffixes duplicate output names', () async {
    final first = Directory(path.join(tempDirectory.path, 'a'))..createSync();
    final second = Directory(path.join(tempDirectory.path, 'b'))..createSync();
    File(path.join(first.path, 'photo.png')).writeAsBytesSync(tinyPng());
    File(path.join(second.path, 'photo.png')).writeAsBytesSync(tinyJpeg());

    final outputDirectory = Directory(path.join(tempDirectory.path, 'out'));
    final result = await ImageWebpConverterService().convert(
      inputPaths: [tempDirectory.path],
      outputDirectory: outputDirectory.path,
      recursive: true,
    );

    expect(result.convertedCount, 2);
    expect(
      File(path.join(outputDirectory.path, 'photo.webp')).existsSync(),
      isTrue,
    );
    expect(
      File(path.join(outputDirectory.path, 'photo-2.webp')).existsSync(),
      isTrue,
    );
  });

  test('keeps existing files by default and overwrites when asked', () async {
    final input = File(path.join(tempDirectory.path, 'cat.png'))
      ..writeAsBytesSync(tinyPng());
    final outputDirectory = Directory(path.join(tempDirectory.path, 'out'))
      ..createSync();
    final output = File(path.join(outputDirectory.path, 'cat.webp'))
      ..writeAsBytesSync([1, 2, 3, 4]);

    final skipped = await ImageWebpConverterService().convert(
      inputPaths: [input.path],
      outputDirectory: outputDirectory.path,
    );
    expect(skipped.skippedCount, 1);
    expect(skipped.convertedCount, 0);
    expect(output.readAsBytesSync(), [1, 2, 3, 4]);

    final overwritten = await ImageWebpConverterService().convert(
      inputPaths: [input.path],
      outputDirectory: outputDirectory.path,
      overwrite: true,
    );
    expect(overwritten.convertedCount, 1);
    expectWebp(output.readAsBytesSync());
  });

  test('rejects unsupported extensions', () async {
    final input = File(path.join(tempDirectory.path, 'notes.txt'))
      ..writeAsStringSync('hello');

    await expectLater(
      ImageWebpConverterService().convert(
        inputPaths: [input.path],
        outputDirectory: path.join(tempDirectory.path, 'out'),
      ),
      throwsA(
        isA<ImageWebpConversionException>().having(
          (error) => error.message,
          'message',
          contains('不支持的图片格式'),
        ),
      ),
    );
  });

  test('reports an empty directory', () async {
    final input = Directory(path.join(tempDirectory.path, 'empty'))
      ..createSync();

    await expectLater(
      ImageWebpConverterService().convert(
        inputPaths: [input.path],
        outputDirectory: path.join(tempDirectory.path, 'out'),
      ),
      throwsA(
        isA<ImageWebpConversionException>().having(
          (error) => error.message,
          'message',
          contains('没有找到可转换的图片'),
        ),
      ),
    );
  });

  testWidgets('image webp page exposes conversion controls', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ImageWebpPage()));

    expect(find.text('图片转 WebP'), findsOneWidget);
    expect(find.text('开始转换'), findsOneWidget);
    expect(find.text('包含子目录'), findsOneWidget);
    expect(find.text('体积更大时跳过'), findsOneWidget);
  });
}
