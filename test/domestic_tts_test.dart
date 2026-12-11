import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xw_tool/src/domestic_tts_service.dart';
import 'package:xw_tool/src/domestic_tts_catalog.dart';

Stream<List<int>> chunks(String text) =>
    Stream.fromIterable(utf8.encode(text).map((byte) => [byte]));

void main() {
  test('Qwen sends raw voice, matching 3.0 model and requested language', () {
    final request = buildDomesticTtsRequest(
      const DomesticTtsOptions(
        provider: DomesticTtsProvider.qwen,
        voice: 'longanfengyue',
        text: '[sighs] 你好 [laughs][none]',
        language: 'fr-FR',
      ),
    );
    expect(request['model'], 'qwen-audio-3.0-tts-flash');
    expect(request['input'], {
      'text': '[sighing] 你好 [laughing]',
      'voice': 'longanfengyue',
      'format': 'mp3',
      'sample_rate': 24000,
      'language_hints': ['fr'],
    });
  });

  test('MiniMax maps only the leading emotion and preserves body brackets', () {
    final request = buildDomesticTtsRequest(
      const DomesticTtsOptions(
        provider: DomesticTtsProvider.minimax,
        voice: 'actual-system-id',
        text: '[excited] 你好 [crying]',
        model: 'speech-2.8-hd',
        language: 'Japanese',
      ),
    );
    expect(request['text'], '你好 [crying]');
    expect(request['model'], 'speech-2.8-hd');
    expect(request['language_boost'], 'Japanese');
    expect(request['stream'], false);
    expect(request['output_format'], 'hex');
    expect(request['voice_setting'], {
      'voice_id': 'actual-system-id',
      'speed': 1.0,
      'vol': 1.0,
      'pitch': 0,
      'emotion': 'happy',
    });
    expect(mapMiniMaxTag('[gasp] 啊').$1, '(gasps) 啊');
    expect(mapMiniMaxTag('[unknown] 啊').$1, '[unknown] 啊');
    expect(mapMiniMaxTag('[none] 啊').$1, '啊');
  });

  test('Doubao sends JSON string additions and allows unlisted speakers', () {
    final request = buildDomesticTtsRequest(
      const DomesticTtsOptions(
        provider: DomesticTtsProvider.doubao,
        voice: 'custom-speaker',
        text: '[whispers] 你好 [laughs]',
        language: 'ja',
      ),
    );
    final params = request['req_params'] as Map;
    expect(params['speaker'], 'custom-speaker');
    expect(params['text'], '你好 [laughs]');
    expect(jsonDecode(params['additions'] as String), {
      'max_length_to_filter_parenthesis': 0,
      'context_texts': ['请以轻声耳语的语气朗读，保持原文内容。'],
      'explicit_language': 'ja',
    });
  });

  test('tag-only and empty inputs are rejected', () {
    for (final provider in DomesticTtsProvider.values) {
      expect(
        () => buildDomesticTtsRequest(
          DomesticTtsOptions(provider: provider, voice: 'id', text: '[none]'),
        ),
        throwsA(isA<DomesticTtsException>()),
      );
    }
  });

  test('catalog retains all source voices and model grouping', () {
    expect(QwenVoiceCatalog.voices.length, 83);
    expect(DoubaoVoiceCatalog.voices.length, 445);
    expect(
      QwenVoiceCatalog.modelFor('longyuan_v3.1'),
      'qwen-audio-3.1-tts-flash',
    );
    expect(
      DoubaoVoiceCatalog.find('zh_female_vv_uranus_bigtts')?.name,
      'Vivi 2.0',
    );
    expect(DoubaoVoiceCatalog.find('ICL_zh_female_keainvsheng_tob'), isNotNull);
  });

  test(
    'Qwen decodes fragmented SSE, CRLF, UTF8 and final event without newline',
    () async {
      final result = await decodeQwenEvents(
        chunks(
          ': 心跳\r\ndata: {"output":{"audio":{"data":"AQID"}},"usage":{"characters":3}}\r\n\r\n'
          'data: {"output":{"audio":{"data":"BAU="},"finish_reason":"stop"},"usage":{"characters":5}}',
        ),
      );
      expect(result.audio, [1, 2, 3, 4, 5]);
      expect(result.billedCharacters, 5);
    },
  );

  test(
    'Qwen rejects truncated streams and server errors without leaking details',
    () async {
      await expectLater(
        decodeQwenEvents(
          chunks('data: {"output":{"audio":{"data":"AQID"}}}\n\n'),
        ),
        throwsA(isA<DomesticTtsException>()),
      );
      await expectLater(
        decodeQwenEvents(
          chunks('data: {"code":"BadRequest","message":"secret-api-key"}\n\n'),
        ),
        throwsA(
          predicate(
            (e) =>
                e is DomesticTtsException &&
                !e.toString().contains('secret-api-key'),
          ),
        ),
      );
    },
  );

  test(
    'Doubao consumes audio events and requires successful session completion',
    () async {
      final result = await decodeDoubaoEvents(
        chunks(
          'event: 350\ndata: {"code":0}\n\n'
          'event: 352\ndata: {"code":0,"data":"AQID"}\n\n'
          'event: 152\ndata: {"code":20000000,"usage":{"text_words":7}}\n\n',
        ),
      );
      expect(result.audio, [1, 2, 3]);
      expect(result.billedCharacters, 7);
      await expectLater(
        decodeDoubaoEvents(
          chunks('event: 352\ndata: {"code":0,"data":"AQID"}\n\n'),
        ),
        throwsA(isA<DomesticTtsException>()),
      );
      await expectLater(
        decodeDoubaoEvents(
          chunks('event: 153\ndata: {"code":45000000,"message":"secret"}\n\n'),
        ),
        throwsA(
          predicate(
            (e) =>
                e is DomesticTtsException && !e.toString().contains('secret'),
          ),
        ),
      );
    },
  );

  test('SSE cancellation interrupts a stalled stream', () async {
    for (final decoder in [decodeQwenEvents, decodeDoubaoEvents]) {
      final stream = StreamController<List<int>>();
      final cancel = DomesticTtsCancellation();
      final future = decoder(stream.stream, cancellation: cancel);
      final assertion = expectLater(
        future,
        throwsA(isA<DomesticTtsException>()),
      );
      cancel.cancel();
      await assertion.timeout(const Duration(seconds: 2));
      await stream.close();
    }
  });

  test('MiniMax rejects incomplete and malformed hex audio', () {
    expect(
      decodeMiniMaxAudio({
        'base_resp': {'status_code': 0},
        'data': {'status': 2, 'audio': '0102ff'},
        'extra_info': {'usage_characters': 8},
      }).audio,
      [1, 2, 255],
    );
    for (final data in [
      {'status': 1, 'audio': '0102'},
      {'status': 2, 'audio': 'xyz'},
      {'status': 2, 'audio': ''},
      {'status': 2, 'audio': 'abc'},
    ]) {
      expect(
        () => decodeMiniMaxAudio({
          'base_resp': {'status_code': 0},
          'data': data,
        }),
        throwsA(isA<DomesticTtsException>()),
      );
    }
  });

  test(
    'direct HttpClient requests use provider auth and actual system voices',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final seen = <String>[];
      final subscription = server.listen((request) async {
        seen.add(request.uri.path);
        expect(request.headers.value('authorization'), 'Bearer fixture-key');
        expect(jsonDecode(await utf8.decoder.bind(request).join()), {
          'voice_type': 'system',
        });
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'base_resp': {'status_code': 0},
            'system_voice': [
              {
                'voice_id': 'raw_id',
                'voice_name': '系统音色',
                'description': ['清晰', '自然'],
              },
              {
                'voice_id': 'raw_id',
                'voice_name': '系统音色',
                'description': ['清晰', '自然'],
              },
            ],
          }),
        );
        await request.response.close();
      });
      addTearDown(subscription.cancel);
      final service = DomesticTtsService(
        minimaxBaseUrl: Uri.parse('http://127.0.0.1:${server.port}/v1/'),
      );
      final voices = await service.getMiniMaxVoices(apiKey: 'fixture-key');
      expect(seen, ['/v1/get_voice']);
      expect(voices.single.id, 'raw_id');
      expect(voices.single.description, '清晰 · 自然');
    },
  );
}
