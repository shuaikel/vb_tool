part of '../main.dart';

class LottieConversionException implements Exception {
  const LottieConversionException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LottieConversionResult {
  const LottieConversionResult({
    required this.inputPath,
    required this.outputPath,
    required this.animationJsonPath,
    required this.animationId,
    required this.width,
    required this.height,
    required this.frameCount,
    required this.durationSeconds,
    required this.imageAssetCount,
    required this.webpConvertedCount,
    required this.originalKeptCount,
    required this.webpFailedCount,
    required this.remoteAssetCount,
    required this.sourceJsonBytes,
    required this.outputBytes,
    required this.elapsedMs,
  });

  final String inputPath;
  final String outputPath;
  final String animationJsonPath;
  final String animationId;
  final int width;
  final int height;
  final int frameCount;
  final double durationSeconds;
  final int imageAssetCount;
  final int webpConvertedCount;
  final int originalKeptCount;
  final int webpFailedCount;
  final int remoteAssetCount;
  final int sourceJsonBytes;
  final int outputBytes;
  final int elapsedMs;
}

class LottieConverterService {
  Future<LottieConversionResult> convert({
    required String inputPath,
    required String outputPath,
    required bool convertImagesToWebp,
    int webpQuality = 85,
    void Function(String message)? onProgress,
  }) async {
    final resolvedInput = _expandHome(inputPath.trim());
    if (resolvedInput.isEmpty) {
      throw const LottieConversionException('Lottie 路径不能为空');
    }
    if (FileSystemEntity.typeSync(resolvedInput) ==
        FileSystemEntityType.notFound) {
      throw LottieConversionException('Lottie 路径不存在：$resolvedInput');
    }

    final resolvedOutput = _expandHome(outputPath.trim());
    if (resolvedOutput.isEmpty) {
      throw const LottieConversionException('输出路径不能为空');
    }
    final outputFile = resolvedOutput.toLowerCase().endsWith('.lottie')
        ? resolvedOutput
        : '$resolvedOutput.lottie';

    return _runLottieConversion(
      inputPath: resolvedInput,
      outputPath: outputFile,
      convertImagesToWebp: convertImagesToWebp,
      webpQuality: webpQuality.clamp(1, 100),
      report: onProgress ?? (_) {},
    );
  }
}

Future<LottieConversionResult> _runLottieConversion({
  required String inputPath,
  required String outputPath,
  required bool convertImagesToWebp,
  required int webpQuality,
  required void Function(String message) report,
}) async {
  final stopwatch = Stopwatch()..start();
  report('读取 Lottie JSON');
  final input = _resolveLottieInput(inputPath);
  final jsonBytes = await input.jsonFile.readAsBytes();
  final decoded = jsonDecode(utf8.decode(jsonBytes));
  if (decoded is! Map) {
    throw const LottieConversionException('Lottie JSON 根节点必须是对象');
  }
  final animation = <String, Object?>{
    for (final entry in decoded.entries) entry.key.toString(): entry.value,
  };
  if (animation['layers'] is! List) {
    throw const LottieConversionException('Lottie JSON 缺少 layers 字段');
  }

  final animationId = _safeAnimationId(
    _animationIdSource(input.jsonFile, input.baseDirectory),
  );
  final assetsValue = animation['assets'];
  final assets = assetsValue is List ? assetsValue : <Object?>[];
  final imageAssetCount = assets
      .where((asset) => asset is Map && _isLottieImageAsset(asset))
      .length;

  final packagedFiles = <archive.ArchiveFile>[];
  final usedFileNames = <String>{};
  final packagedBySource = <String, String>{};
  final missingAssets = <String>[];
  var processedImages = 0;
  var webpConverted = 0;
  var originalKept = 0;
  var webpFailed = 0;
  var remoteAssets = 0;

  for (final asset in assets) {
    if (asset is! Map) continue;
    if (!_isLottieImageAsset(asset)) continue;

    final p = asset['p'];
    if (p is! String || p.isEmpty) {
      originalKept += 1;
      continue;
    }
    final u = asset['u'] is String ? asset['u']! as String : '';
    if (_isRemoteAssetReference(u) || _isRemoteAssetReference(p)) {
      remoteAssets += 1;
      continue;
    }

    processedImages += 1;
    report('读取图片 $processedImages/$imageAssetCount');
    final source = await _loadLottieImage(input.baseDirectory, u, p);
    if (source == null) {
      missingAssets.add(u.isEmpty ? p : '$u$p');
      continue;
    }

    final existingFileName = packagedBySource[source.key];
    if (existingFileName != null) {
      _applyPackagedAsset(asset, existingFileName);
      continue;
    }

    var bytes = source.bytes;
    var extension = source.extension;
    if (convertImagesToWebp && _canConvertToWebp(extension)) {
      report('转换 WebP $processedImages/$imageAssetCount');
      final webpBytes = await _encodeWebp(source.bytes, webpQuality);
      if (webpBytes == null) {
        webpFailed += 1;
      } else if (webpBytes.length < bytes.length) {
        bytes = webpBytes;
        extension = 'webp';
        webpConverted += 1;
      } else {
        originalKept += 1;
      }
    } else {
      originalKept += 1;
    }

    final baseName = _assetBaseName(asset, p);
    final fileName = _uniqueAssetFileName(baseName, extension, usedFileNames);
    packagedBySource[source.key] = fileName;
    packagedFiles.add(archive.ArchiveFile('i/$fileName', bytes.length, bytes));
    _applyPackagedAsset(asset, fileName);
  }

  if (missingAssets.isNotEmpty) {
    final preview = missingAssets.take(10).join('\n');
    final more = missingAssets.length > 10
        ? '\n... 另有 ${missingAssets.length - 10} 个'
        : '';
    throw LottieConversionException(
      '缺少 ${missingAssets.length} 个图片文件：\n$preview$more',
    );
  }

  report('打包 dotLottie');
  final animationBytes = Uint8List.fromList(utf8.encode(jsonEncode(animation)));
  final manifestBytes = Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'version': '2',
        'generator': 'xw_tool_lottie_converter',
        'animations': [
          {'id': animationId},
        ],
      }),
    ),
  );

  final container = archive.Archive();
  container.addFile(
    archive.ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
  );
  container.addFile(
    archive.ArchiveFile(
      'a/$animationId.json',
      animationBytes.length,
      animationBytes,
    ),
  );
  for (final file in packagedFiles) {
    container.addFile(file);
  }

  final zipped = Uint8List.fromList(
    archive.ZipEncoder().encodeBytes(container),
  );
  final outputFile = File(outputPath);
  await outputFile.parent.create(recursive: true);
  await outputFile.writeAsBytes(zipped, flush: true);

  final frameRate = _doubleValue(animation['fr']);
  final inPoint = _doubleValue(animation['ip']);
  final outPoint = _doubleValue(animation['op']);
  final frameCount = outPoint > inPoint ? (outPoint - inPoint).round() : 0;

  return LottieConversionResult(
    inputPath: inputPath,
    outputPath: outputFile.path,
    animationJsonPath: input.jsonFile.path,
    animationId: animationId,
    width: _jsonInt(animation['w']),
    height: _jsonInt(animation['h']),
    frameCount: frameCount,
    durationSeconds: frameRate > 0 ? (outPoint - inPoint) / frameRate : 0,
    imageAssetCount: imageAssetCount,
    webpConvertedCount: webpConverted,
    originalKeptCount: originalKept,
    webpFailedCount: webpFailed,
    remoteAssetCount: remoteAssets,
    sourceJsonBytes: jsonBytes.length,
    outputBytes: zipped.length,
    elapsedMs: stopwatch.elapsedMilliseconds,
  );
}

class _ResolvedLottieInput {
  const _ResolvedLottieInput({
    required this.jsonFile,
    required this.baseDirectory,
  });

  final File jsonFile;
  final Directory baseDirectory;
}

class _LottieImageSource {
  const _LottieImageSource({
    required this.key,
    required this.bytes,
    required this.extension,
  });

  final String key;
  final Uint8List bytes;
  final String extension;
}

_ResolvedLottieInput _resolveLottieInput(String inputPath) {
  final type = FileSystemEntity.typeSync(inputPath);
  if (type == FileSystemEntityType.directory) {
    final directory = Directory(inputPath);
    final candidates =
        <File>[
          for (final entity in directory.listSync())
            if (entity is File && entity.path.toLowerCase().endsWith('.json'))
              entity,
        ]..sort(
          (a, b) => path
              .basename(a.path)
              .toLowerCase()
              .compareTo(path.basename(b.path).toLowerCase()),
        );
    final valid = [
      for (final candidate in candidates)
        if (_isLottieJsonFile(candidate)) candidate,
    ];
    if (valid.isEmpty) {
      throw LottieConversionException(
        '目录中未找到有效的 Lottie JSON（需要包含 fr / op / layers）：$inputPath',
      );
    }
    final preferred = valid.firstWhere(
      (file) => path.basename(file.path).toLowerCase() == 'data.json',
      orElse: () => valid.first,
    );
    return _ResolvedLottieInput(jsonFile: preferred, baseDirectory: directory);
  }

  final file = File(inputPath);
  if (!file.existsSync()) {
    throw LottieConversionException('Lottie 文件不存在：$inputPath');
  }
  if (!_isLottieJsonFile(file)) {
    throw const LottieConversionException('所选文件不是有效的 Lottie JSON');
  }
  return _ResolvedLottieInput(jsonFile: file, baseDirectory: file.parent);
}

bool _isLottieJsonFile(File file) {
  try {
    final decoded = jsonDecode(utf8.decode(file.readAsBytesSync()));
    return decoded is Map &&
        decoded['layers'] is List &&
        decoded['fr'] is num &&
        decoded['op'] is num;
  } on Object {
    return false;
  }
}

bool _isLottieImageAsset(Map<dynamic, dynamic> asset) {
  if (asset.containsKey('xt')) return false;
  final p = asset['p'];
  if (p is! String || p.isEmpty) return false;
  if (p.startsWith('data:')) return p.startsWith('data:image/');
  if (!(asset['w'] is num && asset['h'] is num)) return false;
  return !_isAudioFileExtension(path.extension(p).toLowerCase());
}

bool _isRemoteAssetReference(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized.startsWith('http://') || normalized.startsWith('https://');
}

bool _isAudioFileExtension(String extension) {
  return const {
    '.mp3',
    '.wav',
    '.ogg',
    '.m4a',
    '.aac',
    '.flac',
    '.opus',
  }.contains(extension.toLowerCase());
}

String? _extensionFromDataUriHeader(String header) {
  final normalized = header.toLowerCase();
  if (!normalized.startsWith('data:image/')) return null;
  final mime = normalized.substring('data:image/'.length).split(';').first;
  return switch (mime) {
    'jpeg' || 'jpg' => 'jpg',
    'svg+xml' => 'svg',
    final value when value.isNotEmpty => value.replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '',
    ),
    _ => null,
  };
}

Future<_LottieImageSource?> _loadLottieImage(
  Directory baseDirectory,
  String u,
  String p,
) async {
  if (p.startsWith('data:')) {
    final commaIndex = p.indexOf(',');
    if (commaIndex < 0) return null;
    final extension = _extensionFromDataUriHeader(p.substring(0, commaIndex));
    if (extension == null) return null;
    final Uint8List bytes;
    try {
      bytes = base64Decode(p.substring(commaIndex + 1));
    } on FormatException {
      return null;
    }
    if (bytes.isEmpty) return null;
    return _LottieImageSource(
      key: 'inline:$extension:${bytes.length}:${p.hashCode}',
      bytes: bytes,
      extension: extension,
    );
  }

  final file = _resolveAssetFile(baseDirectory, u, p);
  if (file == null) return null;
  final extension = path
      .extension(file.path)
      .toLowerCase()
      .replaceFirst(RegExp(r'^\.'), '');
  if (extension.isEmpty) return null;
  return _LottieImageSource(
    key: file.path,
    bytes: await file.readAsBytes(),
    extension: extension,
  );
}

File? _resolveAssetFile(Directory baseDirectory, String u, String p) {
  final candidates = <String>[];
  final normalizedP = p.replaceAll('\\', '/');
  if (path.isAbsolute(normalizedP) && File(normalizedP).existsSync()) {
    candidates.add(normalizedP);
  }
  final normalizedU = u.replaceAll('\\', '/');
  candidates.add(
    path.normalize(path.join(baseDirectory.path, normalizedU, normalizedP)),
  );
  candidates.add(
    path.normalize(
      path.join(
        baseDirectory.path,
        normalizedU.replaceFirst(RegExp(r'^/+'), ''),
        normalizedP.replaceFirst(RegExp(r'^/+'), ''),
      ),
    ),
  );
  candidates.add(path.normalize(path.join(baseDirectory.path, normalizedP)));
  for (final candidate in candidates) {
    final file = File(candidate);
    if (file.existsSync()) return file;
  }
  return null;
}

String _assetBaseName(Map<dynamic, dynamic> asset, String p) {
  String raw;
  if (p.startsWith('data:')) {
    final id = asset['id'];
    raw = id is String && id.trim().isNotEmpty ? id : 'image';
  } else {
    raw = path.basenameWithoutExtension(p);
  }
  final sanitized = raw
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^[-_.]+|[-_.]+$'), '');
  return sanitized.isEmpty ? 'image' : sanitized;
}

String _uniqueAssetFileName(
  String baseName,
  String extension,
  Set<String> usedFileNames,
) {
  final normalizedExtension = extension.toLowerCase().replaceFirst(
    RegExp(r'^\.'),
    '',
  );
  var candidate = '$baseName.$normalizedExtension';
  var counter = 2;
  while (usedFileNames.contains(candidate)) {
    candidate = '$baseName-$counter.$normalizedExtension';
    counter += 1;
  }
  usedFileNames.add(candidate);
  return candidate;
}

void _applyPackagedAsset(Map<dynamic, dynamic> asset, String fileName) {
  asset['p'] = fileName;
  asset['u'] = '/i/';
  asset['e'] = 0;
}

String _animationIdSource(File jsonFile, Directory baseDirectory) {
  final jsonBaseName = path.basenameWithoutExtension(jsonFile.path);
  final normalized = jsonBaseName.toLowerCase();
  if (const {'data', 'animation', 'anim', 'lottie'}.contains(normalized)) {
    final folderName = path.basename(baseDirectory.path);
    if (folderName.isNotEmpty) return folderName;
  }
  return jsonBaseName;
}

String _safeAnimationId(String value) {
  final sanitized = value
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^[-_.]+|[-_.]+$'), '');
  return sanitized.isEmpty ? 'animation' : sanitized;
}
