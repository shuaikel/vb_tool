import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:xw_tool/src/domestic_tts_service.dart';

// One complete MPEG1 Layer III frame: 128kbps / 44.1kHz = 417 bytes.
final _audio = Uint8List(417)..setRange(0, 4, [255, 251, 144, 0]);
final _audioBase64 = base64Encode(_audio);
final _audioHex = _audio
    .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
    .join();

void main() {
  late HttpServer server;
  late Uri base;
  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}/');
  });
  tearDown(() => server.close(force: true));

  test('all providers send direct auth and return completed audio', () async {
    final subscription = server.listen((request) async {
      final payload =
          jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      switch (request.uri.path) {
        case '/qwen':
          expect(request.headers.value('authorization'), 'Bearer fixture-key');
          expect(request.headers.value('X-DashScope-SSE'), 'enable');
          expect((payload['input'] as Map)['voice'], 'longyuan_v3.1');
          request.response.headers.set('content-type', 'text/event-stream');
          request.response.write(
            'data: {"output":{"audio":{"data":"$_audioBase64"},"finish_reason":"stop"}}\n\n',
          );
        case '/doubao':
          expect(request.headers.value('authorization'), isNull);
          expect(request.headers.value('X-Api-Key'), 'fixture-key');
          expect(request.headers.value('X-Api-Resource-Id'), 'seed-tts-2.0');
          expect((payload['req_params'] as Map)['speaker'], 'unlisted-raw-id');
          request.response.headers.set('content-type', 'text/event-stream');
          request.response.write(
            'event: 352\ndata: {"code":0,"data":"$_audioBase64"}\n\n'
            'event: 152\ndata: {"code":20000000}\n\n',
          );
        case '/v1/t2a_v2':
          expect(request.headers.value('authorization'), 'Bearer fixture-key');
          expect(
            (payload['voice_setting'] as Map)['voice_id'],
            'unlisted-raw-id',
          );
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            '{"base_resp":{"status_code":0},"data":{"status":2,"audio":"$_audioHex"}}',
          );
        default:
          fail('Unexpected path ${request.uri.path}');
      }
      await request.response.close();
    });
    addTearDown(subscription.cancel);
    final service = DomesticTtsService(
      qwenEndpoint: base.resolve('qwen'),
      doubaoEndpoint: base.resolve('doubao'),
      minimaxBaseUrl: base.resolve('v1/'),
    );
    for (final provider in DomesticTtsProvider.values) {
      final result = await service.synthesize(
        DomesticTtsOptions(
          provider: provider,
          voice: provider == DomesticTtsProvider.qwen
              ? 'longyuan_v3.1'
              : 'unlisted-raw-id',
          text: '测试',
          language: 'ja',
        ),
        apiKey: 'fixture-key',
      );
      expect(result.audio, _audio);
      expect(result.extension, 'mp3');
    }
  });

  test(
    'redirect is rejected and provider response cannot expose credentials',
    () async {
      var calls = 0;
      final subscription = server.listen((request) async {
        calls++;
        request.response.statusCode = 302;
        request.response.headers.set(
          'location',
          base.resolve('redirected').toString(),
        );
        request.response.write('echoed-secret-fixture');
        await request.response.close();
      });
      addTearDown(subscription.cancel);
      final service = DomesticTtsService(qwenEndpoint: base);
      await expectLater(
        service.synthesize(
          const DomesticTtsOptions(
            provider: DomesticTtsProvider.qwen,
            voice: 'id',
            text: '测试',
          ),
          apiKey: 'echoed-secret-fixture',
        ),
        throwsA(
          predicate(
            (error) =>
                error is DomesticTtsException &&
                error.toString().contains('302') &&
                !error.toString().contains('echoed-secret-fixture'),
          ),
        ),
      );
      expect(calls, 1);
    },
  );

  test(
    'overall deadline interrupts server stalled before response headers',
    () async {
      final subscription = server.listen((_) {});
      addTearDown(subscription.cancel);
      final service = DomesticTtsService(
        qwenEndpoint: base,
        requestTimeout: const Duration(milliseconds: 150),
      );
      await expectLater(
        service.synthesize(
          const DomesticTtsOptions(
            provider: DomesticTtsProvider.qwen,
            voice: 'id',
            text: '测试',
          ),
          apiKey: 'fixture',
        ),
        throwsA(
          predicate(
            (error) =>
                error is DomesticTtsException &&
                error.toString().contains('超时'),
          ),
        ),
      );
    },
  );

  test('cancellation closes an HTTP request stalled after headers', () async {
    final started = Completer<void>();
    final subscription = server.listen((request) async {
      request.response.headers.set('content-type', 'text/event-stream');
      request.response.write(': heartbeat\n\n');
      await request.response.flush();
      started.complete();
    });
    addTearDown(subscription.cancel);
    final cancel = DomesticTtsCancellation();
    final service = DomesticTtsService(doubaoEndpoint: base);
    final response = service.synthesize(
      const DomesticTtsOptions(
        provider: DomesticTtsProvider.doubao,
        voice: 'id',
        text: '测试',
      ),
      apiKey: 'fixture',
      cancellation: cancel,
    );
    final assertion = expectLater(
      response,
      throwsA(isA<DomesticTtsException>()),
    );
    await started.future;
    cancel.cancel();
    await assertion.timeout(const Duration(seconds: 2));
  });

  test('completed provider session with non-audio bytes is rejected', () async {
    final subscription = server.listen((request) async {
      request.response.write(
        'data: {"output":{"audio":{"data":"AQIDBA=="},"finish_reason":"stop"}}\n\n',
      );
      await request.response.close();
    });
    addTearDown(subscription.cancel);
    await expectLater(
      DomesticTtsService(qwenEndpoint: base).synthesize(
        const DomesticTtsOptions(
          provider: DomesticTtsProvider.qwen,
          voice: 'id',
          text: '测试',
        ),
        apiKey: 'fixture',
      ),
      throwsA(isA<DomesticTtsException>()),
    );
  });
}
