part of '../main.dart';

class ImageDeskewService {
  static const _channel = MethodChannel('xw_tool/image_deskew');

  Future<ImageDeskewResult> deskew({
    required String inputPath,
    required String outputPath,
  }) async {
    final resolvedInputPath = _expandHome(inputPath.trim());
    final resolvedOutputPath = _expandHome(outputPath.trim());
    if (resolvedInputPath.isEmpty) {
      throw const FormatException('图片路径不能为空');
    }
    if (resolvedOutputPath.isEmpty) {
      throw const FormatException('输出路径不能为空');
    }

    if (!await File(resolvedInputPath).exists()) {
      throw FileSystemException('图片不存在', resolvedInputPath);
    }
    await File(resolvedOutputPath).parent.create(recursive: true);

    final response = await _channel.invokeMethod<Object?>('deskew', {
      'inputPath': resolvedInputPath,
      'outputPath': resolvedOutputPath,
    });
    if (response is! Map) {
      throw const FormatException('文档纠偏返回数据格式不正确');
    }
    return ImageDeskewResult.fromJson(response);
  }
}
