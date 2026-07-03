import 'dart:convert';
import 'dart:typed_data';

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
