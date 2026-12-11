part of '../main.dart';

class FlutterIpaAnalysisService {
  Future<FlutterIpaAnalysisResult> analyzeAndArchive({
    required String ipaPath,
    required String outputDirectory,
    required String manuallySelectedVersion,
    FlutterIpaReFlutterOptions? reFlutterOptions,
    void Function(String line)? onReFlutterLog,
  }) async {
    final resolvedIpaPath = _expandHome(ipaPath.trim());
    final resolvedOutputDirectory = _expandHome(outputDirectory.trim());
    if (resolvedIpaPath.isEmpty) {
      throw const FormatException('IPA 文件不能为空');
    }
    if (!resolvedIpaPath.toLowerCase().endsWith('.ipa')) {
      throw const FormatException('请选择 .ipa 文件');
    }
    if (resolvedOutputDirectory.isEmpty) {
      throw const FormatException('输出目录不能为空');
    }

    final ipaFile = File(resolvedIpaPath);
    if (!await ipaFile.exists()) {
      throw FileSystemException('IPA 文件不存在', resolvedIpaPath);
    }

    final ipaBytes = await ipaFile.readAsBytes();
    late final archive.Archive zip;
    try {
      zip = archive.ZipDecoder().decodeBytes(ipaBytes);
    } on Object catch (error) {
      throw FormatException('IPA 解压失败：$error');
    }

    final appFramework = _findAppFramework(zip);
    if (appFramework == null || !appFramework.isFile) {
      throw const FormatException(
        '未在 IPA 中找到 Payload/*.app/Frameworks/App.framework/App',
      );
    }
    final appFrameworkBytes = Uint8List.fromList(appFramework.content);
    final detectedVersions = detectFlutterVersionsFromBinary(appFrameworkBytes);
    final selectedFlutterVersion = resolveFlutterIpaVersion(
      manuallySelectedVersion: manuallySelectedVersion,
      detectedVersions: detectedVersions,
    );

    final outputRoot = Directory(resolvedOutputDirectory);
    await outputRoot.create(recursive: true);
    final archiveDirectory = await _createArchiveDirectory(
      outputRoot,
      _fileNameWithoutExtension(ipaFile.path),
    );
    final sourceBaseName = _fileNameWithoutExtension(ipaFile.path);
    final archivedIpa = File(
      '${archiveDirectory.path}/${_fileName(ipaFile.path)}',
    );
    await ipaFile.copy(archivedIpa.path);

    // 可选:编排外部 reFlutter CLI 做引擎替换,产出可重签 patch ipa。
    String? patchIpaPath;
    String? patchLogPath;
    String? snapshotHash;
    if (reFlutterOptions != null) {
      final patch = await _runReFlutter(
        options: reFlutterOptions,
        archiveDirectory: archiveDirectory,
        sourceBaseName: sourceBaseName,
        onLine: onReFlutterLog,
      );
      patchIpaPath = patch.ipaPath;
      patchLogPath = patch.logPath;
      snapshotHash = patch.snapshotHash;
    }

    final report = File('${archiveDirectory.path}/analysis.json');
    await report.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'sourceIpaPath': resolvedIpaPath,
        'archivedIpaPath': archivedIpa.path,
        'appFrameworkPath': appFramework.name,
        'appFrameworkBytes': appFrameworkBytes.length,
        'detectedFlutterVersions': detectedVersions,
        'manuallySelectedFlutterVersion': manuallySelectedVersion.trim(),
        'selectedFlutterVersion': selectedFlutterVersion,
        'analysisType': 'static_version_inspection',
        'ipaModified': patchIpaPath != null,
        if (patchIpaPath != null)
          'reFlutter': {
            'patchedIpaPath': patchIpaPath,
            'logPath': patchLogPath,
            'snapshotHash': snapshotHash,
          },
      }),
      flush: true,
    );

    return FlutterIpaAnalysisResult(
      sourceIpaPath: resolvedIpaPath,
      archiveDirectory: archiveDirectory.path,
      archivedIpaPath: archivedIpa.path,
      reportPath: report.path,
      appFrameworkPath: appFramework.name,
      appFrameworkBytes: appFrameworkBytes.length,
      detectedFlutterVersions: detectedVersions,
      selectedFlutterVersion: selectedFlutterVersion,
      reFlutterPatchIpaPath: patchIpaPath,
      reFlutterLogPath: patchLogPath,
      reFlutterSnapshotHash: snapshotHash,
    );
  }

  archive.ArchiveFile? _findAppFramework(archive.Archive zip) {
    for (final file in zip.files) {
      final name = file.name;
      if (name.startsWith('Payload/') &&
          name.endsWith('.app/Frameworks/App.framework/App')) {
        return file;
      }
    }
    return null;
  }

  Future<Directory> _createArchiveDirectory(
    Directory outputRoot,
    String sourceName,
  ) async {
    final safeName = sourceName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final baseName = safeName.isEmpty ? 'ipa' : safeName;
    final basePath =
        '${outputRoot.path}/${baseName}_analysis_'
        '${_formatTimestamp(DateTime.now())}';
    for (var suffix = 1; ; suffix++) {
      final candidate = Directory(
        suffix == 1 ? basePath : '${basePath}_$suffix',
      );
      if (await candidate.exists()) continue;
      await candidate.create(recursive: true);
      return candidate;
    }
  }

  String _fileName(String value) {
    return value.replaceAll('\\', '/').split('/').last;
  }

  String _fileNameWithoutExtension(String value) {
    final fileName = _fileName(value);
    if (!fileName.toLowerCase().endsWith('.ipa')) return fileName;
    return fileName.substring(0, fileName.length - 4);
  }

  /// 在独立工作目录中调用外部 reFlutter 做引擎替换。
  ///
  /// reFlutter(Impact-I) 以固定名在当前目录解包/下载/重打包,因此必须在隔离的
  /// scratch 目录中运行,结束后整体清理,避免污染与多路并发冲突。
  Future<({String ipaPath, String logPath, String? snapshotHash})>
      _runReFlutter({
    required FlutterIpaReFlutterOptions options,
    required Directory archiveDirectory,
    required String sourceBaseName,
    required void Function(String line)? onLine,
  }) async {
    final resolvedIpa = _expandHome(options.ipaPath.trim());
    final ipaFile = File(resolvedIpa);
    if (!await ipaFile.exists()) {
      throw FileSystemException('reFlutter 输入 IPA 不存在', resolvedIpa);
    }

    final executable = options.executable.trim().isNotEmpty
        ? options.executable.trim()
        : defaultReFlutterExecutable();

    final scratchDir = Directory('${archiveDirectory.path}/reflutter_work');
    if (await scratchDir.exists()) {
      await scratchDir.delete(recursive: true);
    }
    await scratchDir.create(recursive: true);

    final logFile = File('${archiveDirectory.path}/reflutter.log');
    final logSink = logFile.openWrite();
    final logBuffer = StringBuffer();
    void emit(String line) {
      logBuffer.writeln(line);
      logSink.writeln(line);
      onLine?.call(line);
    }

    // reFlutter 需要网络下载匹配引擎,依赖 PATH/代理等,故继承宿主环境。
    final environment = Map<String, String>.of(Platform.environment)
      ..['PYTHONUNBUFFERED'] = '1';

    emit('> $executable -p -n "$resolvedIpa"');
    final process = await Process.start(
      executable,
      ['-p', '-n', resolvedIpa],
      workingDirectory: scratchDir.path,
      environment: environment,
    );

    Future<void> forward(Stream<String> stream) async {
      await for (final line in stream) {
        emit(line);
      }
    }

    final stdoutForward =
        forward(
          process.stdout.transform(const Utf8Decoder()).transform(
            const LineSplitter(),
          ),
        );
    final stderrForward =
        forward(
          process.stderr.transform(const Utf8Decoder()).transform(
            const LineSplitter(),
          ),
        );

    // null 视为不限时,但避免无限挂起给个较大默认。
    final timeout = options.timeout ?? const Duration(minutes: 20);
    var exitCode = 0;
    try {
      exitCode = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      process.kill();
      emit('错误: reFlutter 运行超时,进程已终止');
      await stdoutForward;
      await stderrForward;
      await logSink.close();
      try {
        await scratchDir.delete(recursive: true);
      } on Object catch (_) {}
      throw const FormatException('reFlutter 运行超时');
    }
    await stdoutForward;
    await stderrForward;
    await logSink.flush();
    await logSink.close();

    final patchedSource = File('${scratchDir.path}/release.RE.ipa');
    final hasPatch = await patchedSource.exists();
    if (!hasPatch) {
      try {
        await scratchDir.delete(recursive: true);
      } on Object catch (_) {}
      final allLines = const LineSplitter()
          .convert(logBuffer.toString())
          .toList();
      final tail = allLines.length > 30
          ? allLines.skip(allLines.length - 30).join('\n')
          : allLines.join('\n');
      final logText = logBuffer.toString();
      // reFlutter 自己判定引擎不在支持列表时,`-b` 同样无解(它也要按 csv 匹配
      // hash 到 commit),提示应区分,避免误导去构建引擎。
      final unsupported = RegExp(
        'not supported',
        caseSensitive: false,
      ).hasMatch(logText);
      throw FormatException(
        'reFlutter 未生成 patch ipa(release.RE.ipa)。\n'
        '退出码: $exitCode\n'
        '${unsupported ? '原因: 该 App 的 Dart snapshot 引擎不在 reFlutter 支持列表'
            '(通常引擎版本过新),无法用预编译引擎 patch,`-b` 也无法构建。'
            '可等待上游补发或改用静态分析。'
            : '可能原因: 缺少匹配该 App snapshot 的预编译引擎(下载失败),'
                '或需要先构建引擎(-b)。'}\n'
        '日志文件: ${logFile.path}\n'
        '日志尾部:\n$tail',
      );
    }

    final destination = File(
      '${archiveDirectory.path}/${sourceBaseName}_reflutter.ipa',
    );
    if (await destination.exists()) {
      await destination.delete();
    }
    // 先移走产物再清理 scratch,避免 release.RE.ipa 被一并删除。
    await patchedSource.rename(destination.path);
    try {
      await scratchDir.delete(recursive: true);
    } on Object catch (_) {}

    return (
      ipaPath: destination.path,
      logPath: logFile.path,
      snapshotHash: parseReFlutterSnapshotHash(logBuffer.toString()),
    );
  }
}
