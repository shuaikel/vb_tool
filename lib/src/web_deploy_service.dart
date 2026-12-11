import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

class WebDeploymentProfile {
  WebDeploymentProfile(Map<String, dynamic> values)
    : values = jsonDecode(jsonEncode(values)) as Map<String, dynamic> {
    if (!{'test', 'production'}.contains(values['environment'])) {
      throw const FormatException('environment 必须是 test 或 production');
    }
    if (values['ssh'] is! Map || (values['name'] as String? ?? '').isEmpty) {
      throw const FormatException('配置缺少 name 或 ssh');
    }
    for (final ssh in [values['ssh'], values['hostingSsh']]) {
      if (ssh == null) continue;
      if (ssh is! Map ||
          ssh.keys.any(
            (key) => !{
              'host',
              'user',
              'port',
              'identityFile',
              'authMode',
              'knownHostsFile',
              'verifyHostKey',
              'rootLogin',
            }.contains(key),
          )) {
        throw const FormatException('SSH 仅支持账号、密钥路径及连接选项，不接受密码或私钥内容');
      }
      if (!{'key', 'password'}.contains(ssh['authMode'] ?? 'key')) {
        throw const FormatException('SSH authMode 必须为 key 或 password');
      }
    }
  }

  factory WebDeploymentProfile.cppetProduction() => WebDeploymentProfile({
    'name': 'CPPetClient 正式服',
    'environment': 'production',
    'preset': 'cppetProduction',
    'baseUrl': 'https://pet365.net',
    'ssh': {
      'host': '129.226.55.28',
      'user': 'webupload',
      'port': 22,
      'authMode': 'key',
      'verifyHostKey': true,
      'rootLogin': true,
    },
    'staticRoot': '',
    'backupRoot': '/srv/cppet/backups',
    'bridgeFile': '/srv/cppet/current/backend/script/web_dev_server.py',
    'bridgeService': 'cppet-bridge.service',
    'healthUrl': 'https://pet365.net/__cppet/config/subscription-plans',
  });

  factory WebDeploymentProfile.cppetTest() => WebDeploymentProfile({
    'preset': 'cppetTest',
    'name': 'CPPetClient 测试服',
    'environment': 'test',
    'baseUrl': 'https://testxps2jq.pet365.net',
    'ssh': {
      'host': '43.173.75.135',
      'user': 'webupload',
      'port': 22,
      'authMode': 'password',
      'verifyHostKey': true,
      'rootLogin': true,
    },
    'staticRoot': '/data/static-web',
    'backupRoot': '/data/cppet',
    'bridgeFile': '/data/cppet/web_dev_server.py',
    'bridgeRestartArgv': ['/bin/bash', '/data/cppet/restart.sh'],
    'healthUrl':
        'https://testxps2jq.pet365.net/__cppet/config/subscription-plans',
    'readRoots': ['/data/static-web', '/data/cppet/web_dev_server.py'],
  });

  bool get isCppetPlans =>
      {'cppetTest', 'cppetProduction'}.contains(values['preset']) ||
      {
        'pet365.net',
        'www.pet365.net',
        'testxps2jq.pet365.net',
      }.contains(Uri.tryParse(values['baseUrl'] as String? ?? '')?.host);

  WebDeploymentProfile subscriptionTarget(
    String environment,
    Iterable<WebDeploymentProfile> profiles,
  ) {
    if (this.environment != 'production') {
      throw const FormatException('请从正式服维护工具打开订阅配置');
    }
    if (!isCppetPlans || environment == 'production') {
      return isCppetPlans
          ? WebDeploymentProfile({...values}..remove('hostingSsh'))
          : this;
    }
    if (environment != 'test') throw const FormatException('未知套餐环境');
    final bridge =
        profiles
            .where((p) => p.environment == 'test' && p.isCppetPlans)
            .firstOrNull ??
        WebDeploymentProfile.cppetTest();
    return WebDeploymentProfile({
      ...bridge.values,
      'hostingSsh': values['ssh'],
    });
  }

  final Map<String, dynamic> values;
  String get name => values['name'] as String;
  String get environment => values['environment'] as String;

  // Project checkouts belong to the operator's Mac, including for inactive profiles.
  Map<String, dynamic> forSharing() => {...values, 'projectRoot': ''};

  static List<WebDeploymentProfile> parse(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map || decoded['profiles'] is! List) {
      throw const FormatException('配置需要 profiles 数组');
    }
    final profiles = (decoded['profiles'] as List).map((value) {
      if (value is! Map<String, dynamic>) {
        throw const FormatException('每个 profile 必须是对象');
      }
      return WebDeploymentProfile(value);
    }).toList();
    if (profiles.isEmpty ||
        profiles.map((p) => p.name).toSet().length != profiles.length) {
      throw const FormatException('配置不能为空，且名称不能重复');
    }
    return profiles;
  }
}

class WebDeployProgress {
  const WebDeployProgress(this.stage, {this.completed, this.total, this.unit});
  final String stage;
  final int? completed;
  final int? total;
  final String? unit;

  static const labels = {
    'prepare': '检查候选包',
    'baseline': '读取站点基线',
    'pack': '打包待上传文件',
    'send': '通过 SSH 发送数据',
    'unpack': '解包',
    'backup': '备份当前版本',
    'validate': '校验待写入文件',
    'install': '写入静态网页',
    'verify': '校验源站文件',
    'public': '校验公网资源',
    'plans': '核对套餐配置',
    'inventory': '读取服务器备份',
    'bridgeInstall': '替换 Bridge 程序',
    'restart': '重启 Bridge',
    'health': '检查 Bridge 健康状态',
  };
  String get label => labels[stage]!;
  double? get fraction => total == null ? null : completed! / total!;
  String get description {
    if (total == null) return label;
    final count = unit == 'bytes'
        ? '${(completed! / 1048576).toStringAsFixed(1)} / ${(total! / 1048576).toStringAsFixed(1)} MiB'
        : '$completed / $total 项';
    return '$label · $count · ${(fraction! * 100).floor()}%';
  }

  static WebDeployProgress? parse(Map event) {
    final stage = event['stage'];
    if (stage is! String || !labels.containsKey(stage)) return null;
    final n = event['completed'], total = event['total'], unit = event['unit'];
    if (n is int &&
        total is int &&
        total > 0 &&
        n >= 0 &&
        n <= total &&
        (unit == 'bytes' || unit == 'files')) {
      return WebDeployProgress(
        stage,
        completed: n,
        total: total,
        unit: unit as String,
      );
    }
    return WebDeployProgress(stage);
  }
}

class WebDeployService {
  Future<Map<String, dynamic>> execute({
    required WebDeploymentProfile profile,
    required String action,
    Map<String, dynamic> arguments = const {},
    Map<String, String> sessionPasswords = const {},
    void Function(WebDeployProgress)? onProgress,
  }) async {
    final directory = await Directory.systemTemp.createTemp('xw-web-deploy-');
    Process? process;
    try {
      final asset = await rootBundle.load('assets/web_deploy/xw_web_deploy.py');
      final script = File('${directory.path}/deploy.py');
      await script.writeAsBytes(
        asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
      );
      process = await Process.start(
        sessionPasswords.isEmpty
            ? profile.values['python'] as String? ?? 'python3'
            : '/usr/bin/python3',
        ['-I', script.path],
      );
      Map<String, dynamic>? reply;
      final output = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach((line) {
            final record = jsonDecode(line) as Map<String, dynamic>;
            if (record.containsKey('ok')) {
              reply = record;
            } else if (record['progress'] case final Map event) {
              final progress = WebDeployProgress.parse(event);
              if (progress != null) onProgress?.call(progress);
            }
          });
      // Python subprocess output is not exposed: it may contain server secrets.
      final errors = process.stderr.drain<void>();
      process.stdin.write(
        jsonEncode({
          ...arguments,
          'profile': profile.values,
          'action': action,
          'progress': onProgress != null,
          if (sessionPasswords.isNotEmpty) 'sessionPasswords': sessionPasswords,
        }),
      );
      await process.stdin.close();
      final code = await process.exitCode.timeout(const Duration(minutes: 40));
      await output;
      await errors;
      final decoded = reply;
      if (decoded == null) throw StateError('部署程序未返回执行结果 ($code)');
      if (code != 0 || decoded['ok'] != true) {
        throw StateError(decoded['error'] as String? ?? '操作失败 ($code)');
      }
      return decoded['result'] as Map<String, dynamic>;
    } on TimeoutException {
      process?.kill();
      throw StateError('操作超时。远端操作可能仍在执行，请先检查服务器状态，不要直接重试。');
    } finally {
      await directory.delete(recursive: true);
    }
  }
}
