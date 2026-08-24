part of '../main.dart';

class IosOcrService {
  static const _channel = MethodChannel('xw_tool/ocr');

  Future<IosOcrResult> recognize({
    required String imagePath,
    required IosOcrRecognitionLevel level,
    required String languages,
    required bool usesLanguageCorrection,
  }) async {
    final resolvedPath = _expandHome(imagePath.trim());
    if (resolvedPath.isEmpty) {
      throw const FormatException('图片路径不能为空');
    }
    final file = File(resolvedPath);
    if (!await file.exists()) {
      throw FileSystemException('图片不存在', resolvedPath);
    }

    final response = await _channel.invokeMethod<Object?>('recognizeText', {
      'imagePath': resolvedPath,
      'recognitionLevel': iosOcrRecognitionLevelValue(level),
      'recognitionLanguages': parseIosOcrLanguages(languages),
      'usesLanguageCorrection': usesLanguageCorrection,
    });
    if (response is! Map) {
      throw const FormatException('OCR 返回数据格式不正确');
    }
    return IosOcrResult.fromJson(response);
  }

  Future<IosOcrAnnotatedImageResult> exportAnnotatedImage({
    required String imagePath,
    required IosOcrResult result,
    String? outputPath,
    int? colorSeed,
  }) async {
    final resolvedPath = _expandHome(imagePath.trim());
    if (resolvedPath.isEmpty) {
      throw const FormatException('图片路径不能为空');
    }
    if (result.boxes.isEmpty) {
      throw const FormatException('没有可输出的 OCR 文本区域');
    }

    final imageFile = File(resolvedPath);
    if (!await imageFile.exists()) {
      throw FileSystemException('图片不存在', resolvedPath);
    }

    final resolvedOutputPath = _expandHome(
      outputPath?.trim().isNotEmpty == true
          ? outputPath!.trim()
          : defaultIosOcrAnnotatedImageOutputPath(),
    );
    final outputFile = File(resolvedOutputPath);
    await outputFile.parent.create(recursive: true);

    final imageBytes = await imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    final sourceImage = frame.image;
    ui.Image? annotatedImage;

    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImage(sourceImage, Offset.zero, Paint());

      final random = Random(colorSeed ?? DateTime.now().microsecondsSinceEpoch);
      for (final box in result.boxes) {
        final rect = _clampedOcrBoxRect(
          box,
          sourceImage.width.toDouble(),
          sourceImage.height.toDouble(),
        );
        if (rect == null) continue;

        final color = Color.fromARGB(
          90,
          80 + random.nextInt(176),
          80 + random.nextInt(176),
          80 + random.nextInt(176),
        );
        canvas.drawRect(
          rect,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill,
        );
      }

      final picture = recorder.endRecording();
      annotatedImage = await picture.toImage(
        sourceImage.width,
        sourceImage.height,
      );
      picture.dispose();
      final byteData = await annotatedImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (byteData == null) {
        throw const FormatException('标注图片编码失败');
      }
      await outputFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

      return IosOcrAnnotatedImageResult(
        outputPath: resolvedOutputPath,
        boxCount: result.boxes.length,
        imageWidth: sourceImage.width,
        imageHeight: sourceImage.height,
      );
    } finally {
      sourceImage.dispose();
      annotatedImage?.dispose();
    }
  }
}

ui.Rect? _clampedOcrBoxRect(
  IosOcrBox box,
  double imageWidth,
  double imageHeight,
) {
  final left = box.x.clamp(0.0, imageWidth).toDouble();
  final top = box.y.clamp(0.0, imageHeight).toDouble();
  final right = (box.x + box.width).clamp(0.0, imageWidth).toDouble();
  final bottom = (box.y + box.height).clamp(0.0, imageHeight).toDouble();
  if (right <= left || bottom <= top) return null;
  return ui.Rect.fromLTRB(left, top, right, bottom);
}
