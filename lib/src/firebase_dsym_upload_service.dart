part of '../main.dart';

typedef FirebaseDsymProcessRunner =
    Future<ProcessResult> Function(String executable, List<String> arguments);
typedef FirebaseDsymAssetLoader = Future<ByteData> Function(String assetPath);
typedef FirebaseDsymSupportDirectoryPathProvider = String Function();

const firebaseDsymUploadSymbolsAssetPath = 'assets/firebase/upload-symbols';

Future<ProcessResult> _runFirebaseDsymProcess(
  String executable,
  List<String> arguments,
) {
  return Process.run(executable, arguments);
}

Future<ByteData> _loadFirebaseDsymAsset(String assetPath) {
  return rootBundle.load(assetPath);
}

String _defaultFirebaseDsymSupportDirectoryPath() {
  final home = Platform.environment['HOME']?.trim();
  if (home == null || home.isEmpty) {
    return path.join(Directory.systemTemp.path, 'XWTool');
  }
  return path.join(home, 'Library', 'Application Support', 'XWTool');
}

class FirebaseDsymUploadService {
  const FirebaseDsymUploadService({
    FirebaseDsymProcessRunner processRunner = _runFirebaseDsymProcess,
    FirebaseDsymAssetLoader assetLoader = _loadFirebaseDsymAsset,
    FirebaseDsymSupportDirectoryPathProvider supportDirectoryPathProvider =
        _defaultFirebaseDsymSupportDirectoryPath,
  }) : _processRunner = processRunner,
       _assetLoader = assetLoader,
       _supportDirectoryPathProvider = supportDirectoryPathProvider;

  final FirebaseDsymProcessRunner _processRunner;
  final FirebaseDsymAssetLoader _assetLoader;
  final FirebaseDsymSupportDirectoryPathProvider _supportDirectoryPathProvider;

  Future<String> resolveUploadSymbolsPath(
    FirebaseDsymUploadConfig config,
  ) async {
    final explicitPath = _expandHome(config.uploadSymbolsPath.trim());
    if (explicitPath.isNotEmpty) return explicitPath;

    final candidates = firebaseDsymUploadSymbolsCandidatePaths(
      googleServiceInfoPath: config.googleServiceInfoPath,
      dsymPath: config.dsymPath,
      currentDirectory: Directory.current.path,
      home: Platform.environment['HOME'],
    );
    for (final candidate in candidates) {
      if (await File(candidate).exists()) return candidate;
    }

    final derivedDataCandidate = await _findFirebaseUploadSymbolsInDerivedData(
      Platform.environment['HOME'],
    );
    if (derivedDataCandidate != null) return derivedDataCandidate;

    return _installBundledUploadSymbols();
  }

  Future<FirebaseDsymUploadResult> upload(
    FirebaseDsymUploadConfig config, {
    FirebaseDsymUploadProgressCallback? onProgress,
  }) async {
    onProgress?.call(FirebaseDsymUploadStage.preparing);
    final uploadSymbolsPath = await resolveUploadSymbolsPath(config);
    final normalized = FirebaseDsymUploadConfig(
      uploadSymbolsPath: uploadSymbolsPath,
      googleServiceInfoPath: _expandHome(config.googleServiceInfoPath.trim()),
      appId: config.appId.trim(),
      platform: config.platform,
      dsymPath: _expandHome(config.dsymPath.trim()),
      debug: config.debug,
      timeoutSeconds: config.timeoutSeconds,
    );

    onProgress?.call(FirebaseDsymUploadStage.validating);
    await _validateFirebaseDsymUploadConfig(normalized);
    final uploadArguments = buildFirebaseDsymUploadArguments(normalized);
    final runDirectly = await _shouldRunFirebaseUploadSymbolsDirectly(
      normalized.uploadSymbolsPath,
    );
    final executable = runDirectly ? normalized.uploadSymbolsPath : '/bin/bash';
    final arguments = runDirectly
        ? uploadArguments
        : [normalized.uploadSymbolsPath, ...uploadArguments];
    final commandPreview = formatFirebaseDsymUploadCommandPreview(
      normalized,
      runDirectly: runDirectly,
    );

    onProgress?.call(FirebaseDsymUploadStage.uploading);
    final result = await _processRunner(executable, arguments).timeout(
      Duration(seconds: normalized.timeoutSeconds.clamp(30, 3600)),
      onTimeout: () {
        throw TimeoutException(
          'Firebase dSYM 上传超时。请确认网络可以访问 Crashlytics，或稍后重试。',
        );
      },
    );
    final uploadResult = FirebaseDsymUploadResult(
      config: normalized,
      commandPreview: commandPreview,
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
      exitCode: result.exitCode,
      completedAt: DateTime.now(),
    );
    if (!uploadResult.succeeded) {
      throw FirebaseDsymUploadException('Firebase dSYM 上传失败', uploadResult);
    }
    return uploadResult;
  }

  Future<String> _installBundledUploadSymbols() async {
    final data = await _assetLoader(firebaseDsymUploadSymbolsAssetPath);
    final directory = Directory(
      path.join(_supportDirectoryPathProvider(), 'FirebaseCrashlytics'),
    );
    await directory.create(recursive: true);

    final outputFile = File(path.join(directory.path, 'upload-symbols'));
    await outputFile.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    final chmodResult = await Process.run('chmod', ['755', outputFile.path]);
    if (chmodResult.exitCode != 0) {
      throw ProcessException(
        'chmod',
        ['755', outputFile.path],
        chmodResult.stderr,
        chmodResult.exitCode,
      );
    }
    return outputFile.path;
  }
}

Future<bool> _shouldRunFirebaseUploadSymbolsDirectly(String filePath) async {
  final file = File(filePath);
  final length = await file.length();
  if (length < 4) return false;

  final handle = await file.open();
  try {
    final bytes = await handle.read(4);
    return _isMachOMagic(bytes);
  } finally {
    await handle.close();
  }
}

bool _isMachOMagic(List<int> bytes) {
  if (bytes.length < 4) return false;
  final magic =
      (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
  return switch (magic) {
    0xcafebabe ||
    0xbebafeca ||
    0xfeedface ||
    0xcefaedfe ||
    0xfeedfacf ||
    0xcffaedfe => true,
    _ => false,
  };
}

Future<void> _validateFirebaseDsymUploadConfig(
  FirebaseDsymUploadConfig config,
) async {
  if (config.uploadSymbolsPath.trim().isEmpty) {
    throw const FormatException('upload-symbols 路径不能为空');
  }
  if (!await File(config.uploadSymbolsPath).exists()) {
    throw FileSystemException('upload-symbols 脚本不存在', config.uploadSymbolsPath);
  }
  buildFirebaseDsymUploadArguments(config);

  final plistPath = config.googleServiceInfoPath.trim();
  if (plistPath.isNotEmpty && !await File(plistPath).exists()) {
    throw FileSystemException('GoogleService-Info.plist 不存在', plistPath);
  }

  final dsymPath = config.dsymPath.trim();
  if (dsymPath.isEmpty) {
    throw const FormatException('dSYM 路径不能为空');
  }
  final dsymFile = File(dsymPath);
  final dsymDirectory = Directory(dsymPath);
  if (!await dsymFile.exists() && !await dsymDirectory.exists()) {
    throw FileSystemException('dSYM 路径不存在', dsymPath);
  }
}

List<String> buildFirebaseDsymUploadArguments(FirebaseDsymUploadConfig config) {
  final appId = config.appId.trim();
  final plistPath = config.googleServiceInfoPath.trim();
  final dsymPath = config.dsymPath.trim();
  if (appId.isEmpty && plistPath.isEmpty) {
    throw const FormatException(
      'Firebase App ID 和 GoogleService-Info.plist 至少需要填写一个',
    );
  }
  if (dsymPath.isEmpty) {
    throw const FormatException('dSYM 路径不能为空');
  }

  final args = <String>[
    if (appId.isNotEmpty) ...['-ai', appId] else ...['-gsp', plistPath],
    '-p',
    firebaseDsymPlatformValue(config.platform),
  ];
  if (config.debug) {
    args.add('-d');
  }
  args.add('--');
  args.add(dsymPath);
  return args;
}

String firebaseDsymPlatformValue(FirebaseDsymPlatform platform) {
  return switch (platform) {
    FirebaseDsymPlatform.ios => 'ios',
    FirebaseDsymPlatform.macos => 'mac',
    FirebaseDsymPlatform.tvos => 'tvos',
  };
}

String formatFirebaseDsymUploadCommandPreview(
  FirebaseDsymUploadConfig config, {
  bool runDirectly = false,
}) {
  final uploadSymbolsPath = config.uploadSymbolsPath.trim();
  final displayUploadSymbols = uploadSymbolsPath.isEmpty
      ? '<自动查找或内置 upload-symbols>'
      : _shellQuote(uploadSymbolsPath);
  return [
    if (runDirectly || uploadSymbolsPath.isEmpty)
      displayUploadSymbols
    else ...[
      '/bin/bash',
      displayUploadSymbols,
    ],
    for (final arg in buildFirebaseDsymUploadArguments(config))
      _shellQuote(arg),
  ].join(' ');
}

String formatFirebaseDsymUploadRequestParameters(
  FirebaseDsymUploadConfig config, {
  String? commandPreviewOverride,
}) {
  final authMode = config.appId.trim().isNotEmpty
      ? 'Firebase App ID'
      : 'GoogleService-Info.plist';
  return [
    '认证方式: $authMode',
    if (config.appId.trim().isNotEmpty)
      'Firebase App ID: ${config.appId.trim()}',
    if (config.googleServiceInfoPath.trim().isNotEmpty)
      'GoogleService-Info.plist: ${config.googleServiceInfoPath.trim()}',
    '平台: ${firebaseDsymPlatformValue(config.platform)}',
    'upload-symbols: ${config.uploadSymbolsPath.trim().isEmpty ? '自动查找 / 使用内置工具' : config.uploadSymbolsPath.trim()}',
    'dSYM 路径: ${config.dsymPath.trim()}',
    'Debug 日志: ${config.debug ? '开启' : '关闭'}',
    '',
    '命令:',
    commandPreviewOverride ?? formatFirebaseDsymUploadCommandPreview(config),
  ].join('\n');
}

String formatFirebaseDsymUploadSummary(FirebaseDsymUploadResult result) {
  return [
    '状态: ${result.succeeded ? '成功' : '失败(${result.exitCode})'}',
    '完成时间: ${result.completedAt.toIso8601String()}',
    '',
    '请求参数:',
    formatFirebaseDsymUploadRequestParameters(
      result.config,
      commandPreviewOverride: result.commandPreview,
    ),
    if (result.stdout.trim().isNotEmpty) ...[
      '',
      'stdout:',
      result.stdout.trimRight(),
    ],
    if (result.stderr.trim().isNotEmpty) ...[
      '',
      'stderr:',
      result.stderr.trimRight(),
    ],
  ].join('\n');
}

Future<String?> _findFirebaseUploadSymbolsInDerivedData(String? home) async {
  if (home?.trim().isEmpty != false) return null;
  final derivedData = Directory(
    path.join(
      _expandHome(home!.trim()),
      'Library',
      'Developer',
      'Xcode',
      'DerivedData',
    ),
  );
  if (!await derivedData.exists()) return null;

  await for (final entity in derivedData.list(followLinks: false)) {
    if (entity is! Directory) continue;
    final candidate = path.join(
      entity.path,
      'SourcePackages',
      'checkouts',
      'firebase-ios-sdk',
      'Crashlytics',
      'upload-symbols',
    );
    if (await File(candidate).exists()) return candidate;
  }
  return null;
}

List<String> firebaseDsymUploadSymbolsCandidatePaths({
  required String googleServiceInfoPath,
  required String dsymPath,
  String? currentDirectory,
  String? home,
}) {
  final roots = <String>{};

  void addAncestorRoots(String rawPath, {required bool pathIsFile}) {
    final expandedPath = _expandHome(rawPath.trim());
    if (expandedPath.isEmpty) return;
    var cursor = pathIsFile ? path.dirname(expandedPath) : expandedPath;
    for (var depth = 0; depth < 8; depth++) {
      roots.add(cursor);
      final parent = path.dirname(cursor);
      if (parent == cursor) break;
      cursor = parent;
    }
  }

  addAncestorRoots(googleServiceInfoPath, pathIsFile: true);
  if (dsymPath.trim().isNotEmpty) {
    addAncestorRoots(
      path.dirname(_expandHome(dsymPath.trim())),
      pathIsFile: false,
    );
  }
  if (currentDirectory?.trim().isNotEmpty == true) {
    addAncestorRoots(currentDirectory!, pathIsFile: false);
  }
  if (home?.trim().isNotEmpty == true) {
    final expandedHome = _expandHome(home!.trim());
    roots.add(path.join(expandedHome, 'Library', 'Developer', 'Xcode'));
  }

  final candidates = <String>{};
  for (final root in roots) {
    candidates.add(
      path.join(root, 'Pods', 'FirebaseCrashlytics', 'upload-symbols'),
    );
    candidates.add(
      path.join(root, 'ios', 'Pods', 'FirebaseCrashlytics', 'upload-symbols'),
    );
    candidates.add(
      path.join(root, 'macos', 'Pods', 'FirebaseCrashlytics', 'upload-symbols'),
    );
    candidates.add(
      path.join(
        root,
        'SourcePackages',
        'checkouts',
        'firebase-ios-sdk',
        'Crashlytics',
        'upload-symbols',
      ),
    );
    candidates.add(
      path.join(
        root,
        '.build',
        'checkouts',
        'firebase-ios-sdk',
        'Crashlytics',
        'upload-symbols',
      ),
    );
  }

  return candidates.toList(growable: false);
}

String _shellQuote(String value) {
  if (value.isEmpty) return "''";
  return "'${value.replaceAll("'", r"'\''")}'";
}
