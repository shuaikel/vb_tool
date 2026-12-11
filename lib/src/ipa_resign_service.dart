part of '../main.dart';

const _codesignPath = '/usr/bin/codesign';
const _securityPath = '/usr/bin/security';
const _dittoPath = '/usr/bin/ditto';
const _plutilPath = '/usr/bin/plutil';
const _plistBuddyPath = '/usr/libexec/PlistBuddy';
const _findPath = '/usr/bin/find';
const _filePath = '/usr/bin/file';
const _opensslPath = '/usr/bin/openssl';
const _safeProcessEncoding = Utf8Codec(allowMalformed: true);

typedef IpaResignProcessRunner =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
      Encoding? stdoutEncoding,
      Encoding? stderrEncoding,
    });

/// IPA 重签服务:在临时解包副本上完成"剔除非主 target → 换 bundle id →
/// 嵌 profile → 重签内层 → 重签主程序 → 校验 → 重打包"。全程不改动源 ipa。
///
/// 对齐 ~/Desktop/iOS_resign_workflow.md §6-7:签名顺序"framework → 主程序
/// 最后",framework 不带 entitlements,校验用 `--deep --strict`。
class IpaResignService {
  IpaResignService({
    void Function(String line)? onLog,
    IpaResignProcessRunner? processRunner,
  }) : _onLog = onLog,
       _processRunner = processRunner ?? _defaultProcessRunner;

  final void Function(String line)? _onLog;
  final IpaResignProcessRunner _processRunner;
  final List<String> _logLines = [];

  static Future<ProcessResult> _defaultProcessRunner(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Encoding? stdoutEncoding,
    Encoding? stderrEncoding,
  }) {
    return Process.run(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      stdoutEncoding: stdoutEncoding,
      stderrEncoding: stderrEncoding,
    );
  }

  /// 读取钥匙串中可用于代码签名的身份(`security find-identity`)。
  Future<List<CodeSigningIdentity>> loadSigningIdentities() async {
    final args = const ['find-identity', '-v', '-p', 'codesigning'];
    final result = await _processRunner(
      _securityPath,
      args,
      stdoutEncoding: _safeProcessEncoding,
      stderrEncoding: _safeProcessEncoding,
    );
    if (result.exitCode != 0) {
      throw ProcessException(
        _securityPath,
        args,
        _combinedOutput(result),
        result.exitCode,
      );
    }
    return parseCodeSigningIdentities(result.stdout.toString());
  }

  Future<List<IpaResignTargetInfo>> inspectTargets(String ipaPath) async {
    final resolvedIpaPath = _expandHome(ipaPath.trim());
    if (resolvedIpaPath.isEmpty) {
      throw const FormatException('IPA 文件不能为空');
    }
    final ipaFile = File(resolvedIpaPath);
    if (!await ipaFile.exists()) {
      throw FileSystemException('IPA 文件不存在', resolvedIpaPath);
    }

    final bytes = await ipaFile.readAsBytes();
    late final archive.Archive zip;
    try {
      zip = archive.ZipDecoder().decodeBytes(bytes);
    } on Object catch (error) {
      throw FormatException('IPA 解压失败:$error');
    }

    final targetPaths = <String, archive.ArchiveFile>{};
    for (final file in zip.files) {
      final name = file.name.replaceAll('\\', '/');
      if (!file.isFile || !name.startsWith('Payload/')) continue;
      if (!name.endsWith('/Info.plist')) continue;
      final targetPath = name.substring(0, name.length - '/Info.plist'.length);
      if (!_isAppTargetPath(targetPath)) continue;
      targetPaths[targetPath] = file;
    }

    if (targetPaths.isEmpty) {
      throw const FormatException('Payload 中未找到可识别的 App target');
    }

    final mainTargetId = _mainTargetId(targetPaths.keys.toList(), zip);
    final targets = <IpaResignTargetInfo>[];
    for (final entry in targetPaths.entries) {
      final metadata = await _readInfoPlistMetadata(
        entry.value.readBytes() ?? entry.value.content,
      );
      targets.add(
        IpaResignTargetInfo(
          id: entry.key,
          bundlePath: _targetBundlePath(entry.key, mainTargetId),
          bundleId: metadata.bundleId,
          displayName: metadata.displayName,
          executable: metadata.executable,
          kind: _targetKind(entry.key, mainTargetId),
          isMain: entry.key == mainTargetId,
        ),
      );
    }

    targets.sort((a, b) {
      if (a.isMain != b.isMain) return a.isMain ? -1 : 1;
      return a.id.compareTo(b.id);
    });
    return targets;
  }

  Future<IpaResignCertificateBundle> loadCertificateBundle(
    String directoryPath,
  ) async {
    final resolvedDirectory = _expandHome(directoryPath.trim());
    if (resolvedDirectory.isEmpty) {
      return const IpaResignCertificateBundle(
        directoryPath: '',
        p12Path: '',
        p12Password: '',
        profiles: [],
      );
    }
    final directory = Directory(resolvedDirectory);
    if (!await directory.exists()) {
      throw FileSystemException('证书目录不存在', resolvedDirectory);
    }

    String p12Path = '';
    final profiles = <IpaProvisioningProfileInfo>[];
    String p12Password = '';
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final lower = entity.path.toLowerCase();
      if (lower.endsWith('.p12') && p12Path.isEmpty) {
        p12Path = entity.path;
        continue;
      }
      if (lower.endsWith('.mobileprovision')) {
        final profile = await _readProvisioningProfileInfo(entity);
        if (profile != null) profiles.add(profile);
        continue;
      }
      if (p12Password.isEmpty && _fileName(lower) == '说明.txt') {
        p12Password = _parseP12Password(await entity.readAsString());
      }
    }

    profiles.sort((a, b) => a.bundleId.compareTo(b.bundleId));
    return IpaResignCertificateBundle(
      directoryPath: resolvedDirectory,
      p12Path: p12Path,
      p12Password: p12Password,
      profiles: profiles,
    );
  }

  /// 主编排:一次完整重签。
  Future<IpaResignResult> resign(IpaResignConfig config) async {
    final ipaPath = _expandHome(config.ipaPath.trim());
    final outputDirectory = _expandHome(config.outputDirectory.trim());
    final identity = config.signingIdentity.trim();
    final profilePath = _expandHome(config.profilePath.trim());
    final newBundleId = config.newBundleId.trim();
    final newAppName = config.newAppName.trim();
    final certificateDirectory = _expandHome(
      config.certificateDirectory.trim(),
    );
    final excludedTargetIds = config.excludedTargetIds.toSet();

    if (ipaPath.isEmpty) {
      throw const FormatException('IPA 文件不能为空');
    }
    if (!ipaPath.toLowerCase().endsWith('.ipa')) {
      throw const FormatException('请选择 .ipa 文件');
    }
    final ipaFile = File(ipaPath);
    if (!await ipaFile.exists()) {
      throw FileSystemException('IPA 文件不存在', ipaPath);
    }
    if (identity.isEmpty) {
      throw const FormatException('签名身份不能为空(填 SHA-1 或证书常用名)');
    }
    if (outputDirectory.isEmpty) {
      throw const FormatException('输出目录不能为空');
    }

    _logLines.clear();

    final outputRoot = Directory(outputDirectory);
    await outputRoot.create(recursive: true);
    final certificateBundle = certificateDirectory.isEmpty
        ? const IpaResignCertificateBundle(
            directoryPath: '',
            p12Path: '',
            p12Password: '',
            profiles: [],
          )
        : await loadCertificateBundle(certificateDirectory);
    await _importP12IfNeeded(
      certificateBundle,
      overridePassword: config.p12Password,
    );

    final excludedTargets = <String>[];
    Directory? scratch;
    try {
      // 解包到系统临时目录,结束后整体清理,避免污染源包。
      scratch = await Directory.systemTemp.createTemp('xwtool-resign-');
      final unpacked = Directory('${scratch.path}/unpacked');
      await unpacked.create(recursive: true);
      _emit('解压 ${ipaFile.path}');
      await _runCommand([_dittoPath, '-x', '-k', ipaFile.path, unpacked.path]);

      // ---- 定位主 target -------------------------------------------------
      final payload = Directory('${unpacked.path}/Payload');
      if (!await payload.exists()) {
        throw const FormatException('IPA 中未找到 Payload 目录,可能不是标准 App Store 包');
      }
      final topApps = await _topLevelApps(payload);
      if (topApps.isEmpty) {
        throw const FormatException('Payload 中未找到 .app,无法重签');
      }
      final mainApp = await _selectMainApp(topApps);

      final targetInfos = await _inspectUnpackedTargets(payload, mainApp);
      await _stripSelectedTargets(
        unpackedRoot: unpacked,
        targetInfos: targetInfos,
        excludedTargetIds: excludedTargetIds,
        excludedTargets: excludedTargets,
      );

      // ---- 读取源包元数据 ------------------------------------------------
      final infoPlist = File('${mainApp.path}/Info.plist');
      final originalBundleId =
          (await _readPlistString(infoPlist.path, 'CFBundleIdentifier')) ?? '';
      final effectiveBundleId = newBundleId.isNotEmpty
          ? newBundleId
          : originalBundleId;
      if (effectiveBundleId.isEmpty) {
        throw const FormatException('无法读取源包 bundle id,且未填写新 bundle id');
      }
      final executable =
          (await _readPlistString(infoPlist.path, 'CFBundleExecutable')) ?? '';
      if (executable.isEmpty) {
        throw const FormatException('无法从 Info.plist 读取 CFBundleExecutable');
      }
      final mainBinary = File('${mainApp.path}/$executable');
      if (!await mainBinary.exists()) {
        throw FileSystemException('主程序二进制不存在', mainBinary.path);
      }

      if (newBundleId.isNotEmpty && newBundleId != originalBundleId) {
        _emit('修改 bundle id:$originalBundleId → $newBundleId');
        await _setPlistString(
          plistPath: infoPlist.path,
          key: 'CFBundleIdentifier',
          value: newBundleId,
        );
      }

      if (newAppName.isNotEmpty) {
        _emit('修改 App 名称:$newAppName');
        await _setPlistString(
          plistPath: infoPlist.path,
          key: 'CFBundleDisplayName',
          value: newAppName,
        );
        await _setPlistString(
          plistPath: infoPlist.path,
          key: 'CFBundleName',
          value: newAppName,
        );
      }

      // ---- 嵌入 profile + 导出 entitlements -------------------------------
      final mainProfile = await _resolveProfileForBundleId(
        bundleId: effectiveBundleId,
        certificateBundle: certificateBundle,
        fallbackProfilePath: profilePath,
      );
      final entitlements = await _embedProfileAndExportEntitlements(
        bundleDirectory: mainApp,
        profile: mainProfile,
        scratch: scratch,
        suffix: 'main',
      );
      await _ensureAppIdMatches(
        entitlements: entitlements,
        effectiveBundleId: effectiveBundleId,
      );

      final retainedTargets = await _inspectUnpackedTargets(payload, mainApp);
      final retainedNestedTargets =
          retainedTargets.where((target) => !target.isMain).toList()
            ..sort((a, b) => b.id.length.compareTo(a.id.length));
      final signedTargetRoots = <String>[];
      for (var index = 0; index < retainedNestedTargets.length; index++) {
        final target = retainedNestedTargets[index];
        final profile = await _resolveProfileForRetainedTarget(
          targetBundleId: target.bundleId,
          originalMainBundleId: originalBundleId,
          effectiveMainBundleId: effectiveBundleId,
          certificateBundle: certificateBundle,
        );
        final targetDirectory = Directory('${unpacked.path}/${target.id}');
        final targetEffectiveBundleId = profile.isWildcard
            ? target.bundleId
            : profile.bundleId;
        if (targetEffectiveBundleId != target.bundleId) {
          _emit(
            '修改 target bundle id:${target.bundleId} → $targetEffectiveBundleId',
          );
          await _setPlistString(
            plistPath: '${targetDirectory.path}/Info.plist',
            key: 'CFBundleIdentifier',
            value: targetEffectiveBundleId,
          );
        }
        final targetEntitlements = await _embedProfileAndExportEntitlements(
          bundleDirectory: targetDirectory,
          profile: profile,
          scratch: scratch,
          suffix: 'target_$index',
        );
        await _ensureAppIdMatches(
          entitlements: targetEntitlements,
          effectiveBundleId: targetEffectiveBundleId,
        );
        final targetExecutable = target.executable;
        final targetMainBinary = targetExecutable.isEmpty
            ? ''
            : '${targetDirectory.path}/$targetExecutable';
        final nestedBinaries = await _innerMachOBinaries(
          targetDirectory,
          excludedMainBinary: targetMainBinary,
          excludedBundleRoots: const [],
        );
        for (final binary in nestedBinaries) {
          await _runCommand([
            _codesignPath,
            '-f',
            '-s',
            identity,
            '--timestamp=none',
            binary,
          ]);
        }
        await _runCommand([
          _codesignPath,
          '-f',
          '-s',
          identity,
          '--timestamp=none',
          '--entitlements',
          targetEntitlements.path,
          '.',
        ], workingDirectory: targetDirectory.path);
        signedTargetRoots.add(targetDirectory.path);
      }

      // ---- 先签内层代码,主程序最后签 -------------------------------------
      final innerBinaries = await _innerMachOBinaries(
        mainApp,
        excludedMainBinary: mainBinary.path,
        excludedBundleRoots: signedTargetRoots,
      );
      for (final binary in innerBinaries) {
        await _runCommand([
          _codesignPath,
          '-f',
          '-s',
          identity,
          '--timestamp=none',
          binary,
        ]);
      }
      _emit('内层重签 ${innerBinaries.length} 个 Mach-O(不含主程序)');
      await _runCommand([
        _codesignPath,
        '-f',
        '-s',
        identity,
        '--timestamp=none',
        '--entitlements',
        entitlements.path,
        '.',
      ], workingDirectory: mainApp.path);

      // ---- 校验 ----------------------------------------------------------
      await _runCommand([
        _codesignPath,
        '--verify',
        '--deep',
        '--strict',
        mainApp.path,
      ]);
      _emit('签名校验通过(codesign --verify --deep --strict)');

      // ---- 重打包 ---------------------------------------------------------
      final dsStore = File('${payload.path}/.DS_Store');
      if (await dsStore.exists()) {
        await dsStore.delete();
      }
      final outputIpa = await _availableOutputFile(
        outputRoot,
        '${_fileNameWithoutExtension(ipaFile.path)}_resigned.ipa',
      );
      _emit('打包 ${outputIpa.path}');
      await _runCommand([
        _dittoPath,
        '-c',
        '-k',
        '--sequesterRsrc',
        '--keepParent',
        payload.path,
        outputIpa.path,
      ]);

      return IpaResignResult(
        sourceIpaPath: ipaFile.path,
        outputIpaPath: outputIpa.path,
        effectiveBundleId: effectiveBundleId,
        appName:
            await _readPlistString(infoPlist.path, 'CFBundleDisplayName') ??
            await _readPlistString(infoPlist.path, 'CFBundleName') ??
            '',
        appVersion: await _combinedVersion(infoPlist.path),
        excludedTargets: excludedTargets,
        signedBinaryCount: innerBinaries.length,
        logLines: List<String>.of(_logLines),
      );
    } finally {
      if (scratch != null) {
        try {
          await scratch.delete(recursive: true);
        } on Object {
          // 临时目录清理失败可忽略。
        }
      }
    }
  }

  /// 顶层 .app 列表(Payload 下的目录)。
  Future<List<Directory>> _topLevelApps(Directory payload) async {
    final apps = <Directory>[];
    await for (final entity in payload.list(followLinks: false)) {
      if (entity is! Directory) continue;
      if (!entity.path.toLowerCase().endsWith('.app')) continue;
      apps.add(entity);
    }
    apps.sort((a, b) => a.path.compareTo(b.path));
    return apps;
  }

  /// 多个顶层 .app 时按内容体积取最大为主。
  Future<Directory> _selectMainApp(List<Directory> topApps) async {
    if (topApps.length == 1) return topApps.first;

    final sized = <int, Directory>{};
    for (final app in topApps) {
      sized[await _directoryBytes(app)] = app;
    }
    final sizes = sized.keys.toList()..sort((a, b) => b.compareTo(a));
    return sized[sizes.first]!;
  }

  Future<List<IpaResignTargetInfo>> _inspectUnpackedTargets(
    Directory payload,
    Directory mainApp,
  ) async {
    final targets = <IpaResignTargetInfo>[];
    await for (final entity in payload.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      if (_fileName(entity.path) != 'Info.plist') continue;
      final targetDirectory = entity.parent;
      if (!_isAppTargetPath(
        _relativeTo(payload.parent, targetDirectory.path),
      )) {
        continue;
      }
      final id = _relativeTo(payload.parent, targetDirectory.path);
      final metadata = await _readFileInfoPlistMetadata(entity.path);
      targets.add(
        IpaResignTargetInfo(
          id: id,
          bundlePath: _relativeTo(mainApp, targetDirectory.path),
          bundleId: metadata.bundleId,
          displayName: metadata.displayName,
          executable: metadata.executable,
          kind: targetDirectory.path == mainApp.path
              ? 'main'
              : _targetKind(id, _relativeTo(payload.parent, mainApp.path)),
          isMain: targetDirectory.path == mainApp.path,
        ),
      );
    }
    targets.sort((a, b) {
      if (a.isMain != b.isMain) return a.isMain ? -1 : 1;
      return a.id.compareTo(b.id);
    });
    return targets;
  }

  Future<void> _stripSelectedTargets({
    required Directory unpackedRoot,
    required List<IpaResignTargetInfo> targetInfos,
    required Set<String> excludedTargetIds,
    required List<String> excludedTargets,
  }) async {
    for (final target in targetInfos) {
      if (target.isMain) continue;
      if (!excludedTargetIds.contains(target.id)) continue;
      final directory = Directory('${unpackedRoot.path}/${target.id}');
      if (!await directory.exists()) continue;
      excludedTargets.add('${target.bundlePath}(${target.bundleId})');
      await directory.delete(recursive: true);
    }
  }

  /// 预检 + 归一化 profile 的 application-identifier 与生效 bundle id 一致。
  Future<void> _ensureAppIdMatches({
    required File entitlements,
    required String effectiveBundleId,
  }) async {
    final appIdentifier =
        (await _readPlistString(entitlements.path, 'application-identifier')) ??
        '';
    if (appIdentifier.isEmpty) return; // 罕见:profile 缺 application-identifier

    final dot = appIdentifier.indexOf('.');
    final teamId = dot > 0 ? appIdentifier.substring(0, dot) : appIdentifier;
    final isWildcard = appIdentifier.contains('*');
    if (isWildcard) {
      final target = '$teamId.$effectiveBundleId';
      _emit('描述文件为通配 AppID($appIdentifier),改写为 $target');
      await _runCommand([
        _plistBuddyPath,
        '-c',
        'Set :application-identifier $target',
        entitlements.path,
      ]);
      return;
    }
    if ('$teamId.$effectiveBundleId' != appIdentifier) {
      throw FormatException(
        'profile AppID 与生效 bundle id 不匹配:\n'
        '  描述文件 application-identifier = $appIdentifier\n'
        '  当前生效 bundle id = $effectiveBundleId(team $teamId)\n'
        '请把"新 bundle id"改成 profile 对应 id(默认 davinci_dev 只匹配 '
        'com.davinci.camapp),或选择匹配该 bundle id 的描述文件。',
      );
    }
  }

  /// 主 .app 内需要单独重签的 Mach-O(排除主程序二进制,主程序最后整体签)。
  Future<List<String>> _innerMachOBinaries(
    Directory mainApp, {
    required String excludedMainBinary,
    required List<String> excludedBundleRoots,
  }) async {
    final result = await _runCommand([
      _findPath,
      mainApp.path,
      '-type',
      'f',
      '-not',
      '-path',
      '*/_CodeSignature/*',
      '-exec',
      _filePath,
      '{}',
      '+',
    ]);
    final binaries = <String>[];
    for (final line in const LineSplitter().convert(result)) {
      final separator = line.indexOf(': ');
      if (separator <= 0) continue;
      final path = line.substring(0, separator);
      if (excludedBundleRoots.any((root) => _isPathInside(path, root))) {
        continue;
      }
      final kind = line.substring(separator + 2);
      if (!kind.contains('Mach-O')) continue;
      if (path == excludedMainBinary) continue;
      binaries.add(path);
    }
    binaries.sort();
    return binaries;
  }

  Future<String> _combinedVersion(String plistPath) async {
    final short = await _readPlistString(
      plistPath,
      'CFBundleShortVersionString',
    );
    final build = await _readPlistString(plistPath, 'CFBundleVersion');
    if (short == null && build == null) return '';
    if (short == null) return build!;
    return build == null ? short : '$short ($build)';
  }

  /// 读取 plist 单值;命令失败或键不存在返回 null(静默,不作为失败处理)。
  Future<String?> _readPlistString(String plistPath, String key) async {
    try {
      final result = await _processRunner(
        _plutilPath,
        ['-extract', key, 'raw', '-o', '-', plistPath],
        stdoutEncoding: _safeProcessEncoding,
        stderrEncoding: _safeProcessEncoding,
      );
      if (result.exitCode != 0) {
        return await _readPlistStringFromXmlFile(plistPath, key);
      }
      final value = result.stdout.toString().trim();
      if (value.isEmpty) {
        return await _readPlistStringFromXmlFile(plistPath, key);
      }
      return value;
    } on Object {
      return _readPlistStringFromXmlFile(plistPath, key);
    }
  }

  Future<String?> _readPlistStringFromXmlFile(
    String plistPath,
    String key,
  ) async {
    try {
      final bytes = await File(plistPath).readAsBytes();
      final text = _safeProcessEncoding.decode(bytes).trimLeft();
      if (!text.startsWith('<?xml') && !text.startsWith('<plist')) return null;
      return _readPlistStringFromXmlText(text, key);
    } on Object {
      return null;
    }
  }

  String? _readPlistStringFromXmlText(String text, String key) {
    try {
      final document = xml.XmlDocument.parse(text);
      final keyParts = key.split('.');
      xml.XmlElement? currentDict;
      for (final dict in document.findAllElements('dict')) {
        currentDict = dict;
        break;
      }
      if (currentDict == null) return null;
      xml.XmlElement? currentValue;
      for (final part in keyParts) {
        currentValue = _plistValueForKey(currentDict!, part);
        if (currentValue == null) return null;
        if (part != keyParts.last) {
          currentDict = currentValue.name.local == 'dict' ? currentValue : null;
          if (currentDict == null) return null;
        }
      }
      if (currentValue == null) return null;
      if (currentValue.name.local == 'array') {
        for (final item in currentValue.children.whereType<xml.XmlElement>()) {
          final value = item.innerText.trim();
          return value.isEmpty ? null : value;
        }
        return null;
      }
      final value = currentValue.innerText.trim();
      return value.isEmpty ? null : value;
    } on Object {
      return null;
    }
  }

  xml.XmlElement? _plistValueForKey(xml.XmlElement dict, String key) {
    String? currentKey;
    for (final child in dict.children.whereType<xml.XmlElement>()) {
      if (child.name.local == 'key') {
        currentKey = child.innerText.trim();
        continue;
      }
      if (currentKey == key) return child;
      currentKey = null;
    }
    return null;
  }

  Future<_IpaInfoPlistMetadata> _readFileInfoPlistMetadata(
    String plistPath,
  ) async {
    final displayName =
        await _readPlistString(plistPath, 'CFBundleDisplayName') ??
        await _readPlistString(plistPath, 'CFBundleName') ??
        '';
    return _IpaInfoPlistMetadata(
      displayName: displayName,
      bundleId: await _readPlistString(plistPath, 'CFBundleIdentifier') ?? '',
      executable: await _readPlistString(plistPath, 'CFBundleExecutable') ?? '',
    );
  }

  Future<_IpaInfoPlistMetadata> _readInfoPlistMetadata(Uint8List bytes) async {
    final text = _safeProcessEncoding.decode(bytes).trimLeft();
    if (text.startsWith('<?xml') || text.startsWith('<plist')) {
      return _IpaInfoPlistMetadata(
        displayName:
            _readPlistStringFromXmlText(text, 'CFBundleDisplayName') ??
            _readPlistStringFromXmlText(text, 'CFBundleName') ??
            '',
        bundleId: _readPlistStringFromXmlText(text, 'CFBundleIdentifier') ?? '',
        executable:
            _readPlistStringFromXmlText(text, 'CFBundleExecutable') ?? '',
      );
    }

    final tempDir = await Directory.systemTemp.createTemp(
      'xwtool-resign-plist-',
    );
    try {
      final plist = File('${tempDir.path}/Info.plist');
      await plist.writeAsBytes(bytes, flush: true);
      return _readFileInfoPlistMetadata(plist.path);
    } finally {
      await tempDir.delete(recursive: true).catchError((_) => tempDir);
    }
  }

  Future<IpaProvisioningProfileInfo?> _readProvisioningProfileInfo(
    File profileFile,
  ) async {
    final tempDir = await Directory.systemTemp.createTemp(
      'xwtool-resign-profile-',
    );
    try {
      final plist = File('${tempDir.path}/profile.plist');
      await _decodeProvisioningProfile(profileFile.path, plist.path);
      final appIdentifier =
          await _readPlistString(
            plist.path,
            'Entitlements.application-identifier',
          ) ??
          '';
      if (appIdentifier.isEmpty) return null;
      final dot = appIdentifier.indexOf('.');
      final teamId = dot > 0 ? appIdentifier.substring(0, dot) : '';
      final bundleId = dot > 0
          ? appIdentifier.substring(dot + 1)
          : appIdentifier;
      return IpaProvisioningProfileInfo(
        path: profileFile.path,
        name:
            await _readPlistString(plist.path, 'Name') ??
            _fileName(profileFile.path),
        applicationIdentifier: appIdentifier,
        teamId: teamId,
        bundleId: bundleId,
        isWildcard: bundleId.contains('*'),
      );
    } on Object {
      return null;
    } finally {
      await tempDir.delete(recursive: true).catchError((_) => tempDir);
    }
  }

  Future<IpaProvisioningProfileInfo> _resolveProfileForBundleId({
    required String bundleId,
    required IpaResignCertificateBundle certificateBundle,
    required String fallbackProfilePath,
  }) async {
    final profile = certificateBundle.profileForBundleId(bundleId);
    if (profile != null) return profile;

    final resolvedFallback = _expandHome(fallbackProfilePath.trim());
    if (resolvedFallback.isNotEmpty) {
      final fallbackFile = File(resolvedFallback);
      if (!resolvedFallback.toLowerCase().endsWith('.mobileprovision')) {
        throw const FormatException('请选择 .mobileprovision 描述文件');
      }
      if (!await fallbackFile.exists()) {
        throw FileSystemException('描述文件不存在', resolvedFallback);
      }
      return await _readProvisioningProfileInfo(fallbackFile) ??
          IpaProvisioningProfileInfo(
            path: fallbackFile.path,
            name: _fileName(fallbackFile.path),
            applicationIdentifier: '',
            teamId: '',
            bundleId: bundleId,
            isWildcard: false,
          );
    }

    throw FormatException(
      '证书目录中未找到匹配 $bundleId 的 mobileprovision。'
      '请勾选剔除该 target,或把对应描述文件放入证书目录。',
    );
  }

  Future<IpaProvisioningProfileInfo> _resolveProfileForRetainedTarget({
    required String targetBundleId,
    required String originalMainBundleId,
    required String effectiveMainBundleId,
    required IpaResignCertificateBundle certificateBundle,
  }) async {
    final profile = certificateBundle.profileForRetainedTarget(
      targetBundleId: targetBundleId,
      originalMainBundleId: originalMainBundleId,
      effectiveMainBundleId: effectiveMainBundleId,
    );
    if (profile != null) return profile;
    throw FormatException(
      '证书目录中未找到匹配 $targetBundleId 的 mobileprovision。'
      '如果主 bundle id 已改为 $effectiveMainBundleId,也会尝试匹配对应的新子 target profile。'
      '请勾选剔除该 target,或把对应描述文件放入证书目录。',
    );
  }

  Future<File> _embedProfileAndExportEntitlements({
    required Directory bundleDirectory,
    required IpaProvisioningProfileInfo profile,
    required Directory scratch,
    required String suffix,
  }) async {
    _emit('嵌入描述文件 ${profile.path} → ${_fileName(bundleDirectory.path)}');
    await File(
      profile.path,
    ).copy('${bundleDirectory.path}/embedded.mobileprovision');
    final profilePlist = File('${scratch.path}/profile_$suffix.plist');
    await _decodeProvisioningProfile(profile.path, profilePlist.path);
    final entitlements = File('${scratch.path}/entitlements_$suffix.plist');
    final entitlementsXml = await _runCommand([
      _plistBuddyPath,
      '-x',
      '-c',
      'Print :Entitlements',
      profilePlist.path,
    ]);
    await entitlements.writeAsString(entitlementsXml, flush: true);
    return entitlements;
  }

  Future<void> _decodeProvisioningProfile(
    String profilePath,
    String outputPath,
  ) async {
    final securityResult = await _processRunner(
      _securityPath,
      ['cms', '-D', '-i', profilePath, '-o', outputPath],
      stdoutEncoding: _safeProcessEncoding,
      stderrEncoding: _safeProcessEncoding,
    );
    if (securityResult.exitCode == 0) return;

    final opensslResult = await _processRunner(
      _opensslPath,
      ['smime', '-inform', 'der', '-verify', '-noverify', '-in', profilePath],
      stdoutEncoding: _safeProcessEncoding,
      stderrEncoding: _safeProcessEncoding,
    );
    if (opensslResult.exitCode != 0) {
      throw ProcessException(
        _securityPath,
        ['cms', '-D', '-i', profilePath],
        _combinedOutput(securityResult),
        securityResult.exitCode,
      );
    }
    await File(
      outputPath,
    ).writeAsString(opensslResult.stdout.toString(), flush: true);
  }

  Future<void> _importP12IfNeeded(
    IpaResignCertificateBundle certificateBundle, {
    required String overridePassword,
  }) async {
    if (certificateBundle.p12Path.isEmpty) return;
    final password = overridePassword.trim().isNotEmpty
        ? overridePassword.trim()
        : certificateBundle.p12Password;
    final args = ['import', certificateBundle.p12Path, '-P', password, '-A'];
    final result = await _processRunner(
      _securityPath,
      args,
      stdoutEncoding: _safeProcessEncoding,
      stderrEncoding: _safeProcessEncoding,
    );
    if (result.exitCode == 0) {
      _emit('已从证书目录导入 p12:${certificateBundle.p12Path}');
      return;
    }
    final output = _combinedOutput(result);
    if (output.toLowerCase().contains('already exists') ||
        output.contains('已存在')) {
      _emit('p12 已在钥匙串中:${certificateBundle.p12Path}');
      return;
    }
    throw ProcessException(_securityPath, args, output, result.exitCode);
  }

  String _parseP12Password(String text) {
    final match = RegExp(
      r'P12\s*证书密码\s*[:：]\s*(\S+)',
      caseSensitive: false,
    ).firstMatch(text);
    return match?.group(1)?.trim() ?? '';
  }

  /// 打包产物自动避开同名文件,`name`、`name_2` 依次递增。
  Future<File> _availableOutputFile(Directory output, String fileName) async {
    var candidate = File('${output.path}/$fileName');
    if (!await candidate.exists()) return candidate;

    final dot = fileName.toLowerCase().endsWith('.ipa')
        ? fileName.length - 4
        : fileName.length;
    final base = fileName.substring(0, dot);
    final extension = fileName.substring(dot);
    for (var index = 2; ; index++) {
      candidate = File('${output.path}/${base}_$index$extension');
      if (!await candidate.exists()) return candidate;
    }
  }

  /// 递归累计目录内文件字节数(仅用于多个顶层 .app 时比大小)。
  Future<int> _directoryBytes(Directory dir) async {
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      total += await entity.length();
    }
    return total;
  }

  String _fileName(String value) {
    return value.replaceAll('\\', '/').split('/').last;
  }

  String _fileNameWithoutExtension(String value) {
    final fileName = _fileName(value);
    if (!fileName.toLowerCase().endsWith('.ipa')) return fileName;
    return fileName.substring(0, fileName.length - 4);
  }

  String _relativeTo(Directory base, String absolutePath) {
    final prefix = base.path.endsWith('/') ? base.path : '${base.path}/';
    if (absolutePath.startsWith(prefix)) {
      return absolutePath.substring(prefix.length);
    }
    return absolutePath;
  }

  bool _isPathInside(String filePath, String directoryPath) {
    final prefix = directoryPath.endsWith('/')
        ? directoryPath
        : '$directoryPath/';
    return filePath == directoryPath || filePath.startsWith(prefix);
  }

  bool _isAppTargetPath(String value) {
    final normalized = value.replaceAll('\\', '/');
    final name = _fileName(normalized).toLowerCase();
    if (!name.endsWith('.app') && !name.endsWith('.appex')) return false;
    return normalized.startsWith('Payload/');
  }

  String _mainTargetId(List<String> targetIds, archive.Archive zip) {
    final topLevelApps = targetIds.where(_isTopLevelAppTarget).toList()..sort();
    if (topLevelApps.isEmpty) {
      final sorted = targetIds.toList()..sort();
      return sorted.first;
    }
    if (topLevelApps.length == 1) return topLevelApps.first;

    final sizes = <String, int>{};
    for (final targetId in topLevelApps) {
      sizes[targetId] = 0;
    }
    for (final file in zip.files) {
      final name = file.name.replaceAll('\\', '/');
      for (final targetId in topLevelApps) {
        if (name.startsWith('$targetId/')) {
          sizes[targetId] = (sizes[targetId] ?? 0) + file.size;
        }
      }
    }
    topLevelApps.sort((a, b) {
      final bySize = (sizes[b] ?? 0).compareTo(sizes[a] ?? 0);
      return bySize == 0 ? a.compareTo(b) : bySize;
    });
    return topLevelApps.first;
  }

  bool _isTopLevelAppTarget(String targetId) {
    final parts = targetId.split('/');
    return parts.length == 2 &&
        parts.first == 'Payload' &&
        parts.last.toLowerCase().endsWith('.app');
  }

  String _targetBundlePath(String targetId, String mainTargetId) {
    if (targetId == mainTargetId) return _fileName(targetId);
    final prefix = '$mainTargetId/';
    if (targetId.startsWith(prefix)) return targetId.substring(prefix.length);
    return targetId;
  }

  String _targetKind(String targetId, String mainTargetId) {
    if (targetId == mainTargetId) return 'main';
    final lower = targetId.toLowerCase();
    if (lower.endsWith('.appex')) return 'extension';
    if (lower.contains('/watch/')) return 'watch';
    if (lower.contains('/appclips/')) return 'appClip';
    if (lower.endsWith('.app')) return 'app';
    return 'target';
  }

  Future<void> _setPlistString({
    required String plistPath,
    required String key,
    required String value,
  }) async {
    final replace = await _runCommandResult([
      _plutilPath,
      '-replace',
      key,
      '-string',
      value,
      plistPath,
    ]);
    if (replace.exitCode == 0) return;
    await _runCommand([
      _plutilPath,
      '-insert',
      key,
      '-string',
      value,
      plistPath,
    ]);
  }

  Future<String> _runCommand(
    List<String> args, {
    String? workingDirectory,
  }) async {
    final result = await _runCommandResult(
      args,
      workingDirectory: workingDirectory,
    );
    if (result.exitCode != 0) {
      throw ProcessException(
        args.first,
        args.sublist(1),
        _combinedOutput(result),
        result.exitCode,
      );
    }
    return result.stdout.toString();
  }

  Future<ProcessResult> _runCommandResult(
    List<String> args, {
    String? workingDirectory,
  }) async {
    _emit(
      workingDirectory == null
          ? '> ${args.join(' ')}'
          : '> (cd $workingDirectory) ${args.join(' ')}',
    );
    final result = await _processRunner(
      args.first,
      args.sublist(1),
      workingDirectory: workingDirectory,
      stdoutEncoding: _safeProcessEncoding,
      stderrEncoding: _safeProcessEncoding,
    );
    final stdoutText = result.stdout.toString();
    final stderrText = result.stderr.toString();
    for (final part in [stdoutText, stderrText]) {
      final text = part.trim();
      if (text.isNotEmpty) _emit(text);
    }
    return result;
  }

  void _emit(String line) {
    _logLines.add(line);
    _onLog?.call(line);
  }

  String _combinedOutput(ProcessResult result) {
    return [
      if (result.stdout.toString().trim().isNotEmpty)
        result.stdout.toString().trim(),
      if (result.stderr.toString().trim().isNotEmpty)
        result.stderr.toString().trim(),
    ].join('\n');
  }
}

class _IpaInfoPlistMetadata {
  const _IpaInfoPlistMetadata({
    required this.displayName,
    required this.bundleId,
    required this.executable,
  });

  final String displayName;
  final String bundleId;
  final String executable;
}
