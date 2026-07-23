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
}
