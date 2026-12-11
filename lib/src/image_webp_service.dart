part of '../main.dart';

class ImageWebpConversionException implements Exception {
  const ImageWebpConversionException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum ImageWebpFileStatus { converted, skippedLarger, skippedExisting, failed }

class ImageWebpFileResult {
  const ImageWebpFileResult({
    required this.inputPath,
    required this.originalBytes,
    required this.outputPath,
    required this.outputBytes,
    required this.status,
    this.message,
  });

  final String inputPath;
  final int originalBytes;
  final String outputPath;
  final int outputBytes;
  final ImageWebpFileStatus status;
  final String? message;

  bool get converted => status == ImageWebpFileStatus.converted;

  int get savedBytes => converted ? originalBytes - outputBytes : 0;
}

class ImageWebpBatchResult {
  const ImageWebpBatchResult({
    required this.outputDirectory,
    required this.files,
    required this.quality,
    required this.elapsedMs,
  });

  final String outputDirectory;
  final List<ImageWebpFileResult> files;
  final int quality;
  final int elapsedMs;

  int get totalCount => files.length;

  int get convertedCount => files.where((file) => file.converted).length;

  int get skippedCount => files
      .where(
        (file) =>
            file.status == ImageWebpFileStatus.skippedLarger ||
            file.status == ImageWebpFileStatus.skippedExisting,
      )
      .length;

  int get failedCount =>
      files.where((file) => file.status == ImageWebpFileStatus.failed).length;

  int get sourceBytes => files.fold(0, (sum, file) => sum + file.originalBytes);

  int get convertedSourceBytes => files
      .where((file) => file.converted)
      .fold(0, (sum, file) => sum + file.originalBytes);

  int get writtenBytes => files.fold(0, (sum, file) => sum + file.outputBytes);

  int get savedBytes => files.fold(0, (sum, file) => sum + file.savedBytes);

  double get savedRatio {
    if (convertedSourceBytes <= 0) return 0;
    return savedBytes / convertedSourceBytes;
  }
}

class ImageWebpConverterService {
  Future<ImageWebpBatchResult> convert({
    required List<String> inputPaths,
    required String outputDirectory,
    int quality = 85,
    bool recursive = true,
    bool overwrite = false,
    bool skipWhenLarger = false,
    void Function(String message)? onProgress,
  }) async {
    final report = onProgress ?? (_) {};
    final resolvedInputs = <String>[];
    for (final rawPath in inputPaths) {
      final resolved = _expandHome(rawPath.trim());
      if (resolved.isEmpty) continue;
      resolvedInputs.add(resolved);
    }
    if (resolvedInputs.isEmpty) {
      throw const ImageWebpConversionException('图片或目录路径不能为空');
    }
    for (final resolvedInput in resolvedInputs) {
      if (FileSystemEntity.typeSync(resolvedInput) ==
          FileSystemEntityType.notFound) {
        throw ImageWebpConversionException('路径不存在：$resolvedInput');
      }
    }

    final resolvedOutput = _expandHome(outputDirectory.trim());
    if (resolvedOutput.isEmpty) {
      throw const ImageWebpConversionException('输出目录不能为空');
    }
    final outputDir = Directory(resolvedOutput)..createSync(recursive: true);

    final inputs = _collectWebpInputs(resolvedInputs, recursive: recursive);
    if (inputs.isEmpty) {
      throw const ImageWebpConversionException('没有找到可转换的图片');
    }

    final effectiveQuality = quality.clamp(1, 100);
    final stopwatch = Stopwatch()..start();
    final results = <ImageWebpFileResult>[];
    final usedOutputPaths = <String>{};

    for (var index = 0; index < inputs.length; index++) {
      final input = inputs[index];
      report('转换 ${path.basename(input.path)}（${index + 1}/${inputs.length}）');
      results.add(
        await _convertSingleImage(
          input: input,
          outputDirectory: outputDir.path,
          quality: effectiveQuality,
          overwrite: overwrite,
          skipWhenLarger: skipWhenLarger,
          usedOutputPaths: usedOutputPaths,
        ),
      );
    }

    stopwatch.stop();
    return ImageWebpBatchResult(
      outputDirectory: outputDir.path,
      files: List.unmodifiable(results),
      quality: effectiveQuality,
      elapsedMs: stopwatch.elapsedMilliseconds,
    );
  }

  List<File> _collectWebpInputs(
    List<String> inputPaths, {
    required bool recursive,
  }) {
    final seen = <String>{};
    final files = <File>[];

    for (final inputPath in inputPaths) {
      final inputType = FileSystemEntity.typeSync(inputPath);
      if (inputType == FileSystemEntityType.file) {
        final extension = path.extension(inputPath);
        if (!_isWebpConvertibleImage(extension)) {
          throw ImageWebpConversionException('不支持的图片格式：$extension');
        }
        final file = File(inputPath);
        if (seen.add(file.absolute.path)) files.add(file);
        continue;
      }

      if (inputType != FileSystemEntityType.directory) {
        throw ImageWebpConversionException('不支持的输入类型：$inputPath');
      }

      for (final entity in Directory(
        inputPath,
      ).listSync(recursive: recursive, followLinks: false)) {
        if (entity is! File) continue;
        if (!_isWebpConvertibleImage(path.extension(entity.path))) continue;
        if (seen.add(entity.absolute.path)) files.add(entity);
      }
    }

    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  Future<ImageWebpFileResult> _convertSingleImage({
    required File input,
    required String outputDirectory,
    required int quality,
    required bool overwrite,
    required bool skipWhenLarger,
    required Set<String> usedOutputPaths,
  }) async {
    final originalBytes = input.lengthSync();
    var outputPath = _uniqueWebpOutputPath(
      outputDirectory,
      path.basenameWithoutExtension(input.path),
      usedOutputPaths,
    );

    try {
      final outputFile = File(outputPath);
      if (outputFile.existsSync() && !overwrite) {
        return ImageWebpFileResult(
          inputPath: input.path,
          originalBytes: originalBytes,
          outputPath: outputPath,
          outputBytes: 0,
          status: ImageWebpFileStatus.skippedExisting,
          message: '目标已存在',
        );
      }

      final bytes = await input.readAsBytes();
      final webp = await _encodeWebp(bytes, quality);
      if (webp == null || webp.isEmpty) {
        return ImageWebpFileResult(
          inputPath: input.path,
          originalBytes: originalBytes,
          outputPath: outputPath,
          outputBytes: 0,
          status: ImageWebpFileStatus.failed,
          message: '编码失败',
        );
      }

      if (skipWhenLarger && webp.length >= bytes.length) {
        return ImageWebpFileResult(
          inputPath: input.path,
          originalBytes: originalBytes,
          outputPath: '',
          outputBytes: 0,
          status: ImageWebpFileStatus.skippedLarger,
          message: 'WebP 体积更大',
        );
      }

      outputFile.writeAsBytesSync(webp);
      return ImageWebpFileResult(
        inputPath: input.path,
        originalBytes: originalBytes,
        outputPath: outputFile.path,
        outputBytes: webp.length,
        status: ImageWebpFileStatus.converted,
      );
    } on Object catch (error) {
      return ImageWebpFileResult(
        inputPath: input.path,
        originalBytes: originalBytes,
        outputPath: outputPath,
        outputBytes: 0,
        status: ImageWebpFileStatus.failed,
        message: error.toString(),
      );
    }
  }
}

String _uniqueWebpOutputPath(
  String outputDirectory,
  String baseName,
  Set<String> usedOutputPaths,
) {
  final safeBaseName = baseName.isEmpty ? 'image' : baseName;
  var candidate = path.join(outputDirectory, '$safeBaseName.webp');
  var counter = 2;
  while (usedOutputPaths.contains(candidate)) {
    candidate = path.join(outputDirectory, '$safeBaseName-$counter.webp');
    counter += 1;
  }
  usedOutputPaths.add(candidate);
  return candidate;
}
