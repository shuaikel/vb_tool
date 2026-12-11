import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart' as archive;
import 'package:api_mapping_cli/api_mapping_cli.dart' as api_mapping;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:xw_tool/main.dart';

void main() {
  testWidgets('app starts on splash page before entering home', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());

    expect(find.byKey(const Key('startup_page')), findsOneWidget);
    expect(find.byKey(const Key('home_page')), findsOneWidget);
    expect(find.text('xw'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2999));
    expect(find.byKey(const Key('startup_page')), findsOneWidget);
    expect(find.byKey(const Key('home_page')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byKey(const Key('startup_logo_blur')), findsOneWidget);
    expect(find.byKey(const Key('startup_logo_alpha_wipe')), findsOneWidget);
    expect(find.byKey(const Key('startup_page')), findsOneWidget);
    expect(find.byKey(const Key('home_page')), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('startup_page')), findsNothing);
    expect(find.text('工具箱'), findsOneWidget);
  });

  testWidgets('home shows tts feature entry', (WidgetTester tester) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    expect(find.text('XW Tool'), findsOneWidget);
    expect(find.text('工具箱'), findsOneWidget);
    expect(find.text('TTS 转录'), findsOneWidget);
    expect(find.text('gemini tts 生成'), findsOneWidget);
    expect(find.text('Gemini 图片生成'), findsOneWidget);
    expect(find.text('Flutter IPA 分析'), findsOneWidget);
    expect(find.text('Firebase Crash'), findsOneWidget);
    expect(find.text('Firebase dSYM 上传'), findsOneWidget);
    expect(find.text('ASR 时间戳'), findsOneWidget);
    expect(find.text('IPA 安装'), findsOneWidget);
    expect(find.byIcon(Icons.record_voice_over_rounded), findsOneWidget);

    await tester.drag(find.byType(GridView), const Offset(0, -260));
    await tester.pumpAndSettle();

    expect(find.text('IPA 提取'), findsOneWidget);
    expect(find.text('图片纠偏'), findsOneWidget);
    expect(find.text('视频模糊叠加'), findsOneWidget);
    expect(find.text('Apple SKU 查询'), findsNothing);
  });

  testWidgets('firebase crash page exposes mcp bridge controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Firebase Crash'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Firebase 配置'), findsOneWidget);
    expect(
      find.byKey(const Key('firebase_config_fixed_header')),
      findsOneWidget,
    );
    expect(find.text('Service Account JSON'), findsOneWidget);
    expect(find.text('Project ID'), findsOneWidget);
    expect(find.text('App ID'), findsOneWidget);
    expect(find.text('Crash 查询'), findsOneWidget);
    expect(find.text('Agent Bridge'), findsOneWidget);
    expect(find.text('拉取 Crash 记录'), findsOneWidget);
    expect(find.text('启动 MCP'), findsOneWidget);
    expect(find.text('复制 MCP 配置'), findsOneWidget);
  });

  testWidgets('firebase dsym upload page exposes upload controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Firebase dSYM 上传'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Firebase dSYM 上传'), findsWidgets);
    expect(find.text('upload-symbols'), findsOneWidget);
    expect(find.text('GoogleService-Info.plist'), findsOneWidget);
    expect(find.text('Firebase App ID'), findsOneWidget);
    expect(find.text('dSYM 路径'), findsOneWidget);
    expect(find.text('上传 dSYM'), findsOneWidget);
    expect(find.text('请求参数'), findsOneWidget);
  });

  testWidgets(
    'firebase dsym upload shows progress and a clear result summary',
    (WidgetTester tester) async {
      final service = _ControlledFirebaseDsymUploadService();
      await tester.pumpWidget(
        MaterialApp(home: FirebaseDsymUploadPage(service: service)),
      );
      await tester.pump();

      await tester.ensureVisible(find.text('上传 dSYM'));
      await tester.tap(find.text('上传 dSYM'));
      await tester.pump();

      expect(find.text('正在上传符号表'), findsOneWidget);
      expect(find.textContaining('已耗时'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      service.completeSuccess();
      await tester.pumpAndSettle();

      expect(find.text('上传成功'), findsWidgets);
      expect(find.text('退出码 0'), findsOneWidget);
      expect(find.text('详细日志'), findsOneWidget);
      expect(find.textContaining('uploaded from test'), findsNothing);

      await tester.ensureVisible(find.text('详细日志'));
      await tester.tap(find.text('详细日志'));
      await tester.pumpAndSettle();
      expect(find.textContaining('uploaded from test'), findsOneWidget);
    },
  );

  testWidgets(
    'ipa resign page exposes certificate folder and target controls',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: IpaResignPage(autoLoadMetadata: false)),
      );
      await tester.pump();

      expect(find.text('证书目录'), findsOneWidget);
      expect(find.text('Target 列表'), findsOneWidget);
      expect(find.text('扫描 Target'), findsOneWidget);
      expect(find.text('P12 密码'), findsOneWidget);
      expect(find.text('新 App 名称'), findsOneWidget);
    },
  );

  testWidgets('gemini image page exposes generation and editing controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gemini 图片生成'));
    await tester.pumpAndSettle();

    expect(find.text('Gemini 图片生成'), findsWidgets);
    expect(find.text('提示词'), findsOneWidget);
    expect(find.text('原图编辑'), findsOneWidget);
    expect(find.text('生成图片'), findsOneWidget);
    expect(find.text('Gemini API Key'), findsOneWidget);
  });

  testWidgets('flutter ipa analysis page exposes version controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Flutter IPA 分析'));
    await tester.pumpAndSettle();

    expect(find.text('Flutter IPA 分析'), findsWidgets);
    expect(find.text('IPA 文件'), findsOneWidget);
    expect(find.text('Flutter 版本'), findsWidgets);
    expect(find.text('自动识别'), findsOneWidget);
    expect(find.text('手动指定'), findsOneWidget);
    expect(find.text('分析并归档'), findsOneWidget);
  });

  testWidgets('tts submit button does not include a fixed audio format', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('TTS 转录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('生成'), findsOneWidget);
    expect(find.text('生成 WAV'), findsNothing);
    expect(find.text('语音配置'), findsOneWidget);
    expect(find.text('导入'), findsOneWidget);
  });

  testWidgets(
    'configurator ipa extraction page exposes cache and output controls',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ConfiguratorIpaExtractPage()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Apple Configurator IPA 提取'), findsOneWidget);
      expect(find.text('缓存目录'), findsOneWidget);
      expect(find.text('输出目录'), findsOneWidget);
      expect(find.text('扫描一次'), findsOneWidget);
      expect(find.text('开始监听'), findsOneWidget);
    },
  );

  testWidgets('image deskew page exposes document scan controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    final deskewEntry = find.text('图片纠偏');
    await tester.drag(find.byType(GridView), const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(deskewEntry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('图片纠偏'), findsWidgets);
    expect(find.text('图片路径'), findsOneWidget);
    expect(find.text('输出路径'), findsOneWidget);
    expect(find.text('文档透视校正'), findsOneWidget);
    expect(find.text('Vision 矩形检测'), findsOneWidget);
    expect(find.text('四点透视校正'), findsOneWidget);
    expect(find.text('开始纠偏'), findsOneWidget);
  });

  testWidgets('tts page separates remote voices from system tts voices', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('TTS 转录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('生成引擎'), findsOneWidget);
    expect(find.text('远端 TTS'), findsOneWidget);
    expect(find.text('系统 TTS'), findsOneWidget);
    expect(find.text('语音配置'), findsOneWidget);

    await tester.tap(find.text('系统 TTS'));
    await tester.pumpAndSettle();

    expect(find.text('系统音色'), findsOneWidget);
    expect(find.text('语音配置'), findsNothing);
    expect(find.text('JSON 配置路径'), findsNothing);
  });

  testWidgets(
    'tts file input mode imports a text file instead of manual path',
    (WidgetTester tester) async {
      await tester.pumpWidget(const XwToolApp());
      await tester.pump(const Duration(milliseconds: 4000));
      await tester.pumpAndSettle();

      await tester.tap(find.text('TTS 转录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('文本文件'));
      await tester.pumpAndSettle();

      expect(find.text('选择文本文件'), findsOneWidget);
      expect(find.text('未选择文件'), findsOneWidget);
      expect(find.text('本地文本文件路径'), findsNothing);
    },
  );

  testWidgets('tts page leaves langCode empty for automatic language', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('TTS 转录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('langCode'), findsOneWidget);
    expect(find.text('en-US'), findsNothing);
    expect(find.text('留空则自动判断'), findsOneWidget);
  });

  testWidgets('gemini tts asks for an api key without exposing a bundled key', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('gemini tts 生成'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Gemini API Key'), findsOneWidget);
    expect(find.textContaining('GEMINI_TTS_API_KEY'), findsOneWidget);
  });

  testWidgets('gemini tts exposes optional base url field', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('gemini tts 生成'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Base URL'), findsOneWidget);
    expect(find.text('留空则使用 Google 官方 API；中转地址填根路径'), findsOneWidget);
  });

  testWidgets('gemini tts leaves langCode empty for automatic language', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('gemini tts 生成'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('langCode'), findsOneWidget);
    expect(find.text('en-US'), findsNothing);
    expect(find.text('留空则自动判断'), findsOneWidget);
  });

  testWidgets('voice selector displays identifier name and gender', (
    WidgetTester tester,
  ) async {
    final voices = parseVoiceOptions(voiceConfigJson);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VoiceSelector(
            enabled: true,
            options: voices,
            selectedIdentifier: 'Achernar',
            onChanged: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Achernar'), findsOneWidget);
    expect(find.text('Sunny'), findsOneWidget);
    expect(find.text('Female'), findsOneWidget);
  });

  test('maps audio mime types to output file extensions', () {
    expect(audioExtensionForMimeType('audio/wav'), 'wav');
    expect(audioExtensionForMimeType('audio/x-wav'), 'wav');
    expect(audioExtensionForMimeType('audio/mpeg'), 'mp3');
    expect(audioExtensionForMimeType('audio/mp4'), 'm4a');
    expect(audioExtensionForMimeType('audio/aac'), 'aac');
    expect(audioExtensionForMimeType('application/octet-stream'), 'bin');
  });

  test('parses voice options from config json', () {
    final voices = parseVoiceOptions(voiceConfigJson);

    expect(voices, hasLength(2));
    expect(voices.first.identifier, 'Achernar');
    expect(voices.first.displayName, 'Sunny');
    expect(voices.first.gender, 'Female');
  });

  test('encodes tts json body without truncating long text', () {
    final text = List.generate(160, (index) => '第$index段文本').join('\n');
    final body = encodeTtsJsonPayload({'la_text': text});
    final decoded = jsonDecode(utf8.decode(body));

    expect(decoded['la_text'], text);
    expect(body.length, utf8.encode(jsonEncode({'la_text': text})).length);
  });

  test('formats tts request parameters for inspection', () {
    final output = formatTtsRequestParameters(
      content: 'hello world',
      voice: 'Sulafat',
      langCode: 'en-US',
    );

    expect(output, contains('内容:'));
    expect(output, contains('hello world'));
    expect(output, contains('音色: Sulafat'));
    expect(output, contains('langCode: en-US'));
  });

  test('formats empty tts langCode as automatic', () {
    final output = formatTtsRequestParameters(
      content: 'hello world',
      voice: 'Sulafat',
      langCode: '',
    );

    expect(output, contains('langCode: 自动'));
  });

  test('omits remote tts la_langCode when langCode is empty', () {
    final payload = buildRemoteTtsRequestPayload(
      content: 'hello world',
      voice: 'Sulafat',
      langCode: '',
    );

    expect(payload['la_text'], 'hello world');
    expect(payload['la_voiceName'], 'Sulafat');
    expect(payload.containsKey('la_langCode'), isFalse);
  });

  test('adds remote tts la_langCode when langCode is present', () {
    final payload = buildRemoteTtsRequestPayload(
      content: 'hello world',
      voice: 'Sulafat',
      langCode: 'zh-CN',
    );

    expect(payload['la_langCode'], 'zh-CN');
  });

  test('parses macos say voice list rows', () {
    final voice = parseSystemVoiceOption(
      'Samantha            en_US    # Hello! My name is Samantha.',
    );

    expect(voice?.name, 'Samantha');
    expect(voice?.languageCode, 'en_US');
    expect(voice?.sample, 'Hello! My name is Samantha.');
  });

  test('formats system tts request parameters for inspection', () {
    final output = formatSystemTtsRequestParameters(
      content: 'hello system',
      voice: 'Samantha',
      voiceLanguage: 'en_US',
      langCode: 'en-US',
    );

    expect(output, contains('引擎: macOS system say'));
    expect(output, contains('内容:'));
    expect(output, contains('hello system'));
    expect(output, contains('系统音色: Samantha'));
    expect(output, contains('系统音色语言: en_US'));
    expect(output, contains('langCode: en-US'));
  });

  test('system tts output file name uses mp3 extension', () {
    final fileName = systemTtsOutputFileName(DateTime(2026, 6, 29, 10, 11, 12));

    expect(fileName, 'system-tts-output-20260629_101112.mp3');
  });

  test('system tts output file name supports aiff fallback extension', () {
    final fileName = systemTtsOutputFileName(
      DateTime(2026, 6, 29, 10, 11, 12),
      extension: 'aiff',
    );

    expect(fileName, 'system-tts-output-20260629_101112.aiff');
  });

  test('builds system tts ffmpeg kit mp3 command', () {
    final command = buildSystemTtsFfmpegKitMp3Command(
      inputPath: '/tmp/system tts.aiff',
      outputPath: '/Users/me/Desktop/system tts.mp3',
    );

    expect(command, contains('libmp3lame'));
    expect(command, contains("'/tmp/system tts.aiff'"));
    expect(command, contains("'/Users/me/Desktop/system tts.mp3'"));
  });

  test('groups system voices by language code', () {
    final grouped = groupSystemVoicesByLanguage([
      const SystemVoiceOption(
        name: 'Tingting',
        languageCode: 'zh_CN',
        sample: '你好',
      ),
      const SystemVoiceOption(
        name: 'Samantha',
        languageCode: 'en_US',
        sample: 'Hello',
      ),
      const SystemVoiceOption(
        name: 'Fred',
        languageCode: 'en_US',
        sample: 'Hello',
      ),
    ]);

    expect(grouped.keys, ['en_US', 'zh_CN']);
    expect(grouped['en_US']?.map((voice) => voice.name), ['Fred', 'Samantha']);
    expect(grouped['zh_CN']?.single.name, 'Tingting');
  });

  test('filters system voices by fuzzy text match', () {
    final voices = [
      const SystemVoiceOption(
        name: 'Tingting',
        languageCode: 'zh_CN',
        sample: '你好',
      ),
      const SystemVoiceOption(
        name: 'Samantha',
        languageCode: 'en_US',
        sample: 'Hello world',
      ),
      const SystemVoiceOption(
        name: 'Sinji',
        languageCode: 'zh_HK',
        sample: '你好！我叫善怡。',
      ),
    ];

    expect(filterSystemVoices(voices, 'sam').map((voice) => voice.name), [
      'Samantha',
    ]);
    expect(filterSystemVoices(voices, 'zh').map((voice) => voice.name), [
      'Tingting',
      'Sinji',
    ]);
    expect(filterSystemVoices(voices, '善怡').map((voice) => voice.name), [
      'Sinji',
    ]);
  });

  test('builds gemini tts request payload from script protocol', () {
    final payload = buildGeminiTtsRequestPayload(
      content: 'hello Gemini',
      voice: 'Kore',
      langCode: 'zh-CN',
    );

    expect(payload['contents'], [
      {
        'parts': [
          {'text': 'hello Gemini'},
        ],
      },
    ]);
    final generationConfig = payload['generationConfig'] as Map;
    expect(generationConfig['responseModalities'], ['AUDIO']);
    expect(generationConfig['speechConfig'], {
      'languageCode': 'zh-CN',
      'voiceConfig': {
        'prebuiltVoiceConfig': {'voiceName': 'Kore'},
      },
    });
  });

  test('builds gemini image interactions payload with an edit image', () {
    final payload = buildGeminiImageRequestPayload(
      prompt: '将背景替换为纯白色',
      images: const [GeminiImageInput(data: 'aGVsbG8=', mimeType: 'image/png')],
      aspectRatio: '16:9',
      outputMimeType: 'image/jpeg',
      previousInteractionId: 'interaction-123',
    );

    expect(payload['model'], geminiImageDefaultModel);
    expect(payload['input'], [
      {'type': 'text', 'text': '将背景替换为纯白色'},
      {'type': 'image', 'mime_type': 'image/png', 'data': 'aGVsbG8='},
    ]);
    expect(payload['previous_interaction_id'], 'interaction-123');
    expect(payload['response_format'], {
      'type': 'image',
      'mime_type': 'image/jpeg',
      'aspect_ratio': '16:9',
      'image_size': '1K',
    });
  });

  test('detects Flutter version candidates from App framework bytes', () {
    final versions = detectFlutterVersionsFromBinary(
      Uint8List.fromList(
        latin1.encode('prefix Flutter 3.24.5 stable flutter 3.22.1 suffix'),
      ),
    );

    expect(versions, ['3.24.5', '3.22.1']);
  });

  test('uses manual Flutter version ahead of automatic detection', () {
    expect(
      resolveFlutterIpaVersion(
        manuallySelectedVersion: '3.27.0',
        detectedVersions: const ['3.24.5'],
      ),
      '3.27.0',
    );
    expect(
      resolveFlutterIpaVersion(
        manuallySelectedVersion: '',
        detectedVersions: const ['3.24.5'],
      ),
      '3.24.5',
    );
  });

  test('flutter ipa analysis archives the source IPA and report', () async {
    final temp = await Directory.systemTemp.createTemp('xwtool-flutter-ipa-');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final input = File('${temp.path}/sample.ipa');
    final output = Directory('${temp.path}/output');
    final ipa = archive.Archive()
      ..addFile(
        archive.ArchiveFile.string(
          'Payload/Example.app/Frameworks/App.framework/App',
          'release Flutter 3.24.5 stable',
        ),
      );
    await input.writeAsBytes(archive.ZipEncoder().encode(ipa));

    final result = await FlutterIpaAnalysisService().analyzeAndArchive(
      ipaPath: input.path,
      outputDirectory: output.path,
      manuallySelectedVersion: '3.27.0',
    );

    expect(result.detectedFlutterVersions, ['3.24.5']);
    expect(result.selectedFlutterVersion, '3.27.0');
    expect(await File(result.archivedIpaPath).exists(), isTrue);
    final report =
        jsonDecode(await File(result.reportPath).readAsString()) as Map;
    expect(report['ipaModified'], isFalse);
    expect(report['selectedFlutterVersion'], '3.27.0');
  });

  test('builds gemini interactions uri with a custom base url', () {
    expect(
      buildGeminiInteractionsUri(baseUrl: 'https://proxy.example.com/gemini/'),
      Uri.parse('https://proxy.example.com/gemini/v1beta/interactions'),
    );
  });

  test('resolves generic Gemini image api key before legacy tts key', () {
    expect(
      resolveGeminiImageApiKey('', const {
        geminiImageApiKeyEnvironmentVariable: 'generic-key',
        geminiTtsApiKeyEnvironmentVariable: 'legacy-key',
      }),
      'generic-key',
    );
  });

  test('parses Gemini interactions output image', () {
    final image = parseGeminiImageOutput({
      'id': 'interaction-123',
      'steps': [
        {
          'type': 'model_output',
          'content': [
            {'type': 'text', 'text': '图片已生成'},
            {'type': 'image', 'data': 'aGVsbG8=', 'mime_type': 'image/jpeg'},
          ],
        },
      ],
    });

    expect(image, isNotNull);
    expect(image!.interactionId, 'interaction-123');
    expect(image.data, 'aGVsbG8=');
    expect(image.mimeType, 'image/jpeg');
  });

  test('omits gemini languageCode when langCode is empty', () {
    final payload = buildGeminiTtsRequestPayload(
      content: 'hello Gemini',
      voice: 'Kore',
      langCode: '',
    );

    final generationConfig = payload['generationConfig'] as Map;
    final speechConfig = generationConfig['speechConfig'] as Map;
    expect(speechConfig.containsKey('languageCode'), isFalse);
    expect(speechConfig['voiceConfig'], {
      'prebuiltVoiceConfig': {'voiceName': 'Kore'},
    });
  });

  test('wraps gemini pcm audio into wav bytes', () {
    final wav = wavBytesFromPcm16(Uint8List.fromList([0, 0, 255, 127]));

    expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
    expect(ascii.decode(wav.sublist(12, 16)), 'fmt ');
    expect(ascii.decode(wav.sublist(36, 40)), 'data');
    expect(wav.length, 48);
  });

  test('formats gemini request parameters for inspection', () {
    final output = formatGeminiTtsRequestParameters(
      content: 'hello Gemini',
      voice: 'Kore',
      langCode: 'en-US',
      model: 'gemini-2.5-flash-preview-tts',
      baseUrl: '',
    );

    expect(output, contains('内容:'));
    expect(output, contains('hello Gemini'));
    expect(output, contains('音色: Kore'));
    expect(output, contains('langCode: en-US'));
    expect(output, contains('模型: gemini-2.5-flash-preview-tts'));
  });

  test('resolves gemini api key from user input before environment', () {
    final apiKey = resolveGeminiApiKey('manual-key', const {
      geminiTtsApiKeyEnvironmentVariable: 'env-key',
    });

    expect(apiKey, 'manual-key');
  });

  test('resolves gemini api key from environment when user input is empty', () {
    final apiKey = resolveGeminiApiKey('  ', const {
      geminiTtsApiKeyEnvironmentVariable: 'env-key',
    });

    expect(apiKey, 'env-key');
  });

  test('requires gemini api key when user input and environment are empty', () {
    expect(
      () => resolveGeminiApiKey('', const {}),
      throwsA(isA<FormatException>()),
    );
  });

  test('builds default gemini generate content uri', () {
    final uri = buildGeminiGenerateContentUri(
      model: 'gemini-2.5-flash-preview-tts',
      apiKey: 'key value',
      baseUrl: '',
    );

    expect(
      uri.toString(),
      'https://generativelanguage.googleapis.com/v1beta/models/'
      'gemini-2.5-flash-preview-tts:generateContent?key=key+value',
    );
  });

  test('builds custom gemini generate content uri from base url', () {
    final uri = buildGeminiGenerateContentUri(
      model: 'gemini-2.5-flash-preview-tts',
      apiKey: 'k',
      baseUrl: 'https://proxy.example.com/gemini/',
    );

    expect(
      uri.toString(),
      'https://proxy.example.com/gemini/v1beta/models/'
      'gemini-2.5-flash-preview-tts:generateContent?key=k',
    );
  });

  test('voice config picker does not grey out json files', () {
    final script = voiceConfigPickerScript();

    expect(script, contains('choose file with prompt'));
    expect(script, isNot(contains('of type {"json"}')));
  });

  test('firebase service account picker does not grey out json files', () {
    final script = firebaseServiceAccountPickerScript();

    expect(script, contains('choose file with prompt'));
    expect(script, isNot(contains('of type')));
  });

  test('parses firebase service account json', () {
    final credential = parseFirebaseServiceAccountJson(
      firebaseServiceAccountJson,
    );

    expect(credential.projectId, 'demo-project');
    expect(
      credential.clientEmail,
      'firebase-adminsdk@example.iam.gserviceaccount.com',
    );
    expect(credential.privateKeyId, 'private-key-id-123456789');
  });

  test('builds firebase crashlytics rest uris', () {
    final reports = buildFirebaseCrashReportsListUri(
      projectId: 'demo-project',
      appId: '1:123:ios:abc',
    );
    final issue = buildFirebaseCrashIssueGetUri(
      issueName: 'projects/demo-project/apps/1:123:ios:abc/issues/issue-1',
    );
    final events = buildFirebaseCrashEventsListUri(
      projectId: 'demo-project',
      appId: '1:123:ios:abc',
      issueId: 'issue-1',
      pageSize: 5,
    );

    expect(reports.host, 'firebasecrashlytics.googleapis.com');
    expect(
      reports.path,
      '/v1alpha/projects/demo-project/apps/1:123:ios:abc/reports',
    );
    expect(reports.queryParameters, isEmpty);
    expect(
      issue.path,
      '/v1alpha/projects/demo-project/apps/1:123:ios:abc/issues/issue-1',
    );
    expect(events.queryParameters['pageSize'], '5');
    expect(events.queryParameters['filter'], isNull);
    expect(events.queryParameters['filter.issue.id'], 'issue-1');
  });

  test('flattens firebase crash report filter json into query parameters', () {
    final report = buildFirebaseCrashReportGetUri(
      reportName: 'projects/demo-project/apps/1:123:ios:abc/reports/topIssues',
      filterJson: '{"issue":{"id":"issue-1","state":"OPEN"}}',
    );

    expect(report.queryParameters['filter'], isNull);
    expect(report.queryParameters['filter.issue.id'], 'issue-1');
    expect(report.queryParameters['filter.issue.state'], 'OPEN');
  });

  test('builds firebase ios apps list uri', () {
    final uri = buildFirebaseIosAppsListUri(
      projectId: 'demo-project',
      pageSize: 50,
    );

    expect(uri.host, 'firebase.googleapis.com');
    expect(uri.path, '/v1beta1/projects/demo-project/iosApps');
    expect(uri.queryParameters['pageSize'], '50');
    expect(uri.queryParameters['showDeleted'], 'false');
  });

  test('parses firebase ios apps and selects single app id', () {
    final app = FirebaseAppOption.fromJson({
      'name': 'projects/demo-project/iosApps/1:123:ios:abc',
      'appId': '1:123:ios:abc',
      'displayName': 'FindMy365',
      'bundleId': 'com.findmy365.app',
      'state': 'ACTIVE',
    });

    expect(app.appId, '1:123:ios:abc');
    expect(app.label, 'FindMy365 · com.findmy365.app');
    expect(
      selectDefaultFirebaseAppId([app], currentAppId: ''),
      '1:123:ios:abc',
    );
    expect(
      selectDefaultFirebaseAppId([
        app,
        FirebaseAppOption.fromJson({
          'appId': '1:123:ios:def',
          'displayName': 'Another',
          'bundleId': 'com.example.another',
        }),
      ], currentAppId: ''),
      '1:123:ios:abc',
    );
  });

  test('parses firebase crash records from report groups', () {
    final records = parseFirebaseCrashRecordsFromReport({
      'name': 'projects/demo-project/apps/1:123:ios:abc/reports/topIssues',
      'groups': [
        {
          'issue': {
            'id': 'issue-1',
            'title': 'RunnerViewController.viewDidLoad()',
            'subtitle': 'Fatal signal 11',
            'errorType': 'FATAL',
            'state': 'OPEN',
          },
          'intervals': [
            {
              'eventsCount': '7',
              'impactedUsersCount': '3',
              'sessionsCount': '6',
            },
          ],
        },
      ],
    });

    expect(records, hasLength(1));
    expect(records.single.issueId, 'issue-1');
    expect(
      records.single.issueName,
      'projects/demo-project/apps/1:123:ios:abc/issues/issue-1',
    );
    expect(records.single.eventsCount, 7);
    expect(records.single.impactedUsersCount, 3);
  });

  test('parses firebase event app version from nested version object', () {
    final event = FirebaseCrashEvent.fromJson({
      'eventId': 'event-1',
      'version': {'displayVersion': '1.2.3', 'buildVersion': '456'},
    });

    expect(event.appVersion, '1.2.3 (456)');
  });

  test('auto crash record scan skips reports that require issue filters', () {
    expect(
      shouldScanFirebaseCrashReportForRecords(
        FirebaseCrashReport.fromJson({
          'name': 'projects/demo/apps/app/reports/topIssues',
          'displayName': 'Top issues',
        }),
      ),
      isTrue,
    );
    expect(
      shouldScanFirebaseCrashReportForRecords(
        FirebaseCrashReport.fromJson({
          'name': 'projects/demo/apps/app/reports/topVariants',
          'displayName': 'Top variants',
        }),
      ),
      isFalse,
    );
  });

  testWidgets('firebase crash records render as readable output cards', (
    WidgetTester tester,
  ) async {
    final record = FirebaseCrashRecord(
      issueId: 'issue-1',
      issueName: 'projects/demo/apps/app/issues/issue-1',
      title: 'RunnerViewController.viewDidLoad()',
      subtitle: 'Fatal signal 11',
      errorType: 'FATAL',
      state: 'OPEN',
      eventsCount: 7,
      impactedUsersCount: 3,
      sessionsCount: 6,
      raw: const {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FirebaseCrashRecordList(
            records: [record],
            onSelectIssue: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Crash 记录'), findsOneWidget);
    expect(find.text('1 个 Issue'), findsOneWidget);
    expect(find.text('RunnerViewController.viewDidLoad()'), findsOneWidget);
    expect(find.text('Fatal signal 11'), findsOneWidget);
    expect(find.text('7 events'), findsWidgets);
    expect(find.text('3 users'), findsWidgets);
    expect(find.text('OPEN'), findsOneWidget);
    expect(find.text('使用 Issue'), findsOneWidget);
  });

  testWidgets('firebase crash record opens a stack detail page', (
    WidgetTester tester,
  ) async {
    final record = FirebaseCrashRecord(
      issueId: 'issue-1',
      issueName: 'projects/demo/apps/app/issues/issue-1',
      title: 'RunnerViewController.viewDidLoad()',
      subtitle: 'Fatal signal 11',
      errorType: 'FATAL',
      state: 'OPEN',
      eventsCount: 7,
      impactedUsersCount: 3,
      sessionsCount: 6,
      raw: const {
        'issue': {'id': 'issue-1'},
        'threads': [
          {
            'name': 'main',
            'frames': [
              {
                'symbol': 'RunnerViewController.viewDidLoad()',
                'file': 'RunnerViewController.swift',
                'line': 42,
              },
              {
                'symbol': 'UIApplicationMain',
                'library': 'UIKitCore',
                'address': '0x0000000180000000',
              },
            ],
          },
        ],
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FirebaseCrashRecordList(
            records: [record],
            onSelectIssue: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('查看详情'));
    await tester.pumpAndSettle();

    expect(find.text('Crash 详情'), findsOneWidget);
    expect(find.text('堆栈'), findsOneWidget);
    expect(find.text('RunnerViewController.viewDidLoad()'), findsWidgets);
    expect(find.text('RunnerViewController.swift:42'), findsOneWidget);
    expect(find.text('UIApplicationMain'), findsOneWidget);
    expect(find.text('原始 JSON'), findsOneWidget);
  });

  testWidgets('firebase crash detail fetches event stack when report lacks it', (
    WidgetTester tester,
  ) async {
    const record = FirebaseCrashRecord(
      issueId: '67b35f744c13d5075b7dc16436918b19',
      issueName:
          'projects/xuanwu-1e7ac/apps/1:718659840485:ios:134238dfc9d993070e670c/issues/67b35f744c13d5075b7dc16436918b19',
      title: 'RunnerViewController.viewDidLoad()',
      subtitle: 'Fatal signal 11',
      errorType: 'FATAL',
      state: 'OPEN',
      eventsCount: 7,
      impactedUsersCount: 3,
      sessionsCount: 6,
      raw: {'id': '67b35f744c13d5075b7dc16436918b19'},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: FirebaseCrashDetailPage(
          record: record,
          service: _EventStackFirebaseCrashService(),
          projectId: 'xuanwu-1e7ac',
          appId: '1:718659840485:ios:134238dfc9d993070e670c',
        ),
      ),
    );

    expect(find.text('加载事件堆栈中'), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.text('堆栈'), findsOneWidget);
    expect(find.text('崩溃事件'), findsOneWidget);
    expect(find.text('d6d37ebfe22b42b4a2ddc442b7656974'), findsOneWidget);
    expect(find.text('Davinci.CameraViewController.capture()'), findsOneWidget);
    expect(find.text('CameraViewController.swift:88'), findsOneWidget);
  });

  testWidgets('firebase crash output sits on the right on wide windows', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: FirebaseCrashPage(service: _OutputFirebaseCrashService()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('firebase_crash_project_id')),
      'demo-project',
    );
    await tester.enterText(
      find.byKey(const Key('firebase_crash_app_id')),
      '1:123:ios:abc',
    );
    await tester.tap(find.text('拉取 Crash 记录'));
    await tester.pumpAndSettle();

    final queryLeft = tester.getTopLeft(find.text('Crash 查询')).dx;
    final outputLeft = tester.getTopLeft(find.text('输出')).dx;
    final outputTop = tester.getTopLeft(find.text('输出')).dy;
    final queryTop = tester.getTopLeft(find.text('Crash 查询')).dy;

    expect(outputLeft, greaterThan(queryLeft));
    expect((outputTop - queryTop).abs(), lessThan(24));
  });

  testWidgets('starting firebase crash mcp preserves existing crash output', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: FirebaseCrashPage(service: _OutputFirebaseCrashService()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('firebase_crash_project_id')),
      'demo-project',
    );
    await tester.enterText(
      find.byKey(const Key('firebase_crash_app_id')),
      '1:123:ios:abc',
    );
    await tester.tap(find.text('拉取 Crash 记录'));
    await tester.pumpAndSettle();

    expect(find.text('RunnerViewController.viewDidLoad()'), findsOneWidget);
    expect(find.text('7 events'), findsWidgets);

    final startBridgeButton = find.text('启动 MCP');
    await tester.ensureVisible(startBridgeButton);
    await tester.tap(startBridgeButton);
    await tester.pumpAndSettle();

    expect(find.text('RunnerViewController.viewDidLoad()'), findsOneWidget);
    expect(find.text('7 events'), findsWidgets);
    expect(find.text('原始 JSON'), findsOneWidget);
  });

  test('firebase crash record cache round trips and expires', () {
    final now = DateTime(2026, 9, 9, 16, 20);
    final record = FirebaseCrashRecord(
      issueId: 'issue-1',
      issueName: 'projects/demo/apps/app/issues/issue-1',
      title: 'Fatal Exception',
      subtitle: 'Fatal signal 11',
      errorType: 'FATAL',
      state: 'OPEN',
      eventsCount: 7,
      impactedUsersCount: 3,
      sessionsCount: 6,
      raw: const {'id': 'issue-1'},
    );
    final cache = FirebaseCrashRecordCache(
      projectId: 'demo-project',
      appId: '1:123:ios:abc',
      cachedAt: now,
      records: [record],
      raw: const {'source': 'test'},
    );

    final parsed = FirebaseCrashRecordCache.fromJson(cache.toJson());

    expect(parsed.records.single.issueId, 'issue-1');
    expect(
      parsed.isFresh(
        projectId: 'demo-project',
        appId: '1:123:ios:abc',
        now: now.add(const Duration(minutes: 4)),
      ),
      isTrue,
    );
    expect(
      parsed.isFresh(
        projectId: 'demo-project',
        appId: '1:123:ios:abc',
        now: now.add(const Duration(minutes: 6)),
      ),
      isFalse,
    );
  });

  test('firebase crash context text includes readable crash records', () {
    final text = firebaseCrashContextText(
      issue: null,
      records: [
        FirebaseCrashRecord(
          issueId: 'issue-1',
          issueName: 'projects/demo/apps/app/issues/issue-1',
          title: 'RunnerViewController.viewDidLoad()',
          subtitle: 'Fatal signal 11',
          errorType: 'FATAL',
          state: 'OPEN',
          eventsCount: 7,
          impactedUsersCount: 3,
          sessionsCount: 6,
          raw: const {},
        ),
      ],
      events: const [],
      sourceHints: const [],
    );

    expect(text, contains('Crash Records:'));
    expect(text, contains('RunnerViewController.viewDidLoad()'));
    expect(text, contains('7 events'));
  });

  test('builds firebase dsym upload args with google service plist', () {
    final args = buildFirebaseDsymUploadArguments(
      const FirebaseDsymUploadConfig(
        uploadSymbolsPath: '/tmp/upload-symbols',
        googleServiceInfoPath: '/tmp/GoogleService-Info.plist',
        appId: '',
        platform: FirebaseDsymPlatform.ios,
        dsymPath: '/tmp/App dSYMs',
      ),
    );

    expect(args, [
      '-gsp',
      '/tmp/GoogleService-Info.plist',
      '-p',
      'ios',
      '--',
      '/tmp/App dSYMs',
    ]);
  });

  test('builds firebase dsym upload args with firebase app id', () {
    final args = buildFirebaseDsymUploadArguments(
      const FirebaseDsymUploadConfig(
        uploadSymbolsPath: '/tmp/upload-symbols',
        googleServiceInfoPath: '',
        appId: '1:123:ios:abc',
        platform: FirebaseDsymPlatform.ios,
        dsymPath: '/tmp/App.dSYM.zip',
      ),
    );

    expect(args, [
      '-ai',
      '1:123:ios:abc',
      '-p',
      'ios',
      '--',
      '/tmp/App.dSYM.zip',
    ]);
  });

  test('requires firebase dsym auth configuration', () {
    expect(
      () => buildFirebaseDsymUploadArguments(
        const FirebaseDsymUploadConfig(
          uploadSymbolsPath: '/tmp/upload-symbols',
          googleServiceInfoPath: '',
          appId: '',
          platform: FirebaseDsymPlatform.ios,
          dsymPath: '/tmp/App.dSYM',
        ),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('formats firebase dsym upload request parameters', () {
    final output = formatFirebaseDsymUploadRequestParameters(
      const FirebaseDsymUploadConfig(
        uploadSymbolsPath: '/tmp/upload-symbols',
        googleServiceInfoPath: '/tmp/GoogleService-Info.plist',
        appId: '',
        platform: FirebaseDsymPlatform.ios,
        dsymPath: '/tmp/App dSYMs',
      ),
    );

    expect(output, contains('认证方式: GoogleService-Info.plist'));
    expect(output, contains('平台: ios'));
    expect(output, contains('/tmp/App dSYMs'));
    expect(output, contains("'/tmp/App dSYMs'"));
  });

  test('infers firebase upload-symbols candidate paths from plist', () {
    final candidates = firebaseDsymUploadSymbolsCandidatePaths(
      googleServiceInfoPath: '/tmp/DemoApp/ios/Runner/GoogleService-Info.plist',
      dsymPath: '',
      currentDirectory: '/tmp/XWTool',
      home: '/Users/demo',
    );

    expect(
      candidates,
      contains('/tmp/DemoApp/ios/Pods/FirebaseCrashlytics/upload-symbols'),
    );
    expect(
      candidates,
      contains('/tmp/DemoApp/Pods/FirebaseCrashlytics/upload-symbols'),
    );
    expect(
      candidates,
      contains(
        '/Users/demo/Library/Developer/Xcode/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols',
      ),
    );
  });

  test('firebase dsym upload auto resolves upload-symbols path', () async {
    final root = await Directory.systemTemp.createTemp('xwtool_dsym_test_');
    addTearDown(() => root.delete(recursive: true));

    final uploadSymbols = File(
      '${root.path}/ios/Pods/FirebaseCrashlytics/upload-symbols',
    );
    await uploadSymbols.create(recursive: true);
    final googleServiceInfo = File(
      '${root.path}/ios/Runner/GoogleService-Info.plist',
    );
    await googleServiceInfo.create(recursive: true);
    final dsym = Directory('${root.path}/build/App.dSYM');
    await dsym.create(recursive: true);

    final service = FirebaseDsymUploadService(
      processRunner: (executable, arguments) async {
        expect(executable, '/bin/bash');
        expect(arguments.first, uploadSymbols.path);
        return ProcessResult(1001, 0, 'uploaded', '');
      },
    );

    final stages = <FirebaseDsymUploadStage>[];
    final result = await service.upload(
      FirebaseDsymUploadConfig(
        uploadSymbolsPath: '',
        googleServiceInfoPath: googleServiceInfo.path,
        appId: '',
        platform: FirebaseDsymPlatform.ios,
        dsymPath: dsym.path,
      ),
      onProgress: stages.add,
    );

    expect(result.config.uploadSymbolsPath, uploadSymbols.path);
    expect(result.stdout, 'uploaded');
    expect(stages, [
      FirebaseDsymUploadStage.preparing,
      FirebaseDsymUploadStage.validating,
      FirebaseDsymUploadStage.uploading,
    ]);
  });

  test('firebase dsym upload runs binary upload-symbols directly', () async {
    final root = await Directory.systemTemp.createTemp('xwtool_dsym_binary_');
    addTearDown(() => root.delete(recursive: true));

    final uploadSymbols = File('${root.path}/upload-symbols');
    await uploadSymbols.writeAsBytes([0xca, 0xfe, 0xba, 0xbe]);
    final googleServiceInfo = File('${root.path}/GoogleService-Info.plist');
    await googleServiceInfo.create();
    final dsym = Directory('${root.path}/App.dSYM');
    await dsym.create();

    final service = FirebaseDsymUploadService(
      processRunner: (executable, arguments) async {
        expect(executable, uploadSymbols.path);
        expect(arguments, [
          '-gsp',
          googleServiceInfo.path,
          '-p',
          'ios',
          '--',
          dsym.path,
        ]);
        return ProcessResult(1002, 0, 'uploaded', '');
      },
    );

    final result = await service.upload(
      FirebaseDsymUploadConfig(
        uploadSymbolsPath: uploadSymbols.path,
        googleServiceInfoPath: googleServiceInfo.path,
        appId: '',
        platform: FirebaseDsymPlatform.ios,
        dsymPath: dsym.path,
      ),
    );

    expect(result.commandPreview, startsWith("'${uploadSymbols.path}'"));
  });

  test('bundled firebase upload-symbols asset is available', () async {
    final data = await rootBundle.load(firebaseDsymUploadSymbolsAssetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    expect(bytes.length, greaterThan(1024));
    expect(bytes.take(4), [0xca, 0xfe, 0xba, 0xbe]);
  });

  test('firebase dsym upload falls back to bundled upload-symbols', () async {
    final root = await Directory.systemTemp.createTemp('xwtool_dsym_bundled_');
    addTearDown(() => root.delete(recursive: true));

    final googleServiceInfo = File('${root.path}/GoogleService-Info.plist');
    await googleServiceInfo.create();
    final dsym = Directory('${root.path}/App.dSYM');
    await dsym.create();
    final supportDirectory = '${root.path}/support';

    final service = FirebaseDsymUploadService(
      assetLoader: (assetPath) async {
        expect(assetPath, firebaseDsymUploadSymbolsAssetPath);
        return ByteData.sublistView(
          Uint8List.fromList([0xca, 0xfe, 0xba, 0xbe]),
        );
      },
      supportDirectoryPathProvider: () => supportDirectory,
      processRunner: (executable, arguments) async {
        expect(
          executable,
          '$supportDirectory/FirebaseCrashlytics/upload-symbols',
        );
        expect(arguments[arguments.length - 2], '--');
        expect(arguments.last, dsym.path);
        return ProcessResult(1003, 0, 'uploaded with bundled tool', '');
      },
    );

    final result = await service.upload(
      FirebaseDsymUploadConfig(
        uploadSymbolsPath: '',
        googleServiceInfoPath: googleServiceInfo.path,
        appId: '',
        platform: FirebaseDsymPlatform.ios,
        dsymPath: dsym.path,
      ),
    );

    expect(await File(result.config.uploadSymbolsPath).exists(), isTrue);
    expect(result.stdout, 'uploaded with bundled tool');
  });

  test('firebase dsym upload summary uses actual executed command preview', () {
    final summary = formatFirebaseDsymUploadSummary(
      FirebaseDsymUploadResult(
        config: const FirebaseDsymUploadConfig(
          uploadSymbolsPath: '/tmp/upload-symbols',
          googleServiceInfoPath: '/tmp/GoogleService-Info.plist',
          appId: '',
          platform: FirebaseDsymPlatform.ios,
          dsymPath: '/tmp/App.dSYM',
        ),
        commandPreview:
            "'/tmp/upload-symbols' '-gsp' '/tmp/GoogleService-Info.plist' '-p' 'ios' '--' '/tmp/App.dSYM'",
        stdout: '',
        stderr: '',
        exitCode: 0,
        completedAt: DateTime(2026, 9, 10, 14, 35),
      ),
    );

    expect(summary, contains("命令:\n'/tmp/upload-symbols'"));
    expect(summary, isNot(contains('/bin/bash')));
  });

  test(
    'firebase crash mcp uses cache by default and refreshes on demand',
    () async {
      final source = _RecordingFirebaseCrashDataSource();
      final bridge = FirebaseCrashMcpBridge(source);

      await bridge.handleJsonRpc({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {
          'name': 'firebase_crash_list_records',
          'arguments': {'projectId': 'demo-project', 'appId': '1:123:ios:abc'},
        },
      });
      await bridge.handleJsonRpc({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'tools/call',
        'params': {
          'name': 'firebase_crash_list_records',
          'arguments': {
            'projectId': 'demo-project',
            'appId': '1:123:ios:abc',
            'forceRefresh': true,
          },
        },
      });

      expect(source.forceRefreshValues, [false, true]);
    },
  );

  test('firebase crash mcp lists tools', () async {
    final bridge = FirebaseCrashMcpBridge(_FakeFirebaseCrashDataSource());
    final response = await bridge.handleJsonRpc({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'tools/list',
    });

    final result = response['result'] as Map;
    final tools = result['tools'] as List;
    expect(
      tools.map((tool) => (tool as Map)['name']),
      contains('firebase_crash_list_records'),
    );
    expect(
      tools.map((tool) => (tool as Map)['name']),
      contains('firebase_crash_build_bugfix_context'),
    );
  });

  test('firebase crash mcp returns structured bugfix context', () async {
    final bridge = FirebaseCrashMcpBridge(_FakeFirebaseCrashDataSource());
    final response = await bridge.handleJsonRpc({
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'tools/call',
      'params': {
        'name': 'firebase_crash_build_bugfix_context',
        'arguments': {'projectId': 'demo-project', 'appId': '1:123:ios:abc'},
      },
    });

    final result = response['result'] as Map;
    final structured = result['structuredContent'] as Map;
    expect(structured['contextText'], contains('Firebase Crash Context'));
  });

  test('text file picker does not grey out selectable files', () {
    final script = textFilePickerScript();

    expect(script, contains('choose file with prompt'));
    expect(script, isNot(contains('of type')));
  });

  test('ipa picker does not grey out selectable packages', () {
    final script = ipaPickerScript();

    expect(script, contains('choose file with prompt'));
    expect(script, isNot(contains('of type')));
  });

  test(
    'ipa resign reads process output with malformed-tolerant utf8',
    () async {
      Encoding? capturedStdoutEncoding;
      Encoding? capturedStderrEncoding;
      final service = IpaResignService(
        processRunner:
            (
              executable,
              arguments, {
              String? workingDirectory,
              Encoding? stdoutEncoding,
              Encoding? stderrEncoding,
            }) async {
              capturedStdoutEncoding = stdoutEncoding;
              capturedStderrEncoding = stderrEncoding;
              return ProcessResult(
                1,
                0,
                '  1) 42186D5975AA742FF53B92FF930909B1F773BEBE '
                    '"Apple Development: Example"\n',
                '',
              );
            },
      );

      final identities = await service.loadSigningIdentities();

      expect(identities, hasLength(1));
      expect(capturedStdoutEncoding, isA<Utf8Codec>());
      expect(capturedStderrEncoding, isA<Utf8Codec>());
      expect(
        capturedStdoutEncoding!.decode(const [0x80]),
        contains('\u{FFFD}'),
      );
      expect(
        capturedStderrEncoding!.decode(const [0x80]),
        contains('\u{FFFD}'),
      );
    },
  );

  test('ipa resign target inspection lists removable app targets', () async {
    final temp = await Directory.systemTemp.createTemp('xwtool_resign_scan_');
    addTearDown(() => temp.delete(recursive: true));
    final ipa = File('${temp.path}/sample.ipa');
    final archiveFile = archive.Archive()
      ..addFile(
        archive.ArchiveFile.string('Payload/Runner.app/Info.plist', '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleDisplayName</key><string>Runner</string>
  <key>CFBundleIdentifier</key><string>com.example.runner</string>
  <key>CFBundleExecutable</key><string>Runner</string>
</dict></plist>
'''),
      )
      ..addFile(
        archive.ArchiveFile.string(
          'Payload/Runner.app/PlugIns/Share.appex/Info.plist',
          '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleDisplayName</key><string>Share</string>
  <key>CFBundleIdentifier</key><string>com.example.runner.Share</string>
  <key>CFBundleExecutable</key><string>Share</string>
</dict></plist>
''',
        ),
      );
    await ipa.writeAsBytes(archive.ZipEncoder().encode(archiveFile));

    final targets = await IpaResignService().inspectTargets(ipa.path);

    expect(targets.map((target) => target.id), [
      'Payload/Runner.app',
      'Payload/Runner.app/PlugIns/Share.appex',
    ]);
    expect(targets.first.isMain, isTrue);
    expect(targets.first.canRemove, isFalse);
    expect(targets.last.canRemove, isTrue);
    expect(targets.last.kindLabel, 'Extension');
    expect(targets.last.bundleId, 'com.example.runner.Share');
  });

  test(
    'ipa resign loads p12 and profiles from certificate directory',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'xwtool_resign_certs_',
      );
      addTearDown(() => temp.delete(recursive: true));
      await File('${temp.path}/说明.txt').writeAsString('P12证书密码：113113');
      await File('${temp.path}/dev.p12').writeAsBytes([1, 2, 3]);
      final profile = File('${temp.path}/dev_share.mobileprovision');
      await profile.writeAsBytes([4, 5, 6]);
      final service = IpaResignService(
        processRunner:
            (
              executable,
              arguments, {
              String? workingDirectory,
              Encoding? stdoutEncoding,
              Encoding? stderrEncoding,
            }) async {
              if (executable.endsWith('openssl')) {
                return ProcessResult(1, 0, '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>Name</key><string>Dev Share</string>
  <key>TeamIdentifier</key><array><string>H6T46C3NS6</string></array>
  <key>Entitlements</key><dict>
    <key>application-identifier</key>
    <string>H6T46C3NS6.com.example.runner.Share</string>
  </dict>
</dict></plist>
''', 'Verification successful');
              }
              return ProcessResult(2, 1, '', 'unused');
            },
      );

      final bundle = await service.loadCertificateBundle(temp.path);

      expect(bundle.p12Path, endsWith('/dev.p12'));
      expect(bundle.p12Password, '113113');
      expect(bundle.profiles, hasLength(1));
      expect(bundle.profiles.single.bundleId, 'com.example.runner.Share');
      expect(
        bundle.profileForBundleId('com.example.runner.Share')?.path,
        profile.path,
      );
    },
  );

  test(
    'ipa resign matches retained target profile after bundle id rewrite',
    () {
      final profile = IpaProvisioningProfileInfo(
        path: '/tmp/davinci_dev_widget.mobileprovision',
        name: 'Davinci Widget',
        applicationIdentifier: 'H6T46C3NS6.com.davinci.camapp.widget',
        teamId: 'H6T46C3NS6',
        bundleId: 'com.davinci.camapp.widget',
        isWildcard: false,
      );
      final bundle = IpaResignCertificateBundle(
        directoryPath: '/tmp',
        p12Path: '/tmp/dev.p12',
        p12Password: '113113',
        profiles: [profile],
      );

      final matched = bundle.profileForRetainedTarget(
        targetBundleId: 'tech.miidii.MDBlank.Widgets',
        originalMainBundleId: 'tech.miidii.MDBlank',
        effectiveMainBundleId: 'com.davinci.camapp',
      );

      expect(matched, profile);
    },
  );

  test(
    'ipa resign rewrites retained target bundle id to matched profile',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'xwtool_resign_rewrite_',
      );
      addTearDown(() => temp.delete(recursive: true));
      final ipa = File('${temp.path}/sample.ipa');
      await ipa.writeAsBytes([0x50, 0x4b, 0x03, 0x04]);
      final output = Directory('${temp.path}/out')..createSync();
      final certs = Directory('${temp.path}/certs')..createSync();
      await File('${certs.path}/dev.p12').writeAsBytes([1, 2, 3]);
      await File('${certs.path}/说明.txt').writeAsString('P12证书密码：113113');
      await File('${certs.path}/davinci_dev.mobileprovision').writeAsBytes([1]);
      await File(
        '${certs.path}/davinci_dev_widget.mobileprovision',
      ).writeAsBytes([2]);
      final replacedBundleIds = <String>[];

      final service = IpaResignService(
        processRunner:
            (
              executable,
              arguments, {
              String? workingDirectory,
              Encoding? stdoutEncoding,
              Encoding? stderrEncoding,
            }) async {
              if (executable.endsWith('ditto') && arguments.contains('-x')) {
                final root = Directory(arguments.last);
                final app = Directory('${root.path}/Payload/Runner.app')
                  ..createSync(recursive: true);
                await File('${app.path}/Info.plist').writeAsString(
                  _plistXml(
                    name: 'Runner',
                    bundleId: 'tech.miidii.MDBlank',
                    executable: 'Runner',
                  ),
                );
                await File('${app.path}/Runner').writeAsBytes([0xca]);
                final widget = Directory('${app.path}/PlugIns/Widgets.appex')
                  ..createSync(recursive: true);
                await File('${widget.path}/Info.plist').writeAsString(
                  _plistXml(
                    name: 'Widgets',
                    bundleId: 'tech.miidii.MDBlank.Widgets',
                    executable: 'Widgets',
                  ),
                );
                await File('${widget.path}/Widgets').writeAsBytes([0xca]);
                return ProcessResult(1, 0, '', '');
              }
              if (executable.endsWith('security') &&
                  arguments.first == 'import') {
                return ProcessResult(2, 0, '', '');
              }
              if (executable.endsWith('security') &&
                  arguments.take(2).join(' ') == 'cms -D') {
                final input = arguments[arguments.indexOf('-i') + 1];
                final outputPath = arguments[arguments.indexOf('-o') + 1];
                final bundleId = input.contains('widget')
                    ? 'com.davinci.camapp.widget'
                    : 'com.davinci.camapp';
                await File(
                  outputPath,
                ).writeAsString(_profileXml(bundleId: bundleId));
                return ProcessResult(3, 0, '', '');
              }
              if (executable.endsWith('plutil') &&
                  arguments.first == '-extract') {
                final key = arguments[1];
                final plistPath = arguments.last;
                final text = await File(plistPath).readAsString();
                return ProcessResult(4, 0, _plistString(text, key) ?? '', '');
              }
              if (executable.endsWith('plutil') &&
                  arguments.first == '-replace') {
                final value = arguments[3];
                final plistPath = arguments[4];
                replacedBundleIds.add(value);
                var text = await File(plistPath).readAsString();
                text = text.replaceFirst(
                  RegExp(
                    r'<key>CFBundleIdentifier</key>\s*<string>[^<]+</string>',
                  ),
                  '<key>CFBundleIdentifier</key><string>$value</string>',
                );
                await File(plistPath).writeAsString(text);
                return ProcessResult(5, 0, '', '');
              }
              if (executable.endsWith('PlistBuddy')) {
                final plistPath = arguments.last;
                final text = await File(plistPath).readAsString();
                final appId =
                    _plistString(text, 'Entitlements.application-identifier') ??
                    '';
                return ProcessResult(
                  6,
                  0,
                  '<plist><dict><key>application-identifier</key>'
                      '<string>$appId</string></dict></plist>',
                  '',
                );
              }
              if (executable.endsWith('find')) {
                return ProcessResult(7, 0, '', '');
              }
              if (executable.endsWith('codesign')) {
                return ProcessResult(8, 0, '', '');
              }
              if (executable.endsWith('ditto') && arguments.contains('-c')) {
                return ProcessResult(9, 0, '', '');
              }
              throw UnsupportedError('$executable ${arguments.join(' ')}');
            },
      );

      await service.resign(
        IpaResignConfig(
          ipaPath: ipa.path,
          outputDirectory: output.path,
          signingIdentity: '42186D5975AA742FF53B92FF930909B1F773BEBE',
          profilePath: '${certs.path}/davinci_dev.mobileprovision',
          newBundleId: 'com.davinci.camapp',
          certificateDirectory: certs.path,
          p12Password: '113113',
          excludedTargetIds: const [],
        ),
      );

      expect(replacedBundleIds, contains('com.davinci.camapp'));
      expect(replacedBundleIds, contains('com.davinci.camapp.widget'));
    },
  );

  test('ipa resign rewrites main app name when provided', () async {
    final temp = await Directory.systemTemp.createTemp(
      'xwtool_resign_app_name_',
    );
    addTearDown(() => temp.delete(recursive: true));
    final ipa = File('${temp.path}/sample.ipa');
    await ipa.writeAsBytes([0x50, 0x4b, 0x03, 0x04]);
    final output = Directory('${temp.path}/out')..createSync();
    final certs = Directory('${temp.path}/certs')..createSync();
    await File('${certs.path}/dev.p12').writeAsBytes([1, 2, 3]);
    await File('${certs.path}/说明.txt').writeAsString('P12证书密码：113113');
    await File('${certs.path}/davinci_dev.mobileprovision').writeAsBytes([1]);
    final replacedStrings = <String, String>{};

    final service = IpaResignService(
      processRunner:
          (
            executable,
            arguments, {
            String? workingDirectory,
            Encoding? stdoutEncoding,
            Encoding? stderrEncoding,
          }) async {
            if (executable.endsWith('ditto') && arguments.contains('-x')) {
              final root = Directory(arguments.last);
              final app = Directory('${root.path}/Payload/Runner.app')
                ..createSync(recursive: true);
              await File('${app.path}/Info.plist').writeAsString(
                _plistXml(
                  name: 'Runner',
                  bundleId: 'com.davinci.camapp',
                  executable: 'Runner',
                ),
              );
              await File('${app.path}/Runner').writeAsBytes([0xca]);
              return ProcessResult(1, 0, '', '');
            }
            if (executable.endsWith('security') &&
                arguments.first == 'import') {
              return ProcessResult(2, 0, '', '');
            }
            if (executable.endsWith('security') &&
                arguments.take(2).join(' ') == 'cms -D') {
              final outputPath = arguments[arguments.indexOf('-o') + 1];
              await File(
                outputPath,
              ).writeAsString(_profileXml(bundleId: 'com.davinci.camapp'));
              return ProcessResult(3, 0, '', '');
            }
            if (executable.endsWith('plutil') &&
                arguments.first == '-extract') {
              final key = arguments[1];
              final plistPath = arguments.last;
              final text = await File(plistPath).readAsString();
              return ProcessResult(4, 0, _plistString(text, key) ?? '', '');
            }
            if (executable.endsWith('plutil') &&
                arguments.first == '-replace') {
              final key = arguments[1];
              final value = arguments[3];
              final plistPath = arguments[4];
              replacedStrings[key] = value;
              var text = await File(plistPath).readAsString();
              text = text.replaceFirst(
                RegExp(
                  '<key>${RegExp.escape(key)}</key>\\s*'
                  '<string>[^<]*</string>',
                ),
                '<key>$key</key><string>$value</string>',
              );
              await File(plistPath).writeAsString(text);
              return ProcessResult(5, 0, '', '');
            }
            if (executable.endsWith('PlistBuddy')) {
              final plistPath = arguments.last;
              final text = await File(plistPath).readAsString();
              final appId =
                  _plistString(text, 'Entitlements.application-identifier') ??
                  '';
              return ProcessResult(
                6,
                0,
                '<plist><dict><key>application-identifier</key>'
                    '<string>$appId</string></dict></plist>',
                '',
              );
            }
            if (executable.endsWith('find')) {
              return ProcessResult(7, 0, '', '');
            }
            if (executable.endsWith('codesign')) {
              return ProcessResult(8, 0, '', '');
            }
            if (executable.endsWith('ditto') && arguments.contains('-c')) {
              return ProcessResult(9, 0, '', '');
            }
            throw UnsupportedError('$executable ${arguments.join(' ')}');
          },
    );

    final result = await service.resign(
      IpaResignConfig(
        ipaPath: ipa.path,
        outputDirectory: output.path,
        signingIdentity: '42186D5975AA742FF53B92FF930909B1F773BEBE',
        profilePath: '${certs.path}/davinci_dev.mobileprovision',
        newBundleId: 'com.davinci.camapp',
        newAppName: 'DaVinci Test',
        certificateDirectory: certs.path,
        p12Password: '113113',
        excludedTargetIds: const [],
      ),
    );

    expect(replacedStrings['CFBundleDisplayName'], 'DaVinci Test');
    expect(replacedStrings['CFBundleName'], 'DaVinci Test');
    expect(result.appName, 'DaVinci Test');
  });

  test('configurator ipa cache path points to mobile apps temporary items', () {
    final path = defaultConfiguratorIpaCacheDirectory(home: '/Users/me');

    expect(path, contains('K36BKF7T3D.group.com.apple.configurator'));
    expect(path, endsWith('TemporaryItems/MobileApps'));
  });

  test('parses configurator ipa info plist metadata', () {
    final metadata = parseConfiguratorIpaInfoPlistXml('''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key><string>Example App</string>
  <key>CFBundleIdentifier</key><string>com.example.app</string>
  <key>CFBundleShortVersionString</key><string>1.2.3</string>
  <key>CFBundleVersion</key><string>456</string>
</dict>
</plist>
''');

    expect(metadata.displayName, 'Example App');
    expect(metadata.bundleId, 'com.example.app');
    expect(metadata.version, '1.2.3');
    expect(metadata.build, '456');
    expect(
      configuratorIpaOutputFileName(metadata),
      'Example_App_1.2.3_456.ipa',
    );
  });

  test(
    'configurator ipa service copies ipa and names it from metadata',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'xwtool-configurator-test-',
      );
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });

      final cache = Directory('${temp.path}/MobileApps');
      final output = Directory('${temp.path}/Output');
      await cache.create(recursive: true);
      final ipa = File('${cache.path}/download.ipa');
      final archiveFile = archive.Archive()
        ..addFile(
          archive.ArchiveFile.string('Payload/Example.app/Info.plist', '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key><string>Example App</string>
  <key>CFBundleIdentifier</key><string>com.example.app</string>
  <key>CFBundleShortVersionString</key><string>1.2.3</string>
  <key>CFBundleVersion</key><string>456</string>
</dict>
</plist>
'''),
        );
      await ipa.writeAsBytes(archive.ZipEncoder().encode(archiveFile));

      final copied = await ConfiguratorIpaExtractService().scanAndCopy(
        cacheDirectory: cache.path,
        outputDirectory: output.path,
      );

      expect(copied, hasLength(1));
      expect(copied.single.metadata.bundleId, 'com.example.app');
      expect(copied.single.outputPath, endsWith('Example_App_1.2.3_456.ipa'));
      expect(await File(copied.single.outputPath).exists(), isTrue);
    },
  );

  test('parses image deskew result', () {
    final result = ImageDeskewResult.fromJson({
      'inputPath': '/tmp/in.png',
      'outputPath': '/tmp/out.png',
      'wasDocumentDetected': true,
      'confidence': 0.86,
      'processingTimeMs': 215,
      'width': 1024,
      'height': 768,
      'stages': [
        {'label': 'original', 'path': '/tmp/original.jpg'},
        {'label': 'enhanced', 'path': '/tmp/out.png'},
      ],
    });

    expect(result.wasDocumentDetected, isTrue);
    expect(result.confidence, 0.86);
    expect(result.processingTimeMs, 215);
    expect(result.width, 1024);
    expect(result.height, 768);
    expect(result.stages, hasLength(2));
    expect(result.stages.last.label, 'enhanced');
    expect(formatImageDeskewSummary(result), contains('已检测到文档边缘'));
    expect(formatImageDeskewSummary(result), contains('215 ms'));
  });

  test('ocr image picker limits selection to image files', () {
    final script = ocrImagePickerScript();

    expect(script, contains('choose file with prompt'));
    expect(script, contains('public.image'));
  });

  test('parses connected ios device udids', () {
    final devices = parseConnectedIosDeviceUdids('abc123\n\nxyz789\n');

    expect(devices.map((device) => device.udid), ['abc123', 'xyz789']);
  });

  test('builds ipa install arguments with selected device', () {
    final args = buildIpaInstallArguments(
      ipaPath: '/tmp/app.ipa',
      deviceUdid: 'abc123',
    );

    expect(args, ['-u', 'abc123', '-i', '/tmp/app.ipa']);
  });

  test('parses booted iOS simulators from simctl output', () {
    final simulators = parseBootedIosSimulators('''
== Devices ==
-- iOS 18.5 --
    iPhone 16 Pro (ABCD-1234) (Booted)
    iPhone SE (Shutdown)
-- tvOS 18.5 --
    Apple TV (TV-1234) (Booted)
''');

    expect(simulators, hasLength(1));
    expect(simulators.first.name, 'iPhone 16 Pro');
    expect(simulators.first.udid, 'ABCD-1234');
    expect(simulators.first.runtime, 'iOS 18.5');
  });

  test(
    'parses booted iOS simulators when simctl line has trailing whitespace',
    () {
      final simulators = parseBootedIosSimulators('''
== Devices ==
-- iOS 26.0 --
    iPhone 17 Pro (95269787-4C70-477E-8F64-43C20B3160DA) (Booted) 
''');

      expect(simulators, hasLength(1));
      expect(simulators.first.name, 'iPhone 17 Pro');
      expect(simulators.first.udid, '95269787-4C70-477E-8F64-43C20B3160DA');
      expect(simulators.first.runtime, 'iOS 26.0');
    },
  );

  test('ignores booted non-iOS simulators from simctl output', () {
    final simulators = parseBootedIosSimulators('''
== Devices ==
-- watchOS 26.0 --
    Apple Watch Series 10 (11111111-1111-1111-1111-111111111111) (Booted) 
-- iOS 26.0 --
    iPhone 17 Pro (22222222-2222-2222-2222-222222222222) (Booted) 
''');

    expect(simulators.map((simulator) => simulator.name), ['iPhone 17 Pro']);
  });

  test('builds simulator install arguments with selected simulator', () {
    final args = buildSimulatorInstallArguments(
      appPath: '/tmp/Runner.app',
      simulatorUdid: 'ABCD-1234',
    );

    expect(args, ['simctl', 'install', 'ABCD-1234', '/tmp/Runner.app']);
  });

  testWidgets('api mapping page exposes project and generation controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ApiMappingPage()));
    await tester.pump();

    expect(find.text('接口映射生成'), findsOneWidget);
    expect(find.text('项目配置'), findsOneWidget);
    expect(find.text('接口依赖管理'), findsOneWidget);
    expect(find.text('本地接口库更新'), findsOneWidget);
    expect(find.text('从 Git 仓库更新'), findsOneWidget);
    expect(find.text('导入 Swagger v2 JSON'), findsNothing);
    expect(find.text('项目依赖'), findsOneWidget);
    expect(find.text('接口库'), findsOneWidget);
    expect(find.text('依赖配置（高级）'), findsOneWidget);
    expect(find.text('初始化'), findsOneWidget);
    expect(find.text('同步生成'), findsOneWidget);
    expect(find.text('刷新契约'), findsNothing);
    expect(find.text('检查差异'), findsNothing);
    expect(find.text('导出字段映射'), findsOneWidget);

    await tester.tap(find.text('项目与生成配置'));
    await tester.pumpAndSettle();
    expect(find.text('Flutter 项目目录'), findsOneWidget);
    expect(find.text('接口参数'), findsOneWidget);
    expect(find.text('埋点'), findsOneWidget);

    await tester.tap(find.text('接口参数'));
    await tester.pumpAndSettle();
    expect(find.text('Dart 输出路径'), findsOneWidget);

    await tester.tap(find.text('埋点'));
    await tester.pumpAndSettle();
    expect(find.text('神策本地名前缀'), findsOneWidget);
  });

  testWidgets('api mapping help explains the complete workflow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ApiMappingPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('查看帮助'));
    await tester.pumpAndSettle();

    expect(find.text('接口映射使用指南'), findsOneWidget);
    expect(find.text('快速流程'), findsOneWidget);
    expect(find.text('更新本地接口库'), findsWidgets);
    expect(find.text('初始化与同步生成'), findsOneWidget);
    expect(find.text('历史映射与冲突处理'), findsOneWidget);
    expect(find.text('远端仓库接口维护'), findsOneWidget);
    expect(find.text('新增接口'), findsOneWidget);
    expect(find.text('接口字段更新'), findsOneWidget);
    expect(
      find.textContaining('dart run tool/sync_swagger_contracts.dart'),
      findsWidgets,
    );
    expect(find.textContaining('--check'), findsOneWidget);
    expect(
      find.textContaining(
        'https://cnb.cool/toponegames/xuanwu/tec_coder/flutter_api_mapping_tool',
      ),
      findsOneWidget,
    );
  });

  testWidgets('adding a contract asks for the interface mapping name', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ApiMappingPage(service: _StubApiMappingService())),
    );
    await tester.pumpAndSettle();

    final contractLibraryTab = find.text('接口库');
    await tester.ensureVisible(contractLibraryTab);
    await tester.tap(contractLibraryTab);
    await tester.pumpAndSettle();
    final appendButton = find.byTooltip('追加到 Endpoint').first;
    await tester.ensureVisible(appendButton);
    await tester.tap(appendButton);
    await tester.pumpAndSettle();

    expect(find.text('新增接口依赖'), findsOneWidget);
    expect(find.text('接口映射名称'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('api_mapping_endpoint_mapped_name')),
      '/app/manualMapping',
    );
    await tester.tap(find.text('添加接口'));
    await tester.pumpAndSettle();

    final advancedSection = find.text('依赖配置（高级）');
    await tester.ensureVisible(advancedSection);
    await tester.tap(advancedSection);
    await tester.pumpAndSettle();
    final endpointInput =
        tester.widget(find.byKey(const Key('api_mapping_endpoint_input')))
            as dynamic;
    expect(
      (endpointInput.controller as TextEditingController).text,
      contains('demo.yaml => /app/manualMapping'),
    );
  });

  testWidgets('api mapping uses a dedicated inspector on desktop widths', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(size: Size(1280, 820)),
        child: MaterialApp(home: ApiMappingPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('本地接口库更新'), findsOneWidget);
    expect(find.text('Flutter 项目目录'), findsOneWidget);
    expect(find.text('从左侧选择接口后编辑字段'), findsOneWidget);
    expect(
      find.byKey(const Key('api_mapping_project_configuration_segment')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('api_mapping_endpoint_workspace_segment')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(
            find.byKey(const Key('api_mapping_project_configuration_panel')),
          )
          .height,
      tester
          .getSize(find.byKey(const Key('api_mapping_endpoint_manager_panel')))
          .height,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('api mapping expands the contract library in two-column mode', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(1280, 900)),
        child: MaterialApp(
          home: ApiMappingPage(service: _StubApiMappingService()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final contractLibraryTab = find.text('接口库');
    await tester.ensureVisible(contractLibraryTab);
    await tester.tap(contractLibraryTab);
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const Key('api_mapping_contract_list'))).height,
      greaterThan(300),
    );
  });

  testWidgets('sync result keeps generated details collapsed by default', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ApiMappingPage(service: _SyncResultApiMappingService()),
      ),
    );
    await tester.pumpAndSettle();

    final syncButton = find.text('同步生成');
    await tester.ensureVisible(syncButton);
    await tester.tap(syncButton);
    await tester.pumpAndSettle();

    expect(find.text('同步完成'), findsOneWidget);
    expect(find.byKey(const Key('api_mapping_result_details')), findsNothing);
    expect(find.text('展开详情'), findsOneWidget);

    final expandButton = find.text('展开详情');
    await tester.ensureVisible(expandButton);
    await tester.tap(expandButton);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('api_mapping_result_details')), findsOneWidget);
    expect(find.text('收起详情'), findsOneWidget);
  });

  test('parses api mapping endpoint input with supported separators', () {
    final endpoints = parseApiMappingEndpoints('''
getAppConfig.yaml => /config/fetchNew
  includeResponse: skuList, paywallConfig
doCommonUserInfo.yaml,/user/fetchInfo
  excludeRequest: debugToken
# ignored
''');

    expect(endpoints.map((item) => item.contract), [
      'getAppConfig.yaml',
      'doCommonUserInfo.yaml',
    ]);
    expect(endpoints.map((item) => item.mappedName), [
      '/config/fetchNew',
      '/user/fetchInfo',
    ]);
    expect(endpoints.first.includeResponse, <String>{
      'skuList',
      'paywallConfig',
    });
    expect(endpoints.last.excludeRequest, <String>{'debugToken'});
    expect(
      formatApiMappingEndpoints(endpoints),
      contains('includeResponse: paywallConfig, skuList'),
    );
  });

  test('api mapping saves endpoint removal to project config', () async {
    final project = await Directory.systemTemp.createTemp(
      'xwtool_mapping_remove_endpoint_',
    );
    addTearDown(() => project.delete(recursive: true));
    await Directory('${project.path}/lib/network').create(recursive: true);
    await Directory('${project.path}/lib/sensor').create(recursive: true);
    await Directory('${project.path}/lib/track').create(recursive: true);
    final service = ApiMappingService();
    final input = ApiMappingFormInput(
      projectRoot: project.path,
      app: 'omnicaster',
      appVersion: '1.0.0',
      appKey: 'YZZHAWMGGJGVZMSS',
      dartOutput: 'lib/network/networkDefine.g.dart',
      classPrefix: 'OM',
      classSuffix: 'Interface',
      mappedNameMember: 'interfaceName',
      sensorLocalNamePrefix: 'OM',
      sensorDartOutput: 'lib/sensor/sensorDefine.g.dart',
      sensorEventClassName: 'OMSensorEvents',
      sensorEventPropertyClassName: 'OMSensorEventProperties',
      sensorUserPropertyClassName: 'OMSensorUserProperties',
      backendLocalNamePrefix: 'OM',
      backendDartOutput: 'lib/track/trackDefine.g.dart',
      backendEventClassName: 'OMBackendTrackEvents',
      endpoints: const <ApiMappingEndpointInput>[
        ApiMappingEndpointInput(
          contract: 'heartbeat.yaml',
          mappedName: '/api/router/uploadStatus',
        ),
        ApiMappingEndpointInput(
          contract: 'doCommonUserInfo.yaml',
          mappedName: 'doCommonUserInfo',
        ),
      ],
    );

    await service.initialize(input);
    await service.saveConfiguration(
      input.copyWith(
        endpoints: const <ApiMappingEndpointInput>[
          ApiMappingEndpointInput(
            contract: 'doCommonUserInfo.yaml',
            mappedName: 'doCommonUserInfo',
          ),
        ],
      ),
    );

    final config = await service.readConfig(project.path);
    expect(config, isNotNull);
    expect(config!.endpoints, hasLength(1));
    expect(config.endpoints.single.contract, 'doCommonUserInfo.yaml');
  });

  test(
    'api mapping imports legacy CSV aliases missing from the lock',
    () async {
      final project = await Directory.systemTemp.createTemp(
        'xwtool_mapping_legacy_import_',
      );
      addTearDown(() => project.delete(recursive: true));
      await _createApiMappingOutputDirectories(project);
      final service = ApiMappingService();
      await service.initialize(_legacyApiMappingInput(project.path));

      final mappingDirectory = Directory('${project.path}/tool/api_mapping');
      await File(
        '${mappingDirectory.path}/parameter_template.csv',
      ).writeAsString(
        '标准字段英文名称,映射字段名\nexistingField,legacyExisting\nnewField,legacyNew\n',
      );
      final config = (await service.readConfig(project.path))!;
      final lockPath = '${mappingDirectory.path}/parameter_alias.lock.yaml';
      await File(lockPath).writeAsString(
        api_mapping.MappingLockCodec().encode(
          api_mapping.MappingLock(
            schemaVersion: 1,
            app: config.app,
            seedFingerprint: api_mapping.AliasGenerator().seedFingerprint(
              config.namingSeed,
              appKey: config.appKey,
            ),
            parameters: const <String, api_mapping.MappingEntry>{
              'existingField': api_mapping.MappingEntry(
                wireName: 'legacyExisting',
                introducedIn: '0.9.0',
                source: api_mapping.MappingSource.imported,
                retained: true,
              ),
            },
          ),
        ),
      );

      final protection = await service.protectLegacyMappings(project.path);
      final lock = api_mapping.MappingLockCodec().parse(
        await File(lockPath).readAsString(),
        sourceName: lockPath,
      );

      expect(protection.conflicts, isEmpty);
      expect(protection.importedStandardNames, <String>['newField']);
      expect(lock.parameters['existingField']?.wireName, 'legacyExisting');
      expect(lock.parameters['newField']?.wireName, 'legacyNew');
      expect(
        lock.parameters['newField']?.source,
        api_mapping.MappingSource.imported,
      );
      expect(Directory(protection.backupDirectory!).existsSync(), isTrue);
    },
  );

  test('api mapping does not overwrite conflicting legacy aliases', () async {
    final project = await Directory.systemTemp.createTemp(
      'xwtool_mapping_legacy_conflict_',
    );
    addTearDown(() => project.delete(recursive: true));
    await _createApiMappingOutputDirectories(project);
    final service = ApiMappingService();
    await service.initialize(_legacyApiMappingInput(project.path));

    final mappingDirectory = Directory('${project.path}/tool/api_mapping');
    await File(
      '${mappingDirectory.path}/parameter_template.csv',
    ).writeAsString('标准字段英文名称,映射字段名\nexistingField,legacyCsvValue\n');
    await File(
      '${mappingDirectory.path}/full_parameter_mapping.csv',
    ).writeAsString('标准字段英文名称,映射字段名\nexistingField,generatedExportValue\n');
    final config = (await service.readConfig(project.path))!;
    final lockPath = '${mappingDirectory.path}/parameter_alias.lock.yaml';
    await File(lockPath).writeAsString(
      api_mapping.MappingLockCodec().encode(
        api_mapping.MappingLock(
          schemaVersion: 1,
          app: config.app,
          seedFingerprint: api_mapping.AliasGenerator().seedFingerprint(
            config.namingSeed,
            appKey: config.appKey,
          ),
          parameters: const <String, api_mapping.MappingEntry>{
            'existingField': api_mapping.MappingEntry(
              wireName: 'lockValue',
              introducedIn: '0.9.0',
              source: api_mapping.MappingSource.imported,
              retained: true,
            ),
          },
        ),
      ),
    );

    final protection = await service.protectLegacyMappings(project.path);
    final lock = api_mapping.MappingLockCodec().parse(
      await File(lockPath).readAsString(),
      sourceName: lockPath,
    );

    expect(protection.importedStandardNames, isEmpty);
    expect(protection.conflicts, hasLength(1));
    expect(protection.conflicts.single.standardName, 'existingField');
    expect(protection.conflicts.single.legacyWireName, 'legacyCsvValue');
    expect(lock.parameters['existingField']?.wireName, 'lockValue');
  });

  test(
    'api mapping updates a legacy alias only after explicit resolution',
    () async {
      final project = await Directory.systemTemp.createTemp(
        'xwtool_mapping_legacy_resolution_',
      );
      addTearDown(() => project.delete(recursive: true));
      await _createApiMappingOutputDirectories(project);
      final service = ApiMappingService();
      await service.initialize(_legacyApiMappingInput(project.path));

      final mappingDirectory = Directory('${project.path}/tool/api_mapping');
      await File(
        '${mappingDirectory.path}/parameter_template.csv',
      ).writeAsString('标准字段英文名称,映射字段名\nexistingField,legacyCsvValue\n');
      final config = (await service.readConfig(project.path))!;
      final lockPath = '${mappingDirectory.path}/parameter_alias.lock.yaml';
      await File(lockPath).writeAsString(
        api_mapping.MappingLockCodec().encode(
          api_mapping.MappingLock(
            schemaVersion: 1,
            app: config.app,
            seedFingerprint: api_mapping.AliasGenerator().seedFingerprint(
              config.namingSeed,
              appKey: config.appKey,
            ),
            parameters: const <String, api_mapping.MappingEntry>{
              'existingField': api_mapping.MappingEntry(
                wireName: 'lockValue',
                introducedIn: '0.9.0',
                source: api_mapping.MappingSource.generated,
                retained: true,
              ),
            },
          ),
        ),
      );

      final protection = await service.protectLegacyMappings(
        project.path,
        resolution: ApiMappingLegacyConflictResolution.useLegacyCsv,
      );
      final lock = api_mapping.MappingLockCodec().parse(
        await File(lockPath).readAsString(),
        sourceName: lockPath,
      );

      expect(protection.conflicts, isEmpty);
      expect(protection.importedStandardNames, <String>['existingField']);
      expect(lock.parameters['existingField']?.wireName, 'legacyCsvValue');
      expect(
        lock.parameters['existingField']?.source,
        api_mapping.MappingSource.imported,
      );
      expect(Directory(protection.backupDirectory!).existsSync(), isTrue);
    },
  );

  test('api mapping endpoint removal preserves selected custom fields', () {
    final input = ApiMappingFormInput(
      projectRoot: '/tmp/project',
      app: 'omnicaster',
      appVersion: '1.0.0',
      appKey: 'YZZHAWMGGJGVZMSS',
      dartOutput: 'lib/network/networkDefine.g.dart',
      classPrefix: 'OM',
      classSuffix: 'Interface',
      mappedNameMember: 'interfaceName',
      sensorLocalNamePrefix: 'OM',
      sensorDartOutput: 'lib/sensor/sensorDefine.g.dart',
      sensorEventClassName: 'OMSensorEvents',
      sensorEventPropertyClassName: 'OMSensorEventProperties',
      sensorUserPropertyClassName: 'OMSensorUserProperties',
      backendLocalNamePrefix: 'OM',
      backendDartOutput: 'lib/track/trackDefine.g.dart',
      backendEventClassName: 'OMBackendTrackEvents',
      endpoints: const <ApiMappingEndpointInput>[
        ApiMappingEndpointInput(
          contract: 'doCommonUserInfo.yaml',
          mappedName: 'doCommonUserInfo',
          includeRequest: <String>{'routerName', 'deviceToken'},
        ),
      ],
      customParameters: const <ApiMappingParameterDetail>[
        ApiMappingParameterDetail(
          standardName: 'routerName',
          dartType: 'String',
          required: false,
          description: '保留字段',
          custom: true,
          scope: api_mapping.AppCustomParameterScope.request,
        ),
        ApiMappingParameterDetail(
          standardName: 'deviceToken',
          dartType: 'String',
          required: false,
          description: '随接口删除字段',
          custom: true,
          scope: api_mapping.AppCustomParameterScope.request,
        ),
      ],
    );

    final updated = ApiMappingService().prepareEndpointRemoval(
      input,
      endpoint: input.endpoints.single,
      retainedRequestNames: const <String>{'routerName'},
      retainedResponseNames: const <String>{},
    );

    expect(updated.endpoints, isEmpty);
    expect(
      updated.customParameters.map((parameter) => parameter.standardName),
      <String>['routerName'],
    );
  });

  test(
    'endpoint removal deletes unretained custom fields from other endpoints',
    () {
      final input = ApiMappingFormInput(
        projectRoot: '/tmp/project',
        app: 'omnicaster',
        appVersion: '1.0.0',
        appKey: 'YZZHAWMGGJGVZMSS',
        dartOutput: 'lib/network/networkDefine.g.dart',
        classPrefix: 'OM',
        classSuffix: 'Interface',
        mappedNameMember: 'interfaceName',
        sensorLocalNamePrefix: 'OM',
        sensorDartOutput: 'lib/sensor/sensorDefine.g.dart',
        sensorEventClassName: 'OMSensorEvents',
        sensorEventPropertyClassName: 'OMSensorEventProperties',
        sensorUserPropertyClassName: 'OMSensorUserProperties',
        backendLocalNamePrefix: 'OM',
        backendDartOutput: 'lib/track/trackDefine.g.dart',
        backendEventClassName: 'OMBackendTrackEvents',
        endpoints: const <ApiMappingEndpointInput>[
          ApiMappingEndpointInput(
            contract: 'doCommonUserInfo.yaml',
            mappedName: 'doCommonUserInfo',
            includeRequest: <String>{'routerName'},
          ),
          ApiMappingEndpointInput(
            contract: 'heartbeat.yaml',
            mappedName: '/api/router/uploadStatus',
            includeRequest: <String>{'routerName'},
          ),
        ],
        customParameters: const <ApiMappingParameterDetail>[
          ApiMappingParameterDetail(
            standardName: 'routerName',
            dartType: 'String',
            required: false,
            description: '由第一个接口新增',
            custom: true,
            scope: api_mapping.AppCustomParameterScope.request,
          ),
        ],
      );

      final updated = ApiMappingService().prepareEndpointRemoval(
        input,
        endpoint: input.endpoints.first,
        retainedRequestNames: const <String>{},
        retainedResponseNames: const <String>{},
      );

      expect(updated.customParameters, isEmpty);
      expect(updated.endpoints, hasLength(1));
      expect(updated.endpoints.single.includeRequest, isEmpty);
    },
  );

  test(
    'api mapping initialize only overwrites an existing project explicitly',
    () async {
      final project = await Directory.systemTemp.createTemp('xwtool_mapping_');
      addTearDown(() => project.delete(recursive: true));
      final mappingDirectory = Directory('${project.path}/tool/api_mapping');
      await mappingDirectory.create(recursive: true);
      await Directory('${project.path}/lib/network').create(recursive: true);
      await Directory('${project.path}/lib/sensor').create(recursive: true);
      await Directory('${project.path}/lib/track').create(recursive: true);
      await File(
        '${mappingDirectory.path}/app_contract.yaml',
      ).writeAsString('schemaVersion: 1');

      final input = ApiMappingFormInput(
        projectRoot: project.path,
        app: 'omnicaster',
        appVersion: '1.0.0',
        appKey: 'YZZHAWMGGJGVZMSS',
        dartOutput: 'lib/network/networkDefine.g.dart',
        classPrefix: 'OM',
        classSuffix: 'Interface',
        mappedNameMember: 'interfaceName',
        sensorLocalNamePrefix: 'OM',
        sensorDartOutput: 'lib/sensor/sensorDefine.g.dart',
        sensorEventClassName: 'OMSensorEvents',
        sensorEventPropertyClassName: 'OMSensorEventProperties',
        sensorUserPropertyClassName: 'OMSensorUserProperties',
        backendLocalNamePrefix: 'OM',
        backendDartOutput: 'lib/track/trackDefine.g.dart',
        backendEventClassName: 'OMBackendTrackEvents',
        endpoints: const <ApiMappingEndpointInput>[],
      );
      final service = ApiMappingService();
      final result = await service.initialize(input);

      expect(result.title, '已有配置');
      final overwritten = await service.initialize(
        input,
        overwriteExisting: true,
      );
      expect(overwritten.title, '初始化完成');
      expect((await service.readConfig(project.path))!.app, 'omnicaster');
    },
  );

  test(
    'api mapping endpoint details expose request fields and response model',
    () async {
      final details = await ApiMappingService()
          .loadEndpointDetails(const <ApiMappingEndpointInput>[
            ApiMappingEndpointInput(
              contract: 'heartbeat.yaml',
              mappedName: '/api/router/uploadStatus',
            ),
          ], const <ApiMappingParameterDetail>[]);

      expect(details, hasLength(1));
      expect(details.single.error, isNull);
      expect(
        details.single.requestParameters.map((item) => item.standardName),
        isNotEmpty,
      );
      expect(details.single.responseDartType, isNotNull);
      expect(
        details.single.responseParameters.map((item) => item.standardName),
        contains('status'),
      );
    },
  );

  test('api mapping imports verified contracts into the local cache', () async {
    final source = await Directory.systemTemp.createTemp(
      'xwtool_mapping_contract_source_',
    );
    final cache = await Directory.systemTemp.createTemp(
      'xwtool_mapping_contract_cache_',
    );
    addTearDown(() async {
      await source.delete(recursive: true);
      await cache.delete(recursive: true);
    });
    final contracts = Directory('${source.path}/contracts/endpoints');
    await contracts.create(recursive: true);
    await File('${contracts.path}/sample.yaml').writeAsString('''
schemaVersion: 2
endpoint: "sample"
description: "sample contract"
verified: true
parameters: []
response:
  dartType: "Map<String, dynamic>"
  parameters: []
''');

    final service = ApiMappingService(localContractDirectory: cache);
    final result = await service.importContractsFromDirectory(
      source,
      sourceLabel: 'Git 仓库 develop',
    );

    expect(result.contractCount, 1);
    expect(result.sourceLabel, 'Git 仓库 develop');
    expect(await File('${cache.path}/sample.yaml').exists(), isTrue);
    expect(
      (await service.listBundledContracts()).map((item) => item.fileName),
      contains('sample.yaml'),
    );
  });

  test(
    'api mapping exports all field mappings as template shaped csv',
    () async {
      final project = await Directory.systemTemp.createTemp(
        'xwtool_mapping_export_',
      );
      addTearDown(() => project.delete(recursive: true));
      await Directory('${project.path}/lib/network').create(recursive: true);
      await Directory('${project.path}/lib/sensor').create(recursive: true);
      await Directory('${project.path}/lib/track').create(recursive: true);

      final input = ApiMappingFormInput(
        projectRoot: project.path,
        app: 'omnicaster',
        appVersion: '1.0.0',
        appKey: 'YZZHAWMGGJGVZMSS',
        dartOutput: 'lib/network/networkDefine.g.dart',
        classPrefix: 'OM',
        classSuffix: 'Interface',
        mappedNameMember: 'interfaceName',
        sensorLocalNamePrefix: 'OM',
        sensorDartOutput: 'lib/sensor/sensorDefine.g.dart',
        sensorEventClassName: 'OMSensorEvents',
        sensorEventPropertyClassName: 'OMSensorEventProperties',
        sensorUserPropertyClassName: 'OMSensorUserProperties',
        backendLocalNamePrefix: 'OM',
        backendDartOutput: 'lib/track/trackDefine.g.dart',
        backendEventClassName: 'OMBackendTrackEvents',
        endpoints: const <ApiMappingEndpointInput>[
          ApiMappingEndpointInput(
            contract: 'doCommonUserInfo.yaml',
            mappedName: 'doCommonUserInfo',
            includeRequest: <String>{'routerName'},
          ),
        ],
        customParameters: const <ApiMappingParameterDetail>[
          ApiMappingParameterDetail(
            standardName: 'routerName',
            dartType: 'String',
            required: false,
            description: '新增测试字段',
            custom: true,
            scope: api_mapping.AppCustomParameterScope.request,
          ),
        ],
      );

      await ApiMappingService().initialize(input);
      final result = await ApiMappingService().exportParameterMappings(input);
      final exportFile = File(
        '${project.path}/tool/api_mapping/parameter_mapping_export.csv',
      );
      final csv = await exportFile.readAsString();

      expect(result.title, '导出完成');
      expect(csv, startsWith('"标准字段英文名称","映射字段名"'));
      expect(
        csv,
        matches(
          RegExp(r'"routerName","[A-Za-z][A-Za-z0-9]{0,2}_[A-Za-z0-9]{6,12}"'),
        ),
      );
    },
  );

  test(
    'api mapping endpoint details keep request custom fields out of response',
    () async {
      final details = await ApiMappingService().loadEndpointDetails(
        const <ApiMappingEndpointInput>[
          ApiMappingEndpointInput(
            contract: 'doCommonUserInfo.yaml',
            mappedName: 'doCommonUserInfo',
          ),
        ],
        const <ApiMappingParameterDetail>[
          ApiMappingParameterDetail(
            standardName: 'routerName1',
            dartType: 'String',
            required: false,
            description: '新增测试字段',
            custom: true,
            scope: api_mapping.AppCustomParameterScope.request,
          ),
        ],
      );

      expect(
        details.single.requestParameters.map((item) => item.standardName),
        contains('routerName1'),
      );
      expect(
        details.single.responseParameters.map((item) => item.standardName),
        isNot(contains('routerName1')),
      );
    },
  );

  testWidgets('local ocr page exposes image and recognition options', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: IosOcrPage()));
    await tester.pumpAndSettle();

    expect(find.text('图片路径'), findsOneWidget);
    expect(find.text('识别等级'), findsOneWidget);
    expect(find.text('语言提示'), findsOneWidget);
    expect(find.text('开始识别'), findsOneWidget);
  });

  test('parses ios ocr languages with de-duplication', () {
    final languages = parseIosOcrLanguages('zh-Hans,en-US\nzh-Hans;ja-JP');

    expect(languages, ['zh-Hans', 'en-US', 'ja-JP']);
  });

  test('parses local ocr response shaped like ios ocr server json', () {
    final result = IosOcrResult.fromJson({
      'success': true,
      'message': 'OCR completed successfully',
      'ocr_result': 'Hello\nWorld',
      'image_width': 1247,
      'image_height': 648,
      'processing_time_ms': 1234.5,
      'ocr_boxes': [
        {'text': 'Hello', 'x': 429.6, 'y': 268, 'w': 201.8, 'h': 72},
      ],
    });

    expect(result.success, isTrue);
    expect(result.text, 'Hello\nWorld');
    expect(result.imageWidth, 1247);
    expect(result.processingTimeMs, 1234.5);
    expect(result.boxes.single.text, 'Hello');
    expect(formatIosOcrSummary(result), contains('1 个文本区域'));
    expect(formatIosOcrSummary(result), contains('耗时 1.23 s'));
  });

  test('exports local ocr boxes as annotated image overlay', () async {
    final temp = await Directory.systemTemp.createTemp(
      'xwtool-ocr-overlay-test-',
    );
    addTearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    final input = File('${temp.path}/input.png');
    final output = File('${temp.path}/annotated.png');
    await input.writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAtUlEQVRoBdXBQQEDQRAEoS7/oomB7P8Gwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrC3ah+APYQ9VPsM7J+wt2ofgD2EXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ22Q8tmsiBGOiazAAAAABJRU5ErkJggg==',
      ),
    );

    final annotated = await IosOcrService().exportAnnotatedImage(
      imagePath: input.path,
      outputPath: output.path,
      colorSeed: 7,
      result: const IosOcrResult(
        success: true,
        message: '',
        text: 'Hello',
        imageWidth: 64,
        imageHeight: 64,
        processingTimeMs: 10,
        boxes: [IosOcrBox(text: 'Hello', x: 8, y: 10, width: 30, height: 12)],
      ),
    );

    expect(annotated.outputPath, output.path);
    expect(annotated.boxCount, 1);
    expect(annotated.imageWidth, 64);
    expect(annotated.imageHeight, 64);
    expect(await output.exists(), isTrue);
    expect(await output.length(), greaterThan(0));
    expect(
      formatIosOcrAnnotatedImageSummary(annotated),
      contains('标注 1 个文本区域'),
    );
  });

  testWidgets('apple sku lookup page exposes product id input', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AppleSkuLookupPage()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('SKU 列表'), findsOneWidget);
    expect(find.text('Product IDs'), findsOneWidget);
    expect(find.text('查询'), findsOneWidget);
    expect(find.textContaining('Bundle ID'), findsOneWidget);
  });

  test('parses apple sku input with separators and de-duplicates', () {
    final ids = parseAppleSkuInput('a.monthly\n a.yearly, a.monthly; b.weekly');

    expect(ids, ['a.monthly', 'a.yearly', 'b.weekly']);
  });

  test('parses apple sku lookup response', () {
    final info = AppleSkuInfo.fromJson({
      'id': 'com.example.monthly',
      'found': true,
      'displayName': 'Monthly',
      'description': 'Monthly subscription',
      'displayPrice': r'$1.99',
      'price': '1.99',
      'type': 'autoRenewable',
      'subscriptionPeriod': {'value': 1, 'unit': 'month'},
    });

    expect(info.id, 'com.example.monthly');
    expect(info.found, isTrue);
    expect(info.displayName, 'Monthly');
    expect(info.displayPrice, r'$1.99');
    expect(info.subscriptionPeriod, '1 month');
  });

  test('formats apple sku lookup summary', () {
    final result = AppleSkuLookupResult(
      items: [
        AppleSkuInfo.fromJson({'id': 'a', 'found': true}),
        AppleSkuInfo.fromJson({'id': 'b', 'found': false}),
      ],
    );

    expect(formatAppleSkuLookupSummary(result), '找到 1/2 个商品，未返回 1 个');
  });

  testWidgets('video blur overlay page exposes configurable ffmpeg options', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    final videoEntry = find.text('视频模糊叠加');
    await tester.drag(find.byType(GridView), const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(videoEntry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('视频文件'), findsOneWidget);
    expect(find.text('效果参数'), findsOneWidget);
    expect(find.text('编码参数'), findsOneWidget);
    expect(find.text('模糊 + 叠加'), findsOneWidget);
    expect(find.text('视频编码器'), findsOneWidget);
    expect(find.text('MP4 faststart'), findsOneWidget);
  });

  test('normalizes ffmpeg overlay color formats', () {
    expect(normalizeVideoOverlayColor(''), 'black@0.3');
    expect(normalizeVideoOverlayColor('#FF0000'), '0xFF0000@0.3');
    expect(normalizeVideoOverlayColor('#fafafa'), '0xFAFAFA@0.3');
    expect(normalizeVideoOverlayColor('#80FF0000'), '0xFF0000@0.501961');
    expect(normalizeVideoOverlayColor('blue'), 'blue@0.3');
    expect(normalizeVideoOverlayColor('red@0.25'), 'red@0.25');
  });

  test('parses lowercase hex color for blend filters', () {
    expect(parseVideoColorAndAlpha('#fafafa'), ('0xFAFAFA', 0.3));
    expect(parseVideoColorAndAlpha('#80fafafa'), (
      '0xFAFAFA',
      0.5019607843137255,
    ));
  });

  test('parses ffmpeg overlay positions and sizes', () {
    expect(parseVideoOverlayPosition('center'), '(W-w)/2:(H-h)/2');
    expect(parseVideoOverlayPosition('bottom'), '(W-w)/2:H-h');
    expect(parseVideoOverlayPosition('20:40'), '20:40');
    expect(parseVideoOverlaySize('iw/2:ih/3'), ('iw/2', 'ih/3'));
    expect(parseVideoOverlaySize('bad'), ('iw', 'ih'));
  });

  test('builds blur and overlay ffmpeg filter graph', () {
    final filter = buildVideoFilterComplex(
      mode: VideoEffectMode.both,
      blurSigma: 7,
      overlayColor: '#80FF0000',
      overlayPosition: 'center',
      overlaySize: 'iw/2:ih/2',
      overlayMethod: VideoOverlayMethod.overlay,
      blendMode: 'overlay',
      blendOpacity: null,
      duration: 3.5,
    );

    expect(
      filter,
      '[0:v]gblur=sigma=7.0,'
      'drawbox=x=(iw-iw/2)/2:y=(ih-ih/2)/2:w=iw/2:h=ih/2:'
      'color=0xFF0000@0.501961:t=fill[vout]',
    );
  });

  test('builds blend ffmpeg filter graph with explicit opacity', () {
    final filter = buildVideoFilterComplex(
      mode: VideoEffectMode.overlay,
      blurSigma: 5,
      overlayColor: 'red@0.3',
      overlayPosition: 'center',
      overlaySize: 'iw/2:ih/2',
      overlayMethod: VideoOverlayMethod.blend,
      blendMode: 'multiply',
      blendOpacity: 0.7,
      duration: 8,
    );

    expect(
      filter,
      '[0:v]format=rgba[base];'
      'color=c=red:s=16x16:d=8.0,format=rgba[c];'
      '[c][base]scale2ref=w=iw:h=ih[overlay][base2];'
      '[base2][overlay]blend=all_mode=multiply:all_opacity=0.7[vout]',
    );
  });

  test(
    'builds finite drawbox overlay filter without generated color source',
    () {
      final filter = buildVideoFilterComplex(
        mode: VideoEffectMode.overlay,
        blurSigma: 5,
        overlayColor: 'red@0.3',
        overlayPosition: 'center',
        overlaySize: 'iw/2:ih/2',
        overlayMethod: VideoOverlayMethod.overlay,
        blendMode: 'overlay',
        blendOpacity: null,
        duration: 0,
      );

      expect(
        filter,
        '[0:v]drawbox=x=(iw-iw/2)/2:y=(ih-ih/2)/2:w=iw/2:h=ih/2:'
        'color=red@0.3:t=fill[vout]',
      );
      expect(filter, isNot(contains('color=c=')));
      expect(filter, isNot(contains('scale2ref')));
    },
  );

  test('rejects blend filter graph when video duration is unknown', () {
    expect(
      () => buildVideoFilterComplex(
        mode: VideoEffectMode.overlay,
        blurSigma: 5,
        overlayColor: 'red@0.3',
        overlayPosition: 'center',
        overlaySize: 'iw/2:ih/2',
        overlayMethod: VideoOverlayMethod.blend,
        blendMode: 'overlay',
        blendOpacity: null,
        duration: 0,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('drawbox overlay filter does not depend on video duration', () {
    final filter = buildVideoFilterComplex(
      mode: VideoEffectMode.overlay,
      blurSigma: 5,
      overlayColor: 'red@0.3',
      overlayPosition: 'center',
      overlaySize: 'iw/2:ih/2',
      overlayMethod: VideoOverlayMethod.overlay,
      blendMode: 'overlay',
      blendOpacity: null,
      duration: 0,
    );

    expect(filter, contains('drawbox='));
    expect(filter, isNot(contains('color=c=')));
    expect(filter, isNot(contains(':d=')));
  });

  test('builds ffmpeg arguments with controllable encoding options', () {
    final args = buildVideoFfmpegArguments(
      inputFile: '/tmp/in.mp4',
      outputFile: '/tmp/out.mp4',
      filterComplex: '[0:v]gblur=sigma=5.0[vout]',
      vcodec: 'libx264',
      crf: 18,
      preset: 'medium',
      pixFmt: 'yuv420p',
      bitrate: '',
      faststart: true,
      acodec: VideoAudioCodec.aac,
      audioBitrate: '192k',
    );

    expect(args, [
      '-i',
      '/tmp/in.mp4',
      '-filter_complex',
      '[0:v]gblur=sigma=5.0[vout]',
      '-map',
      '[vout]',
      '-map',
      '0:a?',
      '-c:v',
      'libx264',
      '-crf',
      '18',
      '-preset',
      'medium',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-movflags',
      '+faststart',
      '-y',
      '/tmp/out.mp4',
    ]);
  });

  test('generates word timestamps for latin text', () {
    final timestamps = generateWordTimestamps('hello world', 2);

    expect(timestamps, hasLength(2));
    expect(timestamps.first.toJson(), {
      'word': 'hello',
      'start': 0.0,
      'end': 1.0,
    });
    expect(timestamps.last.toJson(), {
      'word': 'world',
      'start': 1.0,
      'end': 2.0,
    });
  });

  test('generates character timestamps for cjk text', () {
    final timestamps = generateWordTimestamps('你好', 2);

    expect(timestamps.map((item) => item.word), ['你', '好']);
    expect(timestamps.map((item) => item.start), [0.0, 1.0]);
    expect(timestamps.map((item) => item.end), [1.0, 2.0]);
  });
}

class _StubApiMappingService extends ApiMappingService {
  @override
  Future<List<ApiMappingContractOption>> listBundledContracts() async {
    return const <ApiMappingContractOption>[
      ApiMappingContractOption(
        fileName: 'demo.yaml',
        endpoint: '/backend/default',
        description: '测试接口',
      ),
    ];
  }
}

class _SyncResultApiMappingService extends ApiMappingService {
  @override
  Future<bool> configExists(String projectRoot) async => false;

  @override
  Future<ApiMappingOperationResult> sync(
    ApiMappingFormInput input, {
    ApiMappingLegacyConflictResolution? legacyConflictResolution,
  }) async {
    return const ApiMappingOperationResult(
      title: '同步完成',
      message: '已生成 14 个文件。新增接口参数 0 个。',
      projectRoot: '/tmp/project',
      generatedFiles: <String>[
        'tool/api_mapping/change_report.md',
        'lib/network/networkDefine.g.dart',
      ],
      reportText: '详细同步报告',
    );
  }
}

class _FakeFirebaseCrashDataSource implements FirebaseCrashDataSource {
  @override
  Future<String> buildBugfixContext({
    required String projectId,
    required String appId,
    String issueName = '',
    String issueId = '',
    String repositoryPath = '',
    int eventPageSize = 10,
  }) async {
    return firebaseCrashContextText(
      issue: FirebaseCrashIssue.fromJson({
        'name': 'projects/demo/apps/1:demo:ios:abc/issues/issue-1',
        'id': 'issue-1',
        'title': 'Fatal Exception',
      }),
      events: [
        FirebaseCrashEvent.fromJson({
          'name': 'projects/demo/apps/1:demo:ios:abc/events/event-1',
          'eventId': 'event-1',
          'eventTime': '2026-09-09T10:00:00Z',
        }),
      ],
      sourceHints: const ['lib/main.dart'],
    );
  }

  @override
  Future<FirebaseCrashIssue> getIssue({required String issueName}) async {
    return FirebaseCrashIssue.fromJson({
      'name': issueName,
      'id': 'issue-1',
      'title': 'Fatal Exception',
    });
  }

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashRecord>> listCrashRecords({
    required String projectId,
    required String appId,
    int pageSize = 25,
    bool forceRefresh = false,
  }) async {
    return FirebaseCrashQueryResult<FirebaseCrashRecord>(
      items: parseFirebaseCrashRecordsFromReport({
        'name': 'projects/demo/apps/1:demo:ios:abc/reports/topIssues',
        'groups': [
          {
            'issue': {
              'id': 'issue-1',
              'title': 'Fatal Exception',
              'errorType': 'FATAL',
            },
            'intervals': [
              {'eventsCount': '1'},
            ],
          },
        ],
      }),
      raw: const {
        'scannedReportNames': <String>['topIssues'],
      },
    );
  }

  @override
  Future<Map<String, Object?>> getReport({
    required String reportName,
    int pageSize = 25,
    String filterJson = '',
    String pageToken = '',
  }) async {
    return {'name': reportName, 'groups': <Object>[]};
  }

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashEvent>> listEvents({
    required String projectId,
    required String appId,
    String issueId = '',
    String filterJson = '',
    int pageSize = 10,
    String pageToken = '',
  }) async {
    return FirebaseCrashQueryResult<FirebaseCrashEvent>(
      items: [
        FirebaseCrashEvent.fromJson({
          'name': 'projects/demo/apps/1:demo:ios:abc/events/event-1',
          'eventId': 'event-1',
        }),
      ],
      raw: const {'events': <Object>[]},
    );
  }

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashReport>> listReports({
    required String projectId,
    required String appId,
    int pageSize = 25,
    String pageToken = '',
  }) async {
    return FirebaseCrashQueryResult<FirebaseCrashReport>(
      items: [
        FirebaseCrashReport.fromJson({
          'name': 'projects/demo/apps/1:demo:ios:abc/reports/report-1',
          'displayName': 'Top crashes',
        }),
      ],
      raw: const {'reports': <Object>[]},
    );
  }
}

class _OutputFirebaseCrashService extends FirebaseCrashService {
  @override
  Future<FirebaseServiceAccountCredential?> loadCachedCredential() async =>
      null;

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashRecord>> listCrashRecords({
    required String projectId,
    required String appId,
    int pageSize = 25,
    bool forceRefresh = false,
  }) async {
    return FirebaseCrashQueryResult<FirebaseCrashRecord>(
      items: [
        FirebaseCrashRecord(
          issueId: 'issue-1',
          issueName: 'projects/demo/apps/app/issues/issue-1',
          title: 'RunnerViewController.viewDidLoad()',
          subtitle: 'Fatal signal 11',
          errorType: 'FATAL',
          state: 'OPEN',
          eventsCount: 7,
          impactedUsersCount: 3,
          sessionsCount: 6,
          raw: const {'id': 'issue-1'},
        ),
      ],
      raw: const {
        'scannedReportNames': <String>['topIssues'],
      },
    );
  }
}

class _EventStackFirebaseCrashService extends _OutputFirebaseCrashService {
  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashEvent>> listEvents({
    required String projectId,
    required String appId,
    String issueId = '',
    String filterJson = '',
    int pageSize = 10,
    String pageToken = '',
  }) async {
    return FirebaseCrashQueryResult<FirebaseCrashEvent>(
      items: [
        FirebaseCrashEvent.fromJson({
          'name':
              'projects/xuanwu-1e7ac/apps/1:718659840485:ios:134238dfc9d993070e670c/events/d6d37ebfe22b42b4a2ddc442b7656974',
          'eventId': 'd6d37ebfe22b42b4a2ddc442b7656974',
          'eventTime': '2026-09-10T09:30:00Z',
          'platform': 'IOS',
          'version': {'displayVersion': '1.2.3', 'buildVersion': '456'},
          'threads': [
            {
              'name': 'main',
              'crashed': true,
              'frames': [
                {
                  'symbol': 'Davinci.CameraViewController.capture()',
                  'file': 'CameraViewController.swift',
                  'line': '88',
                  'library': 'Davinci',
                  'address': '0x0000000101111111',
                },
              ],
            },
          ],
        }),
      ],
      raw: const {'events': <Object>[]},
    );
  }
}

class _RecordingFirebaseCrashDataSource extends _FakeFirebaseCrashDataSource {
  final forceRefreshValues = <bool>[];

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashRecord>> listCrashRecords({
    required String projectId,
    required String appId,
    int pageSize = 25,
    bool forceRefresh = false,
  }) async {
    forceRefreshValues.add(forceRefresh);
    return super.listCrashRecords(
      projectId: projectId,
      appId: appId,
      pageSize: pageSize,
      forceRefresh: forceRefresh,
    );
  }
}

class _ControlledFirebaseDsymUploadService extends FirebaseDsymUploadService {
  _ControlledFirebaseDsymUploadService();

  final _completer = Completer<FirebaseDsymUploadResult>();

  @override
  Future<FirebaseDsymUploadResult> upload(
    FirebaseDsymUploadConfig config, {
    FirebaseDsymUploadProgressCallback? onProgress,
  }) {
    onProgress?.call(FirebaseDsymUploadStage.uploading);
    return _completer.future;
  }

  void completeSuccess() {
    _completer.complete(
      FirebaseDsymUploadResult(
        config: const FirebaseDsymUploadConfig(
          uploadSymbolsPath: '/tmp/upload-symbols',
          googleServiceInfoPath: '/tmp/GoogleService-Info.plist',
          appId: '',
          platform: FirebaseDsymPlatform.ios,
          dsymPath: '/tmp/App.dSYM',
        ),
        commandPreview: "'/tmp/upload-symbols' '--' '/tmp/App.dSYM'",
        stdout: 'uploaded from test',
        stderr: '',
        exitCode: 0,
        completedAt: DateTime(2026, 9, 22, 10, 30),
      ),
    );
  }
}

Future<void> _createApiMappingOutputDirectories(Directory project) async {
  for (final directory in const <String>[
    'lib/network',
    'lib/sensor',
    'lib/track',
  ]) {
    await Directory('${project.path}/$directory').create(recursive: true);
  }
}

ApiMappingFormInput _legacyApiMappingInput(String projectRoot) {
  return ApiMappingFormInput(
    projectRoot: projectRoot,
    app: 'legacy_app',
    appVersion: '1.0.0',
    appKey: 'legacy-app-key',
    dartOutput: 'lib/network/networkDefine.g.dart',
    classPrefix: 'LG',
    classSuffix: 'Interface',
    mappedNameMember: 'interfaceName',
    sensorLocalNamePrefix: 'lg_',
    sensorDartOutput: 'lib/sensor/sensorDefine.g.dart',
    sensorEventClassName: 'LGSensorEvents',
    sensorEventPropertyClassName: 'LGSensorEventProperties',
    sensorUserPropertyClassName: 'LGSensorUserProperties',
    backendLocalNamePrefix: 'lg_',
    backendDartOutput: 'lib/track/backendTrackDefine.g.dart',
    backendEventClassName: 'LGBackendTrackEvents',
    endpoints: const <ApiMappingEndpointInput>[],
  );
}

const voiceConfigJson = '''
[
  {
    "identifier": "Achernar",
    "name": {"en": "Sunny", "zh": "小桑"},
    "gender": "Female"
  },
  {
    "identifier": "Achird",
    "name": {"en": "Leo", "zh": "里奥"},
    "gender": "Male"
  }
]
''';

const firebaseServiceAccountJson = '''
{
  "type": "service_account",
  "project_id": "demo-project",
  "private_key_id": "private-key-id-123456789",
  "private_key": "-----BEGIN PRIVATE KEY-----\\nabc\\n-----END PRIVATE KEY-----\\n",
  "client_email": "firebase-adminsdk@example.iam.gserviceaccount.com"
}
''';

String _plistXml({
  required String name,
  required String bundleId,
  required String executable,
}) {
  return '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleIdentifier</key><string>$bundleId</string>
  <key>CFBundleExecutable</key><string>$executable</string>
</dict></plist>
''';
}

String _profileXml({required String bundleId}) {
  return '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>Name</key><string>$bundleId</string>
  <key>Entitlements</key><dict>
    <key>application-identifier</key>
    <string>H6T46C3NS6.$bundleId</string>
  </dict>
</dict></plist>
''';
}

String? _plistString(String text, String key) {
  final parts = key.split('.');
  var scope = text;
  for (var index = 0; index < parts.length; index++) {
    final match = RegExp(
      '<key>${RegExp.escape(parts[index])}</key>\\s*'
      '(<string>([^<]*)</string>|<dict>(.*?)</dict>)',
      dotAll: true,
    ).firstMatch(scope);
    if (match == null) return null;
    if (index == parts.length - 1) return match.group(2);
    scope = match.group(3) ?? '';
  }
  return null;
}
