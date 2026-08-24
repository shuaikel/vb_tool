import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' as archive;
import 'package:api_mapping_cli/api_mapping_cli.dart' as api_mapping;
import 'package:flutter/material.dart';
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
    expect(find.text('ASR 时间戳'), findsOneWidget);
    expect(find.text('IPA 安装'), findsOneWidget);
    expect(find.text('IPA 提取'), findsOneWidget);
    expect(find.text('图片纠偏'), findsOneWidget);
    expect(find.text('视频模糊叠加'), findsOneWidget);
    expect(find.text('Apple SKU 查询'), findsNothing);
    expect(find.text('周报生成'), findsNothing);
    expect(find.byIcon(Icons.record_voice_over_rounded), findsOneWidget);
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
      await tester.pumpWidget(const XwToolApp());
      await tester.pump(const Duration(milliseconds: 4000));
      await tester.pumpAndSettle();

      await tester.tap(find.text('IPA 提取'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Apple Configurator IPA 提取'), findsOneWidget);
      expect(find.text('缓存目录'), findsOneWidget);
      expect(find.text('输出目录'), findsOneWidget);
      expect(find.text('扫描一次'), findsOneWidget);
      expect(find.text('开始监听'), findsOneWidget);
    },
  );

  testWidgets('image deskew page exposes method and output controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('图片纠偏'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('图片纠偏'), findsWidgets);
    expect(find.text('图片路径'), findsOneWidget);
    expect(find.text('输出路径'), findsOneWidget);
    expect(find.text('纠偏方式'), findsOneWidget);
    expect(find.text('处理后端'), findsOneWidget);
    expect(find.text('基于轮廓'), findsOneWidget);
    expect(find.text('纯 Dart'), findsOneWidget);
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

  test('image deskew methods and backends map to arguments and labels', () {
    expect(imageDeskewMethodValue(ImageDeskewMethod.contour), 'contour');
    expect(imageDeskewMethodValue(ImageDeskewMethod.hough), 'hough');
    expect(imageDeskewMethodLabel(ImageDeskewMethod.contour), '基于轮廓');
    expect(imageDeskewMethodLabel(ImageDeskewMethod.hough), 'Hough 变换');
    expect(parseImageDeskewMethod('hough'), ImageDeskewMethod.hough);
    expect(parseImageDeskewMethod('contour'), ImageDeskewMethod.contour);
    expect(imageDeskewBackendValue(ImageDeskewBackend.dart), 'dart');
    expect(imageDeskewBackendValue(ImageDeskewBackend.native), 'native');
    expect(imageDeskewBackendLabel(ImageDeskewBackend.dart), '纯 Dart');
    expect(
      imageDeskewBackendLabel(ImageDeskewBackend.native),
      '原生 MethodChannel',
    );
    expect(parseImageDeskewBackend('native'), ImageDeskewBackend.native);
    expect(parseImageDeskewBackend('dart'), ImageDeskewBackend.dart);
  });

  test('parses image deskew result', () {
    final result = ImageDeskewResult.fromJson({
      'inputPath': '/tmp/in.png',
      'outputPath': '/tmp/out.png',
      'method': 'hough',
      'backend': 'native',
      'angle': -3.25,
      'width': 1024,
      'height': 768,
    });

    expect(result.method, ImageDeskewMethod.hough);
    expect(result.backend, ImageDeskewBackend.native);
    expect(result.angle, -3.25);
    expect(result.width, 1024);
    expect(result.height, 768);
    expect(formatImageDeskewSummary(result), contains('Hough 变换'));
    expect(formatImageDeskewSummary(result), contains('-3.25°'));
  });

  test('image deskew service runs app internal dart deskew', () async {
    final temp = await Directory.systemTemp.createTemp('xwtool-deskew-test-');
    addTearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    final input = File('${temp.path}/input.png');
    final output = File('${temp.path}/output.png');
    final houghOutput = File('${temp.path}/output_hough.png');
    await input.writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAtUlEQVRoBdXBQQEDQRAEoS7/oomB7P8Gwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrDLwi4LuyzssrC3ah+APYQ9VPsM7J+wt2ofgD2EXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ2WdhlYZeFXRZ22Q8tmsiBGOiazAAAAABJRU5ErkJggg==',
      ),
    );

    final result = await ImageDeskewService().deskew(
      inputPath: input.path,
      outputPath: output.path,
      method: ImageDeskewMethod.contour,
      backend: ImageDeskewBackend.dart,
    );

    expect(result.method, ImageDeskewMethod.contour);
    expect(result.backend, ImageDeskewBackend.dart);
    expect(result.outputPath, output.path);
    expect(result.width, greaterThan(0));
    expect(result.height, greaterThan(0));
    expect(await output.exists(), isTrue);

    final houghResult = await ImageDeskewService().deskew(
      inputPath: input.path,
      outputPath: houghOutput.path,
      method: ImageDeskewMethod.hough,
      backend: ImageDeskewBackend.dart,
    );

    expect(houghResult.method, ImageDeskewMethod.hough);
    expect(houghResult.backend, ImageDeskewBackend.dart);
    expect(houghResult.outputPath, houghOutput.path);
    expect(houghResult.width, greaterThan(0));
    expect(houghResult.height, greaterThan(0));
    expect(await houghOutput.exists(), isTrue);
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

  testWidgets('weekly report page exposes repository and schedule inputs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: WeeklyReportPage()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('仓库与排期'), findsOneWidget);
    expect(find.text('仓库地址或本地路径'), findsOneWidget);
    expect(find.text('项目排期表'), findsOneWidget);
    expect(find.text('生成周报'), findsOneWidget);
  });

  testWidgets('api mapping page exposes project and generation controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ApiMappingPage()));
    await tester.pump();

    expect(find.text('接口映射生成'), findsOneWidget);
    expect(find.text('Flutter 项目目录'), findsOneWidget);
    expect(find.text('接口参数生成'), findsOneWidget);
    expect(find.text('埋点生成'), findsOneWidget);
    expect(find.text('Endpoint'), findsOneWidget);
    expect(find.text('Swagger v2 JSON（可选）'), findsOneWidget);
    expect(find.text('初始化'), findsOneWidget);
    expect(find.text('同步生成'), findsOneWidget);
    expect(find.text('刷新契约'), findsOneWidget);
    expect(find.text('检查差异'), findsOneWidget);
    expect(find.text('导出字段映射'), findsOneWidget);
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

  test('api mapping initialize skips projects with existing config', () async {
    final project = await Directory.systemTemp.createTemp('xwtool_mapping_');
    addTearDown(() => project.delete(recursive: true));
    final mappingDirectory = Directory('${project.path}/tool/api_mapping');
    await mappingDirectory.create(recursive: true);
    await File(
      '${mappingDirectory.path}/app_contract.yaml',
    ).writeAsString('schemaVersion: 1');

    final result = await ApiMappingService().initialize(
      ApiMappingFormInput(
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
      ),
    );

    expect(result.title, '已有配置');
  });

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
      expect(csv, contains('"routerName","p_'));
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
    await tester.pumpWidget(const XwToolApp());
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('本地 OCR'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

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

  test('calculates current natural week range from monday to next monday', () {
    final range = currentNaturalWeekRange(DateTime(2026, 7, 8, 16, 30));

    expect(range.start, DateTime(2026, 7, 6));
    expect(range.endExclusive, DateTime(2026, 7, 13));
    expect(formatWeeklyReportDateRange(range), '2026.07.06-2026.07.12');
  });

  test('parses weekly report repository input with de-duplication', () {
    final repositories = parseWeeklyReportRepositoryInput('''
/Users/shuaike/Desktop/code/AIListen
https://gitlab.example.com/app/ios.git
/Users/shuaike/Desktop/code/AIListen
''');

    expect(repositories, [
      '/Users/shuaike/Desktop/code/AIListen',
      'https://gitlab.example.com/app/ios.git',
    ]);
  });

  test('parses schedule rows assigned to target owner', () {
    final items = parseWeeklyScheduleTable(
      '''
项目,需求,负责人,状态,排期
AIListen,订阅页优化,帅科,开发中,1.1.0
AIListen,服务端接口,张三,开发中,1.1.0
XWTool,周报生成,帅科,已完成,工具箱
''',
      sourceName: 'plan.csv',
      ownerKeyword: '帅科',
    );

    expect(items.map((item) => item.project), ['AIListen', 'XWTool']);
    expect(items.map((item) => item.title), ['订阅页优化', '周报生成']);
  });

  test('parses xlsx schedule rows assigned to target owner', () {
    final bytes = _buildWeeklyScheduleWorkbookBytes();

    final items = parseWeeklyScheduleXlsxBytes(
      bytes,
      sourceName: 'plan.xlsx',
      ownerKeyword: '帅科',
    );

    expect(items.length, 1);
    expect(items.single.project, 'AIListen');
    expect(items.single.title, '订阅页优化');
  });

  test('generates concise weekly report grouped by project', () {
    final result = buildWeeklyReportResult(
      range: WeeklyReportRange(
        start: DateTime(2026, 7, 6),
        endExclusive: DateTime(2026, 7, 13),
      ),
      commits: [
        WeeklyGitCommit(
          project: 'AIListen',
          hash: 'abc123',
          author: 'shuaike',
          email: 's@example.com',
          date: DateTime(2026, 7, 7),
          subject: '优化订阅页 SKU 默认周期文案',
        ),
        WeeklyGitCommit(
          project: 'AIListen',
          hash: 'def456',
          author: 'shuaike',
          email: 's@example.com',
          date: DateTime(2026, 7, 8),
          subject: '重构音色语言映射逻辑',
        ),
      ],
      schedules: [
        WeeklyScheduleItem(
          project: 'AIListen',
          title: '1.1.0 订阅页优化',
          owner: '帅科',
          status: '开发中',
          plan: '1.1.0',
          sourceName: 'plan.csv',
        ),
      ],
    );

    expect(result.text, contains('AIListen'));
    expect(result.text, contains('本周主要围绕 1.1.0'));
    expect(result.text, contains('订阅页优化'));
    expect(result.text, contains('音色语言映射'));
  });

  test(
    'summarizes weekly report by work themes instead of raw git subjects',
    () {
      final result = buildWeeklyReportResult(
        range: WeeklyReportRange(
          start: DateTime(2026, 7, 6),
          endExclusive: DateTime(2026, 7, 13),
        ),
        commits: [
          WeeklyGitCommit(
            project: 'AIListen',
            hash: 'abc123',
            author: 'shuaike',
            email: 's@example.com',
            date: DateTime(2026, 7, 7),
            subject: 'fix: SKU 默认周期文案',
          ),
          WeeklyGitCommit(
            project: 'AIListen',
            hash: 'def456',
            author: 'shuaike',
            email: 's@example.com',
            date: DateTime(2026, 7, 8),
            subject: 'refactor: 整理 la_voice_model 语言注册和音色映射',
          ),
          WeeklyGitCommit(
            project: 'AIListen',
            hash: 'ghi789',
            author: 'shuaike',
            email: 's@example.com',
            date: DateTime(2026, 7, 9),
            subject: 'fix: 协议链接赋值和试听音频缺失',
          ),
          WeeklyGitCommit(
            project: 'AIListen',
            hash: 'jkl012',
            author: 'shuaike',
            email: 's@example.com',
            date: DateTime(2026, 7, 9),
            subject: 'Merge branch develop into feature/voice',
          ),
        ],
        schedules: [
          WeeklyScheduleItem(
            project: 'AIListen',
            title: '1.1.0 订阅页优化',
            owner: '帅科',
            status: '开发中',
            plan: '1.1.0',
            sourceName: 'plan.xlsx',
          ),
          WeeklyScheduleItem(
            project: 'AIListen',
            title: '音色主页语言与口音适配',
            owner: '帅科',
            status: '联调中',
            plan: '1.1.0',
            sourceName: 'plan.xlsx',
          ),
        ],
      );

      expect(result.text, contains('本周主要围绕 1.1.0 版本需求收尾'));
      expect(result.text, contains('多语言业务映射与音色模型'));
      expect(result.text, contains('订阅页、协议链接、试听音频'));
      expect(result.text, isNot(contains('fix:')));
      expect(result.text, isNot(contains('Merge branch')));
    },
  );

  test('builds ai weekly report prompt from structured work context', () {
    final context = buildWeeklyAiSummaryContext(
      range: WeeklyReportRange(
        start: DateTime(2026, 7, 6),
        endExclusive: DateTime(2026, 7, 13),
      ),
      projects: [
        WeeklyProjectReport(
          project: 'AIListen',
          commits: [
            WeeklyGitCommit(
              project: 'AIListen',
              hash: 'abc123',
              author: 'shuaike',
              email: 's@example.com',
              date: DateTime(2026, 7, 7),
              subject: 'fix: SKU 默认周期文案',
            ),
          ],
          schedules: [
            WeeklyScheduleItem(
              project: 'AIListen',
              title: '1.1.0 订阅页优化',
              owner: '帅科',
              status: '开发中',
              plan: '1.1.0',
              sourceName: 'plan.xlsx',
            ),
          ],
          summary: '',
        ),
      ],
    );

    expect(context, contains('请基于以下结构化工作依据生成中文周报'));
    expect(context, contains('不要逐条罗列 Git 提交'));
    expect(context, contains('AIListen'));
    expect(context, contains('SKU 默认周期文案'));
  });

  test('parses openai responses api text output', () {
    final text = parseWeeklyAiResponseText({
      'output': [
        {
          'content': [
            {'type': 'output_text', 'text': '本周主要围绕版本收尾展开。'},
          ],
        },
      ],
    });

    expect(text, '本周主要围绕版本收尾展开。');
  });

  test('parses anthropic messages api text output', () {
    final text = parseWeeklyAnthropicResponseText({
      'content': [
        {'type': 'text', 'text': '本周主要围绕 Claude 总结能力接入展开。'},
      ],
    });

    expect(text, '本周主要围绕 Claude 总结能力接入展开。');
  });

  test('builds opencode weekly summary arguments with model', () {
    final args = buildWeeklyOpencodeArguments(
      model: 'anthropic/claude-sonnet-4-5',
      prompt: '生成周报',
    );

    expect(args, ['run', '--model', 'anthropic/claude-sonnet-4-5', '生成周报']);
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

    await tester.tap(find.text('视频模糊叠加'));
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

List<int> _buildWeeklyScheduleWorkbookBytes() {
  final workbook = archive.Archive()
    ..addFile(
      archive.ArchiveFile.bytes(
        'xl/workbook.xml',
        utf8.encode('''
<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="排期" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>
'''),
      ),
    )
    ..addFile(
      archive.ArchiveFile.bytes(
        'xl/_rels/workbook.xml.rels',
        utf8.encode('''
<Relationships>
  <Relationship Id="rId1" Target="worksheets/sheet1.xml"/>
</Relationships>
'''),
      ),
    )
    ..addFile(
      archive.ArchiveFile.bytes(
        'xl/worksheets/sheet1.xml',
        utf8.encode('''
<worksheet>
  <sheetData>
    <row r="1">
      <c r="A1" t="inlineStr"><is><t>项目</t></is></c>
      <c r="B1" t="inlineStr"><is><t>需求</t></is></c>
      <c r="C1" t="inlineStr"><is><t>负责人</t></is></c>
      <c r="D1" t="inlineStr"><is><t>状态</t></is></c>
      <c r="E1" t="inlineStr"><is><t>排期</t></is></c>
    </row>
    <row r="2">
      <c r="A2" t="inlineStr"><is><t>AIListen</t></is></c>
      <c r="B2" t="inlineStr"><is><t>订阅页优化</t></is></c>
      <c r="C2" t="inlineStr"><is><t>帅科</t></is></c>
      <c r="D2" t="inlineStr"><is><t>开发中</t></is></c>
      <c r="E2" t="inlineStr"><is><t>1.1.0</t></is></c>
    </row>
    <row r="3">
      <c r="A3" t="inlineStr"><is><t>AIListen</t></is></c>
      <c r="B3" t="inlineStr"><is><t>服务端接口</t></is></c>
      <c r="C3" t="inlineStr"><is><t>张三</t></is></c>
      <c r="D3" t="inlineStr"><is><t>开发中</t></is></c>
      <c r="E3" t="inlineStr"><is><t>1.1.0</t></is></c>
    </row>
  </sheetData>
</worksheet>
'''),
      ),
    );
  return archive.ZipEncoder().encodeBytes(workbook);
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
