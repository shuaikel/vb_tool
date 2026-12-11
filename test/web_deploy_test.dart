import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xw_tool/main.dart';
import 'package:xw_tool/src/web_deploy_service.dart';

class _RecordingService extends WebDeployService {
  final actions = <String>[];
  final responses = <String, Map<String, dynamic>>{};
  Completer<void>? pending;
  Map<String, dynamic>? arguments;
  WebDeploymentProfile? profile;
  Map<String, String>? passwords;

  @override
  Future<Map<String, dynamic>> execute({
    required WebDeploymentProfile profile,
    required String action,
    Map<String, dynamic> arguments = const {},
    Map<String, String> sessionPasswords = const {},
    void Function(WebDeployProgress)? onProgress,
  }) async {
    this.profile = profile;
    passwords = sessionPasswords;
    actions.add(action);
    this.arguments = arguments;
    if (pending != null) {
      onProgress?.call(
        const WebDeployProgress(
          'send',
          completed: 1048576,
          total: 2097152,
          unit: 'bytes',
        ),
      );
      await pending!.future;
    }
    return responses[action] ?? {'user': 'test'};
  }
}

void main() {
  test(
    'external profiles are isolated, reject secret contents and duplicate names',
    () {
      final source = File(
        'assets/web_deploy/profiles.example.json',
      ).readAsStringSync();
      final p = WebDeploymentProfile.parse(source).single;
      expect(p.values['ssh']['host'], '');
      expect(p.values['ssh']['rootLogin'], true);
      expect(p.values['ssh']['verifyHostKey'], false);
      final config = jsonDecode(source) as Map<String, dynamic>;
      config['profiles'][0]['ssh']['password'] = 'not-allowed';
      expect(
        () => WebDeploymentProfile.parse(jsonEncode(config)),
        throwsFormatException,
      );
      expect(
        () => WebDeploymentProfile.parse('{"profiles":[]}'),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'rollback route filters by component and confirms a single revision',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _RecordingService();
      final entries = [
        for (final kind in ['static', 'bridge', 'full'])
          {
            'kind': kind,
            'path': '/backups/$kind-1',
            'name': '$kind-1',
            'revision': 'rev-$kind',
            'modified': 1700000000,
            'bytes': 128,
          },
      ];
      final bridge = entries.firstWhere((e) => e['kind'] == 'bridge');
      entries.addAll([
        for (var i = 2; i <= 8; i++)
          {...bridge, 'name': 'bridge-$i', 'path': '/backups/bridge-$i'},
      ]);
      service.responses['listBackups'] = {'backups': entries};
      service.responses['restoreBackup'] = {
        'backups': entries,
        'publicVerification': 'skipped',
      };
      service.responses['createFullBackup'] = {'backup': '/backups/full-1'};
      await tester.pumpWidget(
        MaterialApp(home: WebDeployPage(service: service)),
      );
      await tester.tap(find.byKey(const ValueKey('desk-settings')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建配置'));
      await tester.runAsync(() async {
        await tester.tap(find.text('新建配置'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.text('服务器备份'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('desk-backup')));
      await tester.pumpAndSettle();
      expect(service.actions, isEmpty);
      expect(find.text('仅静态网页 · 0'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('desk-build')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('desk-backup')));
      await tester.pumpAndSettle();
      expect(service.actions, isEmpty);
      await tester.tap(find.text('读取服务器备份'));
      await tester.pumpAndSettle();
      expect(service.actions, ['listBackups']);
      await tester.tap(find.byKey(const ValueKey('desk-build')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('desk-backup')));
      await tester.pumpAndSettle();
      expect(service.actions, ['listBackups']);

      expect(find.text('static-1'), findsNothing);
      await tester.tap(find.text('仅静态网页 · 1'));
      await tester.pumpAndSettle();
      expect(find.text('static-1'), findsOneWidget);
      await tester.tap(find.text('仅静态网页 · 1'));
      await tester.pumpAndSettle();
      expect(find.text('static-1'), findsNothing);
      await tester.tap(find.text('仅静态网页 · 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('刷新备份'));
      await tester.pumpAndSettle();
      expect(find.text('static-1'), findsOneWidget);
      expect(find.text('bridge-1'), findsNothing);
      await tester.tap(find.text('static-1'));
      await tester.pumpAndSettle();
      expect(find.text('回滚静态网页'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('仅 Bridge 后端 · 8'));
      await tester.pumpAndSettle();
      final collapse = find.text('收起列表');
      await tester.ensureVisible(collapse);
      await tester.pumpAndSettle();
      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(find.text('bridge-8'), findsNothing);
      await tester.ensureVisible(find.text('仅 Bridge 后端 · 8'));
      await tester.tap(find.text('仅 Bridge 后端 · 8'));
      await tester.pumpAndSettle();
      expect(find.text('校验公网静态资源'), findsNothing);
      await tester.tap(find.text('bridge-1'));
      await tester.pumpAndSettle();
      expect(find.text('回滚并重启 Bridge'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('整站备份 · 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('整站备份 · 1'));
      await tester.pumpAndSettle();
      expect(find.text('static-1'), findsNothing);
      await tester.ensureVisible(find.text('创建整站备份'));
      await tester.tap(find.text('创建整站备份'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(service.actions, ['listBackups', 'listBackups']);
      await tester.ensureVisible(find.text('创建整站备份'));
      await tester.tap(find.text('创建整站备份'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('创建备份'));
      await tester.pumpAndSettle();
      expect(service.actions.last, 'createFullBackup');
      expect(service.arguments, containsPair('includeBackupInventory', false));
      await tester.tap(find.text('读取服务器备份'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('校验公网静态资源'));
      await tester.tap(find.text('校验公网静态资源'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('full-1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('备份：/backups/full-1'), findsOneWidget);
      expect(find.text('回滚整站并重启 Bridge'), findsOneWidget);
      service.pending = Completer<void>();
      await tester.tap(find.text('确认执行'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(service.actions, [
        'listBackups',
        'listBackups',
        'createFullBackup',
        'listBackups',
        'restoreBackup',
      ]);
      expect(service.arguments, containsPair('kind', 'full'));
      expect(service.arguments, containsPair('revision', 'rev-full'));
      expect(service.arguments, containsPair('verifyPublicResources', false));
      expect(find.textContaining('1.0 / 2.0 MiB · 50%'), findsOneWidget);
      service.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('已跳过公网静态资源校验'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('desk-build')));
      await tester.pumpAndSettle();
      expect(find.text('服务器备份'), findsNothing);
    },
  );

  testWidgets(
    'public verification is on by default and can be skipped on publish',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _RecordingService();
      service.responses['previewStatic'] = {
        'candidate': 'fixture',
        'files': 12,
        'changed': [],
      };
      service.responses['publishStatic'] = {
        'files': 12,
        'publicVerification': 'skipped',
      };
      await tester.pumpWidget(
        MaterialApp(home: WebDeployPage(service: service)),
      );
      await tester.tap(find.byKey(const ValueKey('desk-settings')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建配置'));
      await tester.runAsync(() async {
        await tester.tap(find.text('新建配置'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('desk-publish')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      await tester.tap(find.text('预览上传差异'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('校验公网静态资源'));
      await tester.tap(find.text('校验公网静态资源'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('上传更新'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认执行'));
      await tester.pumpAndSettle();
      expect(service.arguments, containsPair('verifyPublicResources', false));
      expect(find.text('已跳过公网静态资源校验'), findsOneWidget);
    },
  );

  testWidgets(
    'full publish binds preview to both targets and requires confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _RecordingService();
      service.responses['previewFull'] = {
        'archive': '/tmp/test.zip',
        'sha256': 'zip-hash',
        'candidate': 'both-hashes',
        'bridgeChanged': true,
      };
      await tester.pumpWidget(
        MaterialApp(home: WebDeployPage(service: service)),
      );
      await tester.tap(find.byKey(const ValueKey('desk-settings')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建配置'));
      await tester.runAsync(() async {
        await tester.tap(find.text('新建配置'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('desk-publish')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('整站（Web + Bridge）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('发布整站'));
      expect(service.actions, isEmpty);
      await tester.tap(find.text('预览整站发布'));
      await tester.pumpAndSettle();
      expect(service.arguments, containsPair('releaseTarget', 'development'));
      await tester.tap(find.text('发布整站'));
      await tester.pumpAndSettle();
      expect(find.textContaining('整站 ZIP：/tmp/test.zip'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(service.actions, ['previewFull']);
      await tester.tap(find.text('发布整站'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认执行'));
      await tester.pumpAndSettle();
      expect(service.actions, ['previewFull', 'publishFull']);
      expect(service.arguments, containsPair('expected', 'both-hashes'));
      expect(service.arguments, containsPair('packageSHA256', 'zip-hash'));
      expect(service.arguments, containsPair('localPath', '/tmp/test.zip'));
      await tester.tap(find.byKey(const ValueKey('desk-backup')));
      await tester.pumpAndSettle();
      expect(service.actions, ['previewFull', 'publishFull']);
    },
  );

  testWidgets(
    'production preset keeps the test profile and previews a production full release',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _RecordingService();
      service.responses['previewFull'] = {
        'archive': '/tmp/prod.zip',
        'sha256': 'prod-sha',
        'candidate': 'prod-baseline',
        'deploymentPaths': {
          'staticRoot': '/srv/site/r9',
          'bridgeFile': '/srv/bridge/r9.py',
        },
        'bridgeReview': 'Bridge SHA-256：before → after',
      };
      await tester.pumpWidget(
        MaterialApp(home: WebDeployPage(service: service)),
      );
      Future<void> tap(String label) async {
        final link = find.text(label).last;
        await tester.ensureVisible(link);
        await tester.tap(link);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byKey(const ValueKey('desk-settings')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建配置'));
      await tester.runAsync(() async {
        await tester.tap(find.text('新建配置'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      await tap('测试服');
      await tap('正式服');
      await tap('使用 CPPetClient 正式服');
      expect(service.actions, isEmpty);
      await tester.tap(find.byKey(const ValueKey('desk-publish')));
      await tester.pumpAndSettle();
      await tap('整站（Web + Bridge）');
      await tap('预览整站发布');
      expect(service.arguments, containsPair('releaseTarget', 'production'));
      expect(service.profile!.values['ssh']['host'], '129.226.55.28');
      await tap('发布整站');
      expect(find.textContaining('Web：/srv/site/r9'), findsOneWidget);
      await tap('取消');
      expect(service.actions, ['previewFull']);
      await tap('发布整站');
      await tap('确认执行');
      expect(service.actions, ['previewFull', 'publishFull']);
      expect(service.arguments, containsPair('expected', 'prod-baseline'));
      await tap('正式服');
      await tap('测试服');
      await tester.tap(find.byKey(const ValueKey('desk-settings')));
      await tester.pumpAndSettle();
      expect(find.textContaining('测试环境 · test'), findsWidgets);
      expect(service.actions, ['previewFull', 'publishFull']);
    },
  );

  testWidgets('套餐入口仅在正式服，正式托管连接与启用环境分别选择', (tester) async {
    tester.view.physicalSize = const Size(1600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _RecordingService();
    await tester.pumpWidget(MaterialApp(home: WebDeployPage(service: service)));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target.last);
      await tester.tap(target.last);
      await tester.pumpAndSettle();
    }

    Future<void> choose(String from, String to) async {
      await tap(find.text(from));
      await tap(find.text(to));
    }

    final fileInput = find.byWidgetPredicate(
      (widget) => widget is EditableText && !widget.readOnly,
    );
    await tap(find.byKey(const ValueKey('desk-tools')));
    expect(find.text('订阅配置'), findsNothing);
    await choose('测试服', '预发布（测试站）');
    expect(find.text('订阅配置'), findsNothing);
    await choose('预发布（测试站）', '正式服');
    await tap(find.text('订阅配置'));
    await tap(find.text('使用 CPPetClient 正式服'));
    expect(find.textContaining('pet365_subscribe.json'), findsOneWidget);
    await tester.enterText(fileInput.first, '/tmp/test.json');
    service.responses['uploadSubscription'] = {'snapshot': 'test-version.json'};
    await tap(find.text('仅上传候选'));
    await tap(find.text('确认执行'));
    expect(service.actions, ['uploadSubscription']);
    expect(service.profile!.values['hostingSsh']['host'], '129.226.55.28');
    expect(service.profile!.values['ssh']['host'], '43.173.75.135');
    await tap(find.text('启用已上传候选'));
    await tap(find.text('确认执行'));
    expect(find.text('测试 Bridge 认证'), findsOneWidget);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(CupertinoAlertDialog),
            matching: find.byType(EditableText),
          )
          .first,
      'test-fixture',
    );
    await tap(find.text('继续'));
    expect(service.actions.last, 'activateSubscription');
    expect(service.arguments!['snapshot'], 'test-version.json');
    expect(service.passwords, {'ssh': 'test-fixture'});
    await tap(find.text('正式套餐'));
    expect(find.text('启用已上传候选'), findsNothing);
    expect(find.textContaining('pet365_subscribe_prod.json'), findsOneWidget);
    expect(
      tester.widget<EditableText>(fileInput.first).controller.text,
      isEmpty,
    );
    await tester.enterText(fileInput.first, '/tmp/prod.json');
    await tap(find.text('更新并启用套餐'));
    await tap(find.text('确认执行'));
    expect(service.actions.last, 'publishSubscription');
    expect(service.profile!.environment, 'production');
    expect(service.profile!.values['hostingSsh'], isNull);
    expect(service.passwords, isEmpty);
    await choose('正式服', '测试服');
    expect(find.text('订阅配置'), findsNothing);
    expect(find.text('更新并启用套餐'), findsNothing);
    expect(find.text('远程文件'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(800, 600), const Size(1440, 900)]) {
    testWidgets('deployment layout and defaults at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: WebDeployPage()));
      await tester.tap(find.byKey(const ValueKey('desk-settings')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建配置'));
      await tester.runAsync(() async {
        await tester.tap(find.text('新建配置'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      final switches = tester
          .widgetList<CupertinoSwitch>(find.byType(CupertinoSwitch))
          .toList();
      expect(switches[0].value, true);
      expect(switches[1].value, false);
      expect(find.text('未校验服务器身份'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('home opens deployment entry', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.tap(find.text('发布工作台'));
    await tester.pumpAndSettle();
    expect(find.byType(WebDeployPage), findsOneWidget);
    expect(find.text('打包范围'), findsOneWidget);
    expect(find.text('导入配置'), findsNothing);
  });

  testWidgets(
    'password is masked, scoped to the SSH target and never exported',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _RecordingService();
      await tester.pumpWidget(
        MaterialApp(home: WebDeployPage(service: service)),
      );
      await tester.tap(find.byKey(const ValueKey('desk-settings')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新建配置'));
      await tester.runAsync(() async {
        await tester.tap(find.text('新建配置'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('密码'));
      await tester.tap(find.text('密码'));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('deploy-ssh-password'));
      final sudoField = find.byKey(const Key('deploy-sudo-password'));
      expect(tester.widget<CupertinoTextField>(field).obscureText, isTrue);
      expect(tester.widget<CupertinoTextField>(sudoField).obscureText, isTrue);
      await tester.enterText(field, ' fake-password ');
      await tester.enterText(sudoField, ' fake-sudo ');
      await tester.ensureVisible(find.text('测试连接'));
      await tester.tap(find.text('测试连接'));
      await tester.pumpAndSettle();
      expect(service.passwords, {
        'ssh': ' fake-password ',
        'sshSudo': ' fake-sudo ',
      });
      expect(jsonEncode(service.profile!.values), isNot(contains('fake-sudo')));
      expect(service.profile!.values['ssh']['authMode'], 'password');
      expect(
        jsonEncode(service.profile!.values),
        isNot(contains('fake-password')),
      );
      final host = find.byWidgetPredicate(
        (w) =>
            w is CupertinoTextField &&
            w.controller?.text == '' &&
            w.key == const Key('server-host'),
      );
      await tester.ensureVisible(host);
      await tester.enterText(host, 'other.invalid');
      expect(
        tester.widget<CupertinoTextField>(field).controller!.text,
        isEmpty,
      );
      expect(
        tester.widget<CupertinoTextField>(sudoField).controller!.text,
        isEmpty,
      );
    },
  );
}
