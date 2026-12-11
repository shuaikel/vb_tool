import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xw_tool/main.dart';
import 'package:xw_tool/src/cppet_release_service.dart';
import 'package:xw_tool/src/web_deploy_service.dart';

class _Recording extends CppetReleaseService {
  final runs = <List<String>>[];
  late String archivePath;
  @override
  Future<CppetPackagePreview> preview(
    List<String> args, {
    String? expectedDigest,
  }) async => CppetPackagePreview(archivePath, 'a' * 64, '1.0.9+8', 302);
  @override
  Future<int> run(
    List<String> args,
    void Function(String) onOutput, {
    ValueChangedProgress? onProgress,
    CppetBuildCancellation? cancellation,
  }) async {
    runs.add(args);
    onOutput('上传 ZIP 100%');
    return 0;
  }
}

class _ControlledBuild extends _Recording {
  final completion = Completer<int>();
  CppetBuildCancellation? running;

  @override
  Future<int> run(
    List<String> args,
    void Function(String) onOutput, {
    ValueChangedProgress? onProgress,
    CppetBuildCancellation? cancellation,
  }) {
    running = cancellation;
    onOutput('Flutter 正在编译');
    onProgress?.call(
      const CppetBuildProgress('webZip', completed: 2, total: 8),
    );
    return completion.future;
  }
}

class _LocalTerminal extends CppetReleaseService {
  @override
  Future<ProcessResult> openTerminal(File script) async {
    final proc = await Process.run('/bin/bash', [script.path]);
    return ProcessResult(proc.pid, 0, '', '');
  }
}

void main() {
  late Directory repo;
  late Directory scripts;
  late File zip;
  setUp(() {
    repo = Directory.systemTemp.createTempSync('xw project ');
    scripts = Directory("${repo.path}/CPPetClient/script")
      ..createSync(recursive: true);
    for (final name in [
      'build_web_release.py',
      'web_release_commands.py',
      'manual_deploy_web.py',
      'manual_deploy_web_ssh.py',
      'package_web_server.py',
    ]) {
      File('${scripts.path}/$name').createSync();
    }
    zip = File("${repo.path}/sample's build [a].zip")..createSync();
  });
  tearDown(() => repo.deleteSync(recursive: true));

  test(
    'sharing a legacy profile preserves server settings and omits the checkout',
    () {
      final profile = WebDeploymentProfile({
        'name': 'Test',
        'environment': 'test',
        'ssh': {},
        'staticRoot': '/var/www',
        'projectRoot': repo.path,
      });
      final shared = profile.forSharing();
      expect(shared['projectRoot'], '');
      expect(shared['staticRoot'], '/var/www');
      expect(profile.values['projectRoot'], repo.path);
    },
  );

  testWidgets('fresh, remembered and moved checkouts stay local to each Mac', (
    tester,
  ) async {
    final prefs = ReleaseDirectoryPreferences(
      File('${repo.path}/preferences/dirs.json'),
    );
    final secondMac = ReleaseDirectoryPreferences(
      File('${repo.path}/second/dirs.json'),
    );
    final runner = _Recording()..archivePath = zip.path;
    Future<void> launch(ReleaseDirectoryPreferences store) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          home: WebDeployPage(
            directoryPreferences: store,
            releaseService: runner,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> nav(String tab) async {
      await tester.tap(find.byKey(ValueKey('desk-$tab')));
      await tester.pumpAndSettle();
    }

    Finder field(String name) => find.byWidgetPredicate(
      (w) => w is CupertinoTextField && w.placeholder == name,
    );
    await launch(prefs);
    expect(find.text('选择本地项目目录'), findsOneWidget);
    final buildButton = find.widgetWithText(MacButton, '开始打包');
    expect(tester.widget<MacButton>(buildButton).onPressed, isNull);
    await nav('settings');
    await tester.enterText(field('打包项目目录'), repo.path);
    await tester.enterText(field('默认产物目录（留空使用项目默认）'), '${repo.path}/out');
    await nav('build');
    expect(prefs.read(), (project: repo.path, artifacts: '${repo.path}/out'));
    await launch(prefs);
    expect(find.text(repo.path), findsOneWidget);
    await tester.ensureVisible(buildButton);
    await tester.tap(buildButton);
    await tester.pumpAndSettle();
    expect(runner.runs.last.first, '${scripts.path}/build_web_release.py');
    expect(
      runner.runs.last,
      containsAllInOrder(['--artifacts-dir', '${repo.path}/out']),
    );
    final moved = Directory('${repo.path}/团队 工作区');
    scripts.parent.renameSync(moved.path);
    await launch(prefs);
    expect(find.textContaining('原项目目录已移动'), findsOneWidget);
    expect(tester.widget<MacButton>(buildButton).onPressed, isNull);
    await nav('settings');
    await tester.enterText(field('打包项目目录'), moved.path);
    await nav('build');
    expect(prefs.read(), (project: moved.path, artifacts: ''));
    await launch(secondMac);
    expect(find.text('选择本地项目目录'), findsOneWidget);
    expect(secondMac.file!.existsSync(), false);
  });

  test(
    'all environments and operations call the selected checkout with exact arguments',
    () {
      for (final t in CppetTarget.values) {
        for (final a in CppetAction.values) {
          final args = CppetReleaseRequest(
            project: repo.path,
            target: t,
            action: a,
            zip: a == CppetAction.zip ? zip.path : '',
            version: '1.0.9+8',
          ).arguments();
          expect(args, [
            '${scripts.path}/build_web_release.py',
            a.command,
            '--env',
            t.argument,
            if (a == CppetAction.rollback) ...['--version', '1.0.9+8'],
            if (a == CppetAction.zip) ...['--zip', zip.path],
          ]);
        }
      }
      expect(
        () => CppetReleaseRequest(
          project: repo.path,
          target: CppetTarget.production,
          action: CppetAction.zip,
        ).arguments(),
        throwsFormatException,
      );
      expect(
        () => CppetReleaseRequest(
          project: repo.path,
          target: CppetTarget.test,
          action: CppetAction.rollback,
          version: 'latest',
        ).arguments(),
        throwsFormatException,
      );
    },
  );

  test('dry run preview binds the validated ZIP, digest and version', () {
    final digest = 'b' * 64;
    final result = CppetPackagePreview.parse(
      'ZIP /file with spaces.zip\nSHA-256 $digest\n版本 2.0.1+12，302 个文件，主包 main.dart.js\n',
    );
    expect(result.archive, '/file with spaces.zip');
    expect(result.sha256, digest);
    expect(result.version, '2.0.1+12');
    expect(result.files, 302);
    expect(
      () => CppetPackagePreview.parse('ambiguous output'),
      throwsFormatException,
    );
  });

  test('manual production versions apply only to builds containing Web', () {
    List<String> args(
      CppetAction action, {
      String v = '1.0.9',
      String? n,
      CppetTarget t = CppetTarget.production,
      CppetBuildScope s = CppetBuildScope.staticWeb,
    }) => CppetReleaseRequest(
      project: repo.path,
      target: t,
      action: action,
      scope: s,
      webVersion: v,
      webBuildNumber: n,
    ).arguments();
    expect(
      args(CppetAction.build, s: CppetBuildScope.full),
      containsAllInOrder(['--scope', 'full', '--web-version', '1.0.9']),
    );
    expect(args(CppetAction.build), isNot(contains('--web-build-number')));
    expect(
      args(CppetAction.auto, n: '12'),
      containsAllInOrder([
        '--web-version',
        '1.0.9',
        '--web-build-number',
        '12',
      ]),
    );
    for (final invalid in <void Function()>[
      () => args(CppetAction.build, n: '0'),
      () => args(CppetAction.build, v: '1.0.4'),
      () => args(CppetAction.build, v: ''),
      () => args(CppetAction.build, t: CppetTarget.test),
      () => args(CppetAction.build, s: CppetBuildScope.bridge),
      () => args(CppetAction.latest),
    ]) {
      expect(invalid, throwsFormatException);
    }
  });

  test('new package preview exposes the validated local file manifest', () {
    final hash = 'c' * 64;
    final result = CppetPackagePreview.parse(
      jsonEncode({
        'archive': '/chosen.zip',
        'sha256': hash,
        'version': '1.0.9+8',
        'files': {'index.html': hash},
      }),
    );
    expect(result.hashes, {'index.html': hash});
    expect(result.files, 1);
  });
  testWidgets('latest publish uses the exact file and SHA from preview', (
    tester,
  ) async {
    final runner = _Recording()..archivePath = zip.path;
    await tester.pumpWidget(
      MaterialApp(
        home: WebDeployPage(initialProject: repo.path, releaseService: runner),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('desk-publish')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('预览发布'));
    await tester.tap(find.text('预览发布'));
    await tester.pumpAndSettle();
    runner.archivePath = '/another/newer.zip';
    await tester.tap(find.text('发布到测试服'));
    await tester.pumpAndSettle();
    expect(
      runner.runs.single,
      containsAllInOrder([
        'publish',
        '--env',
        'test',
        '--zip',
        zip.path,
        '--sha256',
        'a' * 64,
      ]),
    );
  });

  testWidgets('build scope selects the payload and applies only to build', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final runner = _Recording()..archivePath = zip.path;
    await tester.pumpWidget(
      MaterialApp(
        home: WebDeployPage(initialProject: repo.path, releaseService: runner),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('开始打包');
    expect(runner.runs.last, [
      '${scripts.path}/build_web_release.py',
      'build',
      '--env',
      'test',
    ]);
    await tap('测试服');
    await tap('正式服');
    await tap('Bridge 后端');
    await tap('开始打包');
    expect(runner.runs.last, [
      '${scripts.path}/build_web_release.py',
      'build',
      '--env',
      'production',
      '--scope',
      'bridge',
    ]);
    await tap('整站发布包');
    await tap('开始打包');
    expect(find.textContaining('将预留正式 Web 版本并构建整站发布包'), findsOneWidget);
    await tap('确认打包');
    expect(runner.runs.last.last, 'full');
    await tap('自动生成下一版本');
    await tap('重打或指定版本');
    final versionField = find.byWidgetPredicate(
      (w) => w is CupertinoTextField && w.placeholder == '例如 1.1.0',
    );
    final numberField = find.byWidgetPredicate(
      (w) => w is CupertinoTextField && w.placeholder == '留空自动分配',
    );
    await tester.enterText(versionField, '1.0.9');
    await tester.ensureVisible(find.text('开始打包'));
    await tap('开始打包');
    expect(find.textContaining('Version 1.0.9 · Build 自动分配'), findsOneWidget);
    await tap('确认打包');
    expect(
      runner.runs.last,
      containsAllInOrder(['--scope', 'full', '--web-version', '1.0.9']),
    );
    expect(runner.runs.last, isNot(contains('--web-build-number')));
    await tester.enterText(numberField, '23');
    await tester.ensureVisible(find.text('开始打包'));
    await tap('开始打包');
    expect(find.textContaining('Version 1.0.9 · Build 23'), findsOneWidget);
    await tap('确认打包');
    expect(runner.runs.last, containsAllInOrder(['--web-build-number', '23']));
    await tester.tap(find.byKey(const ValueKey('desk-publish')));
    await tester.pumpAndSettle();
    await tap('当前环境最新包');
    await tap('先打包再发布');
    expect(find.text('打包范围'), findsNothing);
    await tap('核对打包与发布');
    await tap('发布到正式服');
    expect(runner.runs.last, [
      '${scripts.path}/build_web_release.py',
      'auto',
      '--env',
      'production',
    ]);
  });

  testWidgets('build progress and cancelled log survive switching tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final runner = _ControlledBuild();
    await tester.pumpWidget(
      MaterialApp(
        home: WebDeployPage(initialProject: repo.path, releaseService: runner),
      ),
    );
    final cancel = find.widgetWithText(OutlinedButton, '取消打包');
    expect(tester.widget<OutlinedButton>(cancel).onPressed, isNull);
    await tester.tap(find.text('开始打包'));
    await tester.pump();
    expect(tester.widget<OutlinedButton>(cancel).onPressed, isNotNull);
    expect(find.textContaining('压缩静态 Web 文件 · 2/8 个文件'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .25,
    );
    await tester.tap(find.text('取消打包'));
    await tester.pump();
    expect(runner.running!.requested, isTrue);
    expect(tester.widget<OutlinedButton>(cancel).onPressed, isNull);
    expect(find.text('正在取消打包…'), findsOneWidget);
    runner.completion.complete(130);
    await tester.pumpAndSettle();
    expect(find.text('打包已取消'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(cancel).onPressed, isNull);
    expect(find.text('用此包发布'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('desk-publish')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('desk-build')));
    await tester.pumpAndSettle();
    expect(find.text('打包已取消'), findsOneWidget);
    await tester.ensureVisible(find.text('最近一次打包日志'));
    await tester.tap(find.text('最近一次打包日志'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Flutter 正在编译'), findsOneWidget);
  });

  test('cancelling a local build interrupts its child process', () async {
    final script = File('${scripts.path}/build_web_release.py');
    final stopped = File('${scripts.path}/child-stopped');
    final child = '''
import signal, sys
from pathlib import Path
def stop(*_):
    Path(sys.argv[1]).write_text('interrupted')
    sys.exit(0)
signal.signal(signal.SIGINT, stop)
print('child ready', flush=True)
signal.pause()
''';
    script.writeAsStringSync('''
import json, subprocess, sys
print(json.dumps({'buildProgress': {'stage': 'compile'}}), flush=True)
subprocess.run([sys.executable, '-c', ${jsonEncode(child)}, ${jsonEncode(stopped.path)}], check=True)
''');
    final cancellation = CppetBuildCancellation();
    final events = <CppetBuildProgress>[];
    final code = await const CppetReleaseService()
        .run(
          [script.path, 'build'],
          (tail) {
            if (tail.contains('child ready')) cancellation.cancel();
          },
          onProgress: events.add,
          cancellation: cancellation,
        )
        .timeout(const Duration(seconds: 12));
    expect(code, 130);
    expect(stopped.readAsStringSync(), 'interrupted');
    expect(events.map((event) => event.stage), ['compile']);
  });

  test(
    'terminal wrapper preserves ZIP arguments, output and the real exit code',
    () async {
      final script = File('${scripts.path}/build_web_release.py');
      script.writeAsStringSync(
        'import json, sys\nprint(json.dumps(sys.argv[1:]))\nsys.exit(7)\n',
      );
      final args = CppetReleaseRequest(
        project: repo.path,
        action: CppetAction.zip,
        target: CppetTarget.pre,
        zip: zip.path,
      ).arguments();
      String output = '';
      expect(await _LocalTerminal().run(args, (s) => output = s), 7);
      expect(jsonDecode(output), args.skip(1).toList());
    },
  );

  testWidgets('publish a selected ZIP and confirm the actual target', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final runner = _Recording()..archivePath = zip.path;
    await tester.pumpWidget(
      MaterialApp(
        home: WebDeployPage(initialProject: repo.path, releaseService: runner),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tap('测试服');
    await tap('正式服');
    await tester.tap(find.byKey(const ValueKey('desk-publish')));
    await tester.pumpAndSettle();
    await tap('当前环境最新包');
    await tap('指定本地 ZIP');
    final field = find.byWidgetPredicate(
      (w) => w is CupertinoTextField && w.placeholder == '本地 ZIP',
    );
    await tester.enterText(field, zip.path);
    await tap('预览发布');
    expect(find.text('核对本次发布'), findsOneWidget);
    await tap('取消');
    expect(runner.runs, isEmpty);
    await tap('预览发布');
    await tap('发布到正式服');
    expect(runner.runs.single, [
      '${scripts.path}/build_web_release.py',
      'publish',
      '--env',
      'production',
      '--zip',
      zip.path,
      '--sha256',
      'a' * 64,
    ]);
    expect(find.text('发布完成'), findsOneWidget);
    expect(find.text('上传 ZIP 100%'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('desk-backup')));
    await tester.pumpAndSettle();
    await tap('本地历史版本');
    expect(find.text('目标版本'), findsOneWidget);
  });

  testWidgets(
    'Web deployment exposes the project workflow before importing a server profile',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WebDeployPage()));
      expect(find.text('开始打包'), findsOneWidget);
      expect(find.text('服务器连接'), findsNothing);
    },
  );
}
