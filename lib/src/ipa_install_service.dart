part of '../main.dart';

class IpaInstallService {
  Future<List<IosDevice>> loadConnectedDevices() async {
    final ideviceId = await _resolveExecutable('idevice_id', const [
      '/opt/homebrew/bin/idevice_id',
      '/usr/local/bin/idevice_id',
    ]);
    final result = await Process.run(ideviceId, ['-l']);
    if (result.exitCode != 0) {
      throw ProcessException(
        ideviceId,
        const ['-l'],
        result.stderr.toString(),
        result.exitCode,
      );
    }

    return parseConnectedIosDeviceUdids(result.stdout.toString());
  }

  Future<List<IosSimulator>> loadBootedSimulators() async {
    final result = await Process.run('xcrun', [
      'simctl',
      'list',
      'devices',
      'booted',
    ]);
    if (result.exitCode != 0) {
      throw ProcessException(
        'xcrun',
        const ['simctl', 'list', 'devices', 'booted'],
        result.stderr.toString(),
        result.exitCode,
      );
    }

    return parseBootedIosSimulators(result.stdout.toString());
  }

  Future<IpaInstallResult> install({
    required String ipaPath,
    required String deviceUdid,
  }) async {
    final resolvedPath = _expandHome(ipaPath.trim());
    if (resolvedPath.isEmpty) {
      throw const FormatException('IPA 文件不能为空');
    }
    if (!resolvedPath.toLowerCase().endsWith('.ipa')) {
      throw const FormatException('请选择 .ipa 文件');
    }

    final ipa = File(resolvedPath);
    if (!await ipa.exists()) {
      throw FileSystemException('IPA 文件不存在', resolvedPath);
    }

    final installer = await _resolveExecutable('ideviceinstaller', const [
      '/opt/homebrew/bin/ideviceinstaller',
      '/usr/local/bin/ideviceinstaller',
    ]);
    final args = buildIpaInstallArguments(
      ipaPath: resolvedPath,
      deviceUdid: deviceUdid,
    );
    final result = await Process.run(installer, args);
    final output = [
      if (result.stdout.toString().trim().isNotEmpty)
        result.stdout.toString().trim(),
      if (result.stderr.toString().trim().isNotEmpty)
        result.stderr.toString().trim(),
    ].join('\n');

    if (result.exitCode != 0) {
      throw ProcessException(installer, args, output, result.exitCode);
    }

    return IpaInstallResult(ipaPath: resolvedPath, output: output);
  }

  Future<IpaInstallResult> installToSimulator({
    required String appPath,
    required String simulatorUdid,
  }) async {
    final resolvedPath = _expandHome(appPath.trim());
    if (resolvedPath.isEmpty) {
      throw const FormatException('安装包不能为空');
    }
    if (!resolvedPath.toLowerCase().endsWith('.app')) {
      throw const FormatException(
        '模拟器仅支持 simulator 构建的 .app，不能安装真机或 App Store IPA',
      );
    }

    final app = Directory(resolvedPath);
    if (!await app.exists()) {
      throw FileSystemException('App 包不存在', resolvedPath);
    }

    final args = buildSimulatorInstallArguments(
      appPath: resolvedPath,
      simulatorUdid: simulatorUdid,
    );
    final result = await Process.run('xcrun', args);
    final output = [
      if (result.stdout.toString().trim().isNotEmpty)
        result.stdout.toString().trim(),
      if (result.stderr.toString().trim().isNotEmpty)
        result.stderr.toString().trim(),
    ].join('\n');

    if (result.exitCode != 0) {
      throw ProcessException('xcrun', args, output, result.exitCode);
    }

    return IpaInstallResult(ipaPath: resolvedPath, output: output);
  }

  Future<String> _resolveExecutable(
    String fallback,
    List<String> candidates,
  ) async {
    for (final candidate in candidates) {
      if (await File(candidate).exists()) {
        return candidate;
      }
    }
    return fallback;
  }
}
