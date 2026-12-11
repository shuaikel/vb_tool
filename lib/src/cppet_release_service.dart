import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as path;

/// The selected checkout may be the Flutter project itself or its repository.
Directory? cppetProjectDirectory(String selectedPath) {
  if (selectedPath.trim().isEmpty) return null;
  for (final root in [selectedPath, path.join(selectedPath, 'CPPetClient')]) {
    if (File(path.join(root, 'script', 'build_web_release.py')).existsSync()) {
      return Directory(root).absolute;
    }
  }
  return null;
}

typedef ReleaseDirectories = ({String project, String artifacts});

class ReleaseDirectoryPreferences {
  const ReleaseDirectoryPreferences([this.file]);
  final File? file;
  static const empty = (project: '', artifacts: '');

  File get _location {
    if (file != null) return file!;
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      throw const FileSystemException('找不到当前用户的主目录');
    }
    return File(
      path.join(
        home,
        'Library',
        'Application Support',
        'XWTool',
        'release-directories.json',
      ),
    );
  }

  ReleaseDirectories read() {
    final location = _location;
    if (!location.existsSync()) return empty;
    final value = jsonDecode(location.readAsStringSync());
    if (value case {
      'project': final String project,
      'artifacts': final String artifacts,
    }) {
      return (project: project, artifacts: artifacts);
    }
    throw const FormatException('无法识别本机目录设置，请重新选择项目。');
  }

  void write(ReleaseDirectories dirs) {
    final location = _location;
    location.parent.createSync(recursive: true);
    final temp = location.parent.createTempSync('.release-dirs-');
    try {
      File(path.join(temp.path, 'paths.json'))
        ..writeAsStringSync(
          jsonEncode({'project': dirs.project, 'artifacts': dirs.artifacts}),
          flush: true,
        )
        ..renameSync(location.path);
    } finally {
      temp.deleteSync(recursive: true);
    }
  }
}

enum CppetTarget {
  test('test', '测试服'),
  pre('pre', '预发布（测试站）'),
  production('production', '正式服');

  const CppetTarget(this.argument, this.label);
  final String argument;
  final String label;
}

enum CppetBuildScope {
  staticWeb('static', '静态 Web'),
  bridge('bridge', 'Bridge backend'),
  full('full', '整站发布包');

  const CppetBuildScope(this.argument, this.label);
  final String argument;
  final String label;
}

enum CppetAction {
  build('build', '仅打包'),
  latest('publish', '发布最新包'),
  zip('publish', '发布指定 ZIP'),
  rollback('rollback', '回滚指定版本'),
  auto('auto', '打包并发布');

  const CppetAction(this.command, this.label);
  final String command;
  final String label;
}

class CppetReleaseRequest {
  const CppetReleaseRequest({
    required this.project,
    required this.target,
    required this.action,
    this.scope = CppetBuildScope.staticWeb,
    this.zip = '',
    this.version = '',
    this.webVersion,
    this.webBuildNumber,
    this.artifacts = '',
    this.buildInfo = '',
  });

  final String project, zip, version, artifacts, buildInfo;
  final String? webVersion, webBuildNumber;
  final CppetTarget target;
  final CppetAction action;
  final CppetBuildScope scope;

  List<String> arguments() {
    if (project.isEmpty) throw const FormatException('请选择 CPPetClient 项目目录');
    final root = cppetProjectDirectory(project);
    if (root == null) {
      throw const FormatException('项目目录中找不到 script/build_web_release.py');
    }
    final scripts = path.join(root.path, 'script');
    for (final name in [
      'web_release_commands.py',
      'manual_deploy_web.py',
      'manual_deploy_web_ssh.py',
      if (action == CppetAction.build && scope != CppetBuildScope.staticWeb)
        'package_web_server.py',
    ]) {
      if (!File(path.join(scripts, name)).existsSync()) {
        throw FormatException('项目缺少发布脚本 $name');
      }
    }
    final args = [
      path.join(scripts, 'build_web_release.py'),
      action.command,
      '--env',
      target.argument,
      if (action == CppetAction.build &&
          scope != CppetBuildScope.staticWeb) ...[
        '--scope',
        scope.argument,
      ],
    ];
    if (webVersion != null || webBuildNumber != null) {
      if (target != CppetTarget.production ||
          !(action == CppetAction.build || action == CppetAction.auto) ||
          scope == CppetBuildScope.bridge) {
        throw const FormatException('只有包含静态 Web 的正式构建可以指定版本');
      }
      final v = webVersion ?? '';
      if (!RegExp(r'^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}$').hasMatch(v) ||
          v.contains('4')) {
        throw const FormatException('请输入 X.Y.Z 格式的正式 Web 版本，各段不能含数字 4 或多余前导零');
      }
      args.addAll(['--web-version', v]);
      final n = webBuildNumber;
      if (n != null && n.isNotEmpty) {
        if (!RegExp(r'^[1-9][0-9]*$').hasMatch(n)) {
          throw const FormatException('Build 必须是正整数，或留空自动递增');
        }
        args.addAll(['--web-build-number', n]);
      }
    }
    if (action == CppetAction.rollback) {
      if (!RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:\+[0-9]+)?$').hasMatch(version)) {
        throw const FormatException('请输入 X.Y.Z 或 X.Y.Z+构建号');
      }
      args.addAll(['--version', version]);
    }
    if (action == CppetAction.zip ||
        (action == CppetAction.rollback && zip.isNotEmpty)) {
      if (!File(zip).existsSync() ||
          path.extension(zip).toLowerCase() != '.zip') {
        throw const FormatException('请选择存在的本地 ZIP 文件');
      }
      args.addAll(['--zip', File(zip).absolute.path]);
      if (buildInfo.isNotEmpty) {
        if (!File(buildInfo).existsSync()) {
          throw const FormatException('找不到指定的 build-info.json');
        }
        args.addAll(['--build-info', File(buildInfo).absolute.path]);
      }
    } else if (buildInfo.isNotEmpty) {
      throw const FormatException('构建信息需要与指定 ZIP 一起使用');
    }
    if (artifacts.isNotEmpty) {
      args.addAll(['--artifacts-dir', Directory(artifacts).absolute.path]);
    }
    return args;
  }
}

typedef ValueChangedProgress = void Function(CppetBuildProgress);

class CppetBuildCancellation {
  final _request = Completer<void>();
  bool get requested => _request.isCompleted;
  void cancel() {
    if (!requested) _request.complete();
  }
}

class CppetBuildProgress {
  const CppetBuildProgress(this.stage, {this.completed, this.total});
  final String stage;
  final int? completed, total;

  static const labels = {
    'prepare': '准备构建与检查配置',
    'reserve': '核对并预留正式版本',
    'compile': '编译 Flutter Web',
    'assets': '裁剪资源与优化启动文件',
    'compress': '生成 Brotli 预压缩文件',
    'metadata': '生成版本和资源清单',
    'webZip': '压缩静态 Web 文件',
    'webVerify': '校验 Web ZIP 内文件',
    'webFinalize': '计算 Web ZIP 摘要并保存',
    'assembleFull': '校验并组装整站发布内容',
    'assembleBridge': '组装 Bridge 程序和部署模板',
    'packageManifest': '计算发布文件摘要',
    'packageZip': '压缩发布文件',
    'packageVerify': '校验发布 ZIP 内文件',
    'packageFinalize': '计算发布 ZIP 摘要并保存',
  };

  String get message {
    final label = labels[stage]!;
    return total == null ? label : '$label · $completed/$total 个文件';
  }

  double? get fraction =>
      total == null || total == 0 ? null : completed! / total!;

  static CppetBuildProgress? parse(Object? value) {
    if (value is! Map ||
        value['stage'] is! String ||
        !labels.containsKey(value['stage'])) {
      return null;
    }
    final stage = value['stage'] as String;
    final completed = value['completed'], total = value['total'];
    if (completed == null && total == null) return CppetBuildProgress(stage);
    if (completed is! int ||
        total is! int ||
        completed < 0 ||
        completed > total) {
      return null;
    }
    return CppetBuildProgress(stage, completed: completed, total: total);
  }
}

class CppetReleaseService {
  const CppetReleaseService();

  Future<CppetPackagePreview> preview(
    List<String> args, {
    String? expectedDigest,
  }) async {
    final script = path.join(path.dirname(args.first), 'manual_deploy_web.py');
    final cmd = [
      'python3',
      '-u',
      script,
      ...args.skip(2),
      if (expectedDigest != null) ...['--sha256', expectedDigest],
    ];
    Future<ProcessResult> inspect(List<String> args) =>
        Process.run('/usr/bin/env', args, environment: {'PYTHONUTF8': '1'});
    var result = await inspect([...cmd, '--preview-json']);
    if (result.exitCode == 2 &&
        result.stderr.toString().contains(
          'unrecognized arguments: --preview-json',
        )) {
      result = await inspect(cmd); // Projects with the earlier local validator.
    }
    if (result.exitCode != 0) {
      throw FormatException(result.stderr.toString().trim().split('\n').last);
    }
    return CppetPackagePreview.parse(result.stdout.toString());
  }

  Future<ProcessResult> openTerminal(File script) =>
      Process.run('/usr/bin/open', ['-a', 'Terminal', script.path]);

  // Write literal arguments to a private executable. Terminal provides the
  // controlling TTY required by OpenSSH/sudo. Input and stderr stay there.
  static String _quote(String s) => "'${s.replaceAll("'", "'\\''")}'";

  // Give the local builder a private process group so stopping the build also
  // reaches Flutter, Dart, Brotli and other children spawned by the scripts.
  static const _buildLauncher = """
import os, sys
os.setsid()
print('CPPET_BUILD_GROUP_READY', flush=True)
os.execv(sys.executable, [sys.executable, '-u', *sys.argv[1:]])
""";

  Future<int> _build(
    List<String> args,
    void Function(String) onOutput,
    ValueChangedProgress? onProgress,
    CppetBuildCancellation? cancellation,
  ) async {
    if (cancellation?.requested == true) return 130;
    final process = await Process.start(
      '/usr/bin/env',
      ['python3', '-u', '-c', _buildLauncher, ...args],
      environment: {
        'CPPET_BUILD_PROGRESS': '1',
        'PATH':
            '${Platform.environment['PATH'] ?? ''}:/opt/homebrew/bin:/usr/local/bin',
      },
    );
    final groupReady = Completer<bool>();
    var tail = '';
    void append(String line) {
      if (line == 'CPPET_BUILD_GROUP_READY' && !groupReady.isCompleted) {
        groupReady.complete(true);
        return;
      }
      if (line.startsWith('{"buildProgress":')) {
        try {
          final value = jsonDecode(line) as Map;
          final event = CppetBuildProgress.parse(value['buildProgress']);
          if (event != null) {
            onProgress?.call(event);
            return;
          }
        } on FormatException {
          // Preserve malformed events alongside ordinary build diagnostics.
        }
      }
      tail = '$tail$line\n';
      if (tail.length > 20000) {
        final from = tail.indexOf('\n', tail.length - 16384);
        tail = from >= 0 && from < tail.length - 1
            ? tail.substring(from + 1)
            : tail.substring(tail.length - 16384);
      }
      onOutput(tail);
    }

    final drained = Future.wait([
      for (final stream in [process.stdout, process.stderr])
        stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .forEach(append),
    ]);
    final exit = process.exitCode;
    final completed = await Future.any<int?>([
      exit,
      if (cancellation != null) cancellation._request.future.then((_) => null),
    ]);
    if (completed != null) {
      await drained;
      return completed;
    }

    final privateGroup = await Future.any<bool>([
      groupReady.future,
      exit.then((_) => false),
    ]).timeout(const Duration(seconds: 2), onTimeout: () => false);
    if (privateGroup) {
      Future<bool> signal(String name) async =>
          (await Process.run('/bin/kill', [
            '-s',
            name,
            '--',
            '-${process.pid}',
          ])).exitCode ==
          0;
      await signal('INT');
      try {
        await Future.wait([exit, drained]).timeout(const Duration(seconds: 3));
      } on TimeoutException {
        await signal('KILL');
      }
      if (await signal('0')) await signal('KILL');
    } else {
      process.kill(ProcessSignal.sigkill);
    }
    final code = await exit;
    await drained;
    return code == 0 ? 0 : 130;
  }

  Future<int> run(
    List<String> args,
    void Function(String) onOutput, {
    ValueChangedProgress? onProgress,
    CppetBuildCancellation? cancellation,
  }) async {
    if (args.length > 1 && args[1] == 'build') {
      return _build(args, onOutput, onProgress, cancellation);
    }
    final job = await Directory.systemTemp.createTemp('xw-cppet-');
    final command = File(path.join(job.path, 'release.command'));
    final log = File(path.join(job.path, 'stdout'));
    final status = File(path.join(job.path, 'exit'));
    final pid = File(path.join(job.path, 'pid'));
    try {
      final body = [
        '#!/bin/bash',
        'cd ${_quote(job.path)} || exit 1',
        'umask 077',
        r"""trap 'rc=$?; printf "%s\n" "$rc" > exit.tmp && /bin/mv exit.tmp exit' EXIT""",
        "trap 'exit 129' HUP",
        "trap 'exit 130' INT",
        "trap 'exit 143' TERM",
        r'printf "%s\n" "$$" > pid',
        r'export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"',
        '/usr/bin/env python3 -u ${args.map(_quote).join(' ')} | /usr/bin/tee stdout',
        r'exit "${PIPESTATUS[0]}"',
      ];
      await command.writeAsString('${body.join('\n')}\n');
      final chmod = await Process.run('/bin/chmod', ['700', command.path]);
      if (chmod.exitCode != 0) throw StateError('无法准备终端启动文件');
      final opened = await openTerminal(command);
      if (opened.exitCode != 0) {
        throw StateError('无法打开 macOS 终端：${opened.stderr}');
      }
      final elapsed = Stopwatch()..start();
      var size = 0;
      var aliveCheck = 0;
      while (true) {
        final finished = await status.exists();
        if (await log.exists()) {
          final length = await log.length();
          if (length > size) {
            size = length;
            final from = math.max(0, length - 16384);
            final bytes = await log
                .openRead(from, length)
                .expand((b) => b)
                .toList();
            final tail = utf8.decode(bytes, allowMalformed: true);
            onOutput(from == 0 ? tail : tail.substring(tail.indexOf('\n') + 1));
          }
        }
        if (finished) return int.parse((await status.readAsString()).trim());
        if (elapsed.elapsed.inSeconds >= aliveCheck + 5) {
          aliveCheck = elapsed.elapsed.inSeconds;
          if (await pid.exists()) {
            final id = int.tryParse((await pid.readAsString()).trim());
            if (id != null &&
                (await Process.run('/bin/kill', ['-0', '$id'])).exitCode != 0 &&
                !await status.exists()) {
              throw StateError('执行终端已退出，未收到脚本结果，请核对目标站点状态');
            }
          } else if (elapsed.elapsed.inMinutes >= 2) {
            throw StateError('终端尚未启动脚本，请检查 macOS 的打开提示');
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    } finally {
      if (await job.exists()) await job.delete(recursive: true);
    }
  }
}

class CppetPackagePreview {
  const CppetPackagePreview(
    this.archive,
    this.sha256,
    this.version,
    this.files, [
    this.hashes = const {},
  ]);
  final String archive, sha256, version;
  final int files;
  final Map<String, String> hashes;

  static CppetPackagePreview parse(String output) {
    final last = const LineSplitter().convert(output).lastOrNull ?? '';
    if (last.startsWith('{')) {
      final receipt = jsonDecode(last) as Map<String, dynamic>;
      final hashes = Map<String, String>.from(receipt['files'] as Map);
      final sha = receipt['sha256'] as String;
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(sha) || hashes.isEmpty) {
        throw const FormatException('验包结果缺少摘要');
      }
      return CppetPackagePreview(
        receipt['archive'] as String,
        sha,
        receipt['version'] as String,
        hashes.length,
        hashes,
      );
    }
    final match = RegExp(
      r'^ZIP (.+)\r?\nSHA-256 ([a-f0-9]{64})\r?\n版本 ([^，\r\n]+)，(\d+) 个文件',
      multiLine: true,
    ).allMatches(output).lastOrNull;
    if (match == null) throw const FormatException('无法读取项目脚本的验包结果。');
    return CppetPackagePreview(
      match[1]!,
      match[2]!,
      match[3]!,
      int.parse(match[4]!),
    );
  }
}
