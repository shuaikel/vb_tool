import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xw_tool/main.dart';
import 'package:xw_tool/src/domestic_tts_service.dart';

void main() {
  testWidgets(
    'UTF8 file input is synthesized and atomically saved for preview',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('xw_tts_test_'),
      ))!;
      final input = File('${directory.path}/input.txt');
      final output = Directory('${directory.path}/output');
      await tester.runAsync(() async {
        await input.writeAsString('[excited] 你好，世界！');
        await output.create();
      });
      addTearDown(() => directory.delete(recursive: true));
      final service = _AudioService();
      await tester.pumpWidget(
        MaterialApp(home: DomesticTtsPage(service: service)),
      );
      await tester.enterText(
        find.byKey(const Key('domestic-api-key')),
        'fixture-key',
      );
      await tester.ensureVisible(find.text('文本文件'));
      await tester.tap(find.text('文本文件'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('domestic-file-path')),
        input.path,
      );
      await tester.enterText(
        find.byKey(const Key('domestic-output-dir')),
        output.path,
      );
      await tester.ensureVisible(find.text('合成并保存'));
      await tester.runAsync(() async {
        await tester.tap(find.text('合成并保存'));
        // Wait for local file I/O in a real async zone, without a provider call.
        await Future.doWhile(() async {
          final files = await output.list().toList();
          if (files.any((file) => file.path.endsWith('.mp3'))) return false;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return true;
        }).timeout(const Duration(seconds: 3));
      });
      await tester.pumpAndSettle();
      final files = (await tester.runAsync(() => output.list().toList()))!;
      expect(files, hasLength(1));
      expect(files.single.path.endsWith('.mp3'), true);
      expect(
        (await tester.runAsync(() => File(files.single.path).readAsBytes()))!,
        service.audio,
      );
      expect(service.options!.text, '[excited] 你好，世界！');
      expect(find.text('合成完成'), findsOneWidget);
      expect(find.text('试听'), findsOneWidget);
      expect(find.text('在 Finder 中显示'), findsOneWidget);
      expect(
        tester
            .widgetList<SelectableText>(find.byType(SelectableText))
            .map((widget) => widget.data ?? '')
            .join(),
        isNot(contains('fixture-key')),
      );
    },
  );

  testWidgets('home opens unified domestic TTS entry', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.tap(find.text('国内 TTS'));
    await tester.pumpAndSettle();
    expect(find.byType(DomesticTtsPage), findsOneWidget);
    expect(find.text('千问 Qwen'), findsOneWidget);
    expect(find.text('MiniMax'), findsOneWidget);
    expect(find.text('豆包'), findsOneWidget);
    expect(
      tester
          .widget<CupertinoTextField>(find.byKey(const Key('domestic-api-key')))
          .obscureText,
      true,
    );
    expect(
      tester
          .widget<CupertinoTextField>(find.byKey(const Key('domestic-api-key')))
          .autocorrect,
      false,
    );
  });

  testWidgets(
    'provider settings stay independent and voice picker searches IDs',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: DomesticTtsPage()));
      await tester.enterText(
        find.byKey(const Key('domestic-api-key')),
        'qwen-fixture',
      );
      await tester.tap(find.text('豆包'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CupertinoTextField>(
              find.byKey(const Key('domestic-api-key')),
            )
            .controller!
            .text,
        '',
      );
      await tester.enterText(
        find.byKey(const Key('domestic-api-key')),
        'doubao-fixture',
      );
      await tester.ensureVisible(find.text('选择音色'));
      await tester.tap(find.text('选择音色'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('domestic-voice-search')),
        'zh_female_xiaohe_uranus_bigtts',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('小何 2.0'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CupertinoTextField>(
              find.byKey(const Key('domestic-voice-id')),
            )
            .controller!
            .text,
        'zh_female_xiaohe_uranus_bigtts',
      );
      await tester.ensureVisible(find.text('千问 Qwen'));
      await tester.tap(find.text('千问 Qwen'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CupertinoTextField>(
              find.byKey(const Key('domestic-api-key')),
            )
            .controller!
            .text,
        'qwen-fixture',
      );
    },
  );

  testWidgets(
    'cancel synthesis prevents a late result and exposes safe status',
    (tester) async {
      final service = _WaitingService();
      await tester.pumpWidget(
        MaterialApp(home: DomesticTtsPage(service: service)),
      );
      await tester.enterText(
        find.byKey(const Key('domestic-api-key')),
        'fixture',
      );
      await tester.enterText(find.byKey(const Key('domestic-text')), '你好');
      await tester.ensureVisible(find.text('合成并保存'));
      await tester.tap(find.text('合成并保存'));
      await tester.pumpAndSettle();
      expect(find.text('取消请求'), findsOneWidget);
      await tester.tap(find.text('取消请求'));
      await tester.pumpAndSettle();
      expect(service.cancellation!.isCancelled, true);
      expect(find.text('请求已取消'), findsOneWidget);
      expect(find.text('试听'), findsNothing);
      service.complete();
      await tester.pumpAndSettle();
      expect(find.text('试听'), findsNothing);
    },
  );

  testWidgets('compact page and picker do not overflow', (tester) async {
    tester.view.physicalSize = const Size(480, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: DomesticTtsPage()));
    await tester.tap(find.text('MiniMax'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('选择音色'));
    await tester.tap(find.text('选择音色'));
    await tester.pumpAndSettle();
    expect(find.textContaining('暂无系统音色'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _WaitingService extends DomesticTtsService {
  final _result = Completer<DomesticTtsAudio>();
  DomesticTtsCancellation? cancellation;
  @override
  Future<DomesticTtsAudio> synthesize(
    DomesticTtsOptions options, {
    required String apiKey,
    DomesticTtsCancellation? cancellation,
  }) {
    this.cancellation = cancellation;
    return cancellation!.race(_result.future);
  }

  void complete() => _result.complete(
    DomesticTtsAudio(Uint8List.fromList([255, 251, 144, 0]), 2),
  );
}

class _AudioService extends DomesticTtsService {
  final audio = Uint8List(417)..setRange(0, 4, [255, 251, 144, 0]);
  DomesticTtsOptions? options;
  @override
  Future<DomesticTtsAudio> synthesize(
    DomesticTtsOptions options, {
    required String apiKey,
    DomesticTtsCancellation? cancellation,
  }) async {
    this.options = options;
    return DomesticTtsAudio(audio, 6);
  }
}
