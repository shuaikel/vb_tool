import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'domestic_tts_catalog.dart';

enum DomesticTtsProvider {
  qwen('qwen', '千问 Qwen'),
  minimax('minimax', 'MiniMax'),
  doubao('doubao', '豆包');

  const DomesticTtsProvider(this.apiType, this.label);
  final String apiType;
  final String label;
}

class DomesticTtsException implements Exception {
  const DomesticTtsException(this.message);
  final String message;
  @override
  String toString() => message;
}

class DomesticTtsCancellation {
  final _cancelled = Completer<void>();
  late final Future<Never> _failure = _cancelled.future.then<Never>(
    (_) => throw const DomesticTtsException('请求已取消'),
  );
  bool get isCancelled => _cancelled.isCompleted;
  void cancel() {
    if (!isCancelled) _cancelled.complete();
  }

  void check() {
    if (isCancelled) throw const DomesticTtsException('请求已取消');
  }

  Future<T> race<T>(Future<T> work) {
    check();
    return Future.any([work, _failure]);
  }
}

class DomesticTtsOptions {
  const DomesticTtsOptions({
    required this.provider,
    required this.voice,
    required this.text,
    this.model = '',
    this.language = '',
  });
  final DomesticTtsProvider provider;
  final String voice;
  final String text;
  final String model;
  final String language;
}

class DomesticTtsAudio {
  const DomesticTtsAudio(this.audio, this.billedCharacters);
  final Uint8List audio;
  final int billedCharacters;
  // Preserve a provider WAV response as WAV instead of mislabelling it MP3.
  String get extension {
    if (_isCompleteWav(audio)) return 'wav';
    if (_isCompleteMp3(audio)) return 'mp3';
    throw const DomesticTtsException('供应商返回的音频格式无效或不完整，请重试');
  }
}

bool _isCompleteWav(Uint8List audio) {
  if (audio.length < 44 ||
      String.fromCharCodes(audio.take(4)) != 'RIFF' ||
      String.fromCharCodes(audio.sublist(8, 12)) != 'WAVE') {
    return false;
  }
  final data = ByteData.sublistView(audio);
  if (data.getUint32(4, Endian.little) + 8 != audio.length) return false;
  var offset = 12;
  var blockAlign = 0;
  var dataLength = 0;
  while (offset < audio.length) {
    if (offset + 8 > audio.length) return false;
    final size = data.getUint32(offset + 4, Endian.little);
    final end = offset + 8 + size;
    if (end > audio.length) return false;
    final chunk = String.fromCharCodes(audio.sublist(offset, offset + 4));
    if (chunk == 'fmt ') {
      if (size < 16 ||
          data.getUint16(offset + 10, Endian.little) == 0 ||
          data.getUint32(offset + 12, Endian.little) == 0) {
        return false;
      }
      blockAlign = data.getUint16(offset + 20, Endian.little);
    } else if (chunk == 'data') {
      dataLength += size;
    }
    offset = end + (size.isOdd ? 1 : 0);
    if (offset > audio.length) return false;
  }
  return blockAlign > 0 && dataLength > 0 && dataLength % blockAlign == 0;
}

/// Validate frame boundaries, including VBR headers inside ordinary frames.
/// A provider's completed event cannot make a truncated MPEG frame complete.
bool _isCompleteMp3(Uint8List audio) {
  var offset = 0;
  var frames = 0;
  if (audio.length >= 3 && audio[0] == 73 && audio[1] == 68 && audio[2] == 51) {
    if (audio.length < 10 || audio[3] < 2 || audio[3] > 4) return false;
    var tagSize = 0;
    for (var i = 6; i < 10; i++) {
      if (audio[i] >= 128) return false;
      tagSize = (tagSize << 7) | audio[i];
    }
    offset = 10 + tagSize + (audio[3] == 4 && (audio[5] & 0x10) != 0 ? 10 : 0);
    if (offset > audio.length) return false;
  }
  const mpeg1Bitrates = [
    0,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    160,
    192,
    224,
    256,
    320,
  ];
  const mpeg2Bitrates = [
    0,
    8,
    16,
    24,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    144,
    160,
  ];
  const sampleRates = [44100, 48000, 32000];
  while (offset < audio.length) {
    if (audio.length - offset == 128 &&
        audio[offset] == 84 &&
        audio[offset + 1] == 65 &&
        audio[offset + 2] == 71) {
      return frames > 0;
    }
    if (offset + 4 > audio.length ||
        audio[offset] != 255 ||
        (audio[offset + 1] & 0xe0) != 0xe0 ||
        (audio[offset + 1] & 6) != 2) {
      return false;
    }
    final version = (audio[offset + 1] >> 3) & 3;
    final bitrateIndex = audio[offset + 2] >> 4;
    final rateIndex = (audio[offset + 2] >> 2) & 3;
    if (version == 1 ||
        bitrateIndex == 0 ||
        bitrateIndex == 15 ||
        rateIndex == 3) {
      return false;
    }
    final bitrate = (version == 3
        ? mpeg1Bitrates
        : mpeg2Bitrates)[bitrateIndex];
    final sampleRate =
        sampleRates[rateIndex] ~/
        (version == 3
            ? 1
            : version == 2
            ? 2
            : 4);
    final padding = (audio[offset + 2] >> 1) & 1;
    final frameLength =
        ((version == 3 ? 144000 : 72000) * bitrate ~/ sampleRate) + padding;
    if (offset + frameLength > audio.length) return false;
    offset += frameLength;
    frames++;
  }
  return frames > 0;
}

const _maxAudioBytes = 40 * 1024 * 1024;
const _maxResponseBytes = _maxAudioBytes * 2 + 1024 * 1024;

/// AIListen's existing leading-tag mappings. Body brackets remain text for
/// MiniMax and Doubao; Qwen's native sound tags are rewritten in-place.
(String, String?) mapMiniMaxTag(String original) {
  final text = original.trim();
  final match = RegExp(r'^\[([a-z]+)\]\s*').firstMatch(text);
  if (match == null) return (text, null);
  final tag = match[1]!;
  const sounds = {
    'sighs': 'sighs',
    'gasp': 'gasps',
    'giggles': 'chuckle',
    'laughs': 'laughs',
  };
  const emotions = {
    'excited': 'happy',
    'crying': 'sad',
    'amazed': 'surprised',
    'panicked': 'fearful',
  };
  const automatic = {
    'curious',
    'mischievously',
    'sarcastic',
    'serious',
    'shouting',
    'tired',
    'trembling',
    'whispers',
    'none',
  };
  if (!sounds.containsKey(tag) &&
      !emotions.containsKey(tag) &&
      !automatic.contains(tag)) {
    return (text, null);
  }
  final body = text.substring(match.end).trim();
  if (body.isEmpty) return ('', null);
  return (
    sounds.containsKey(tag) ? '(${sounds[tag]}) $body' : body,
    emotions[tag],
  );
}

({String text, String? instruction}) mapDoubaoTag(String original) {
  const styles = {
    'amazed': '惊讶、赞叹',
    'crying': '悲伤、哽咽',
    'curious': '好奇、询问',
    'excited': '兴奋、喜悦',
    'mischievously': '调皮、捉弄',
    'panicked': '惊慌、急促',
    'sarcastic': '讽刺',
    'serious': '严肃、认真',
    'shouting': '大声呼喊',
    'tired': '疲惫',
    'trembling': '颤抖、不安',
    'whispers': '轻声耳语',
    'laughs': '带笑意',
    'giggles': '轻笑',
    'sighs': '叹息',
    'gasp': '惊讶吸气',
  };
  final text = original.trim();
  final match = RegExp(r'^\[([a-z]+)\]\s*').firstMatch(text);
  if (match == null || (!styles.containsKey(match[1]) && match[1] != 'none')) {
    return (text: text, instruction: null);
  }
  final body = text.substring(match.end).trim();
  final style = styles[match[1]];
  return (
    text: body,
    instruction: body.isEmpty || style == null ? null : '请以$style的语气朗读，保持原文内容。',
  );
}

Map<String, Object?> buildDomesticTtsRequest(DomesticTtsOptions options) {
  if (options.voice.trim().isEmpty) {
    throw const DomesticTtsException('请选择音色或填写原始音色 ID');
  }
  final language = options.language.trim();
  switch (options.provider) {
    case DomesticTtsProvider.qwen:
      final text = options.text
          .trim()
          .replaceAll('[sighs]', '[sighing]')
          .replaceAll('[laughs]', '[laughing]')
          .replaceAll('[none]', '')
          .trim();
      if (text.isEmpty) throw const DomesticTtsException('合成文本不能为空');
      final hint = language.isEmpty
          ? (QwenVoiceCatalog.find(options.voice)?.languages.firstOrNull ??
                'zh')
          : language.replaceAll('_', '-').split('-').first.toLowerCase();
      final model = options.model.trim().isNotEmpty
          ? options.model.trim()
          : QwenVoiceCatalog.find(options.voice) == null
          ? QwenVoiceCatalog.model
          : QwenVoiceCatalog.modelFor(options.voice);
      return {
        'model': model,
        'input': {
          'text': text,
          'voice': options.voice,
          'format': 'mp3',
          'sample_rate': 24000,
          'language_hints': [hint],
        },
      };
    case DomesticTtsProvider.minimax:
      final tagged = mapMiniMaxTag(options.text);
      if (tagged.$1.isEmpty || tagged.$1.runes.length >= 10000) {
        throw const DomesticTtsException('MiniMax 合成文本需为 1～9999 个字符');
      }
      return {
        'model': options.model.trim().isEmpty
            ? 'speech-2.8-turbo'
            : options.model.trim(),
        'text': tagged.$1,
        'stream': false,
        'output_format': 'hex',
        'language_boost': language.isEmpty ? 'auto' : language,
        'voice_setting': {
          'voice_id': options.voice,
          'speed': 1.0,
          'vol': 1.0,
          'pitch': 0,
          if (tagged.$2 != null) 'emotion': tagged.$2,
        },
        'audio_setting': {
          'sample_rate': 32000,
          'bitrate': 128000,
          'format': 'mp3',
          'channel': 1,
        },
        'subtitle_enable': false,
      };
    case DomesticTtsProvider.doubao:
      final tagged = mapDoubaoTag(options.text);
      if (tagged.text.isEmpty) throw const DomesticTtsException('合成文本不能为空');
      return {
        'req_params': {
          'text': tagged.text,
          'speaker': options.voice,
          'audio_params': {
            'format': 'mp3',
            'sample_rate': 24000,
            'speech_rate': 0,
            'loudness_rate': 0,
          },
          'additions': jsonEncode({
            'max_length_to_filter_parenthesis': 0,
            if (tagged.instruction != null)
              'context_texts': [tagged.instruction],
            if (language.isNotEmpty && language != 'auto')
              'explicit_language': language,
          }),
        },
      };
  }
}

class DomesticTtsService {
  DomesticTtsService({
    Uri? qwenEndpoint,
    Uri? doubaoEndpoint,
    Uri? minimaxBaseUrl,
    this.requestTimeout = const Duration(seconds: 120),
    this.idleTimeout = const Duration(seconds: 60),
  }) : qwenEndpoint =
           qwenEndpoint ??
           Uri.parse(
             'https://dashscope.aliyuncs.com/api/v1/services/audio/tts/SpeechSynthesizer',
           ),
       doubaoEndpoint =
           doubaoEndpoint ??
           Uri.parse(
             'https://openspeech.bytedance.com/api/v3/tts/unidirectional/sse',
           ),
       minimaxBaseUrl =
           minimaxBaseUrl ?? Uri.parse('https://api.minimax.cn/v1/');
  final Uri qwenEndpoint;
  final Uri doubaoEndpoint;
  final Uri minimaxBaseUrl;
  final Duration requestTimeout;
  final Duration idleTimeout;

  Future<DomesticTtsAudio> synthesize(
    DomesticTtsOptions options, {
    required String apiKey,
    DomesticTtsCancellation? cancellation,
  }) {
    final payload = buildDomesticTtsRequest(options);
    return _post(options.provider, 't2a_v2', payload, apiKey, cancellation, (
      stream,
      token,
    ) async {
      final result = switch (options.provider) {
        DomesticTtsProvider.qwen => await decodeQwenEvents(
          stream,
          cancellation: token,
          idleTimeout: idleTimeout,
        ),
        DomesticTtsProvider.doubao => await decodeDoubaoEvents(
          stream,
          cancellation: token,
          idleTimeout: idleTimeout,
        ),
        DomesticTtsProvider.minimax => decodeMiniMaxAudio(
          await _readJson(stream, idleTimeout),
        ),
      };
      result.extension; // Reject invalid audio before any file is written.
      return result;
    });
  }

  Future<List<DomesticVoice>> getMiniMaxVoices({
    required String apiKey,
    DomesticTtsCancellation? cancellation,
  }) => _post(
    DomesticTtsProvider.minimax,
    'get_voice',
    {'voice_type': 'system'},
    apiKey,
    cancellation,
    (stream, _) async {
      final body = await _readJson(stream, idleTimeout);
      _checkMiniMaxStatus(body);
      final raw = body['system_voice'];
      if (raw is! List) throw const DomesticTtsException('MiniMax 未返回系统音色列表');
      final voices = <String, DomesticVoice>{};
      for (final item in raw) {
        if (item is! Map || item['voice_id'] is! String) continue;
        final id = item['voice_id'] as String;
        if (id.trim().isEmpty) continue;
        final name = item['voice_name'];
        final description = item['description'];
        voices[id] = DomesticVoice(
          id: id,
          name: name is String && name.trim().isNotEmpty ? name : id,
          description: description is List
              ? description.whereType<String>().join(' · ')
              : description is String
              ? description
              : '',
        );
      }
      if (voices.isEmpty) {
        throw const DomesticTtsException('MiniMax 当前没有可用的系统音色');
      }
      return List.unmodifiable(voices.values);
    },
  );

  Future<T> _post<T>(
    DomesticTtsProvider provider,
    String operation,
    Map<String, Object?> payload,
    String apiKey,
    DomesticTtsCancellation? cancellation,
    Future<T> Function(Stream<List<int>>, DomesticTtsCancellation) decode,
  ) async {
    if (apiKey.trim().isEmpty) {
      throw const DomesticTtsException('请先填写当前供应商 API Key');
    }
    final token = cancellation ?? DomesticTtsCancellation();
    token.check();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    var finished = false;
    var timedOut = false;
    final deadline = Timer(requestTimeout, () {
      timedOut = true;
      token.cancel();
      client.close(force: true);
    });
    unawaited(
      token._cancelled.future.then((_) {
        if (!finished) client.close(force: true);
      }),
    );
    try {
      final uri = switch (provider) {
        DomesticTtsProvider.qwen => qwenEndpoint,
        DomesticTtsProvider.doubao => doubaoEndpoint,
        DomesticTtsProvider.minimax => minimaxBaseUrl.resolve(operation),
      };
      final request = await token.race(
        client.postUrl(uri).timeout(const Duration(seconds: 15)),
      );
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      if (provider == DomesticTtsProvider.doubao) {
        request.headers.set('X-Api-Key', apiKey.trim());
        request.headers.set('X-Api-Resource-Id', 'seed-tts-2.0');
      } else {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${apiKey.trim()}',
        );
        if (provider == DomesticTtsProvider.qwen) {
          request.headers.set('X-DashScope-SSE', 'enable');
        }
      }
      request.add(utf8.encode(jsonEncode(payload)));
      final response = await token.race(request.close().timeout(idleTimeout));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final hint = switch (response.statusCode) {
          401 || 403 => '鉴权失败，请检查 API Key、地域及服务权限',
          429 => '请求限流或额度不足，请稍后重试',
          _ => '请求被拒绝，请检查文本、音色、语言和模型参数',
        };
        throw DomesticTtsException(
          '${provider.label} HTTP ${response.statusCode}：$hint',
        );
      }
      final result = await token.race(decode(response, token));
      token.check();
      return result;
    } on Object catch (error) {
      // Provider messages and transport errors can contain secrets or text.
      // Expose only our controlled errors, numeric status codes, and hints.
      if (timedOut || error is TimeoutException) {
        throw DomesticTtsException('${provider.label} 请求超时，请重试');
      }
      token.check();
      if (error is DomesticTtsException) rethrow;
      if (error is FormatException || error is TypeError) {
        throw DomesticTtsException('${provider.label} 响应格式异常');
      }
      throw DomesticTtsException('${provider.label} 网络请求或音频传输失败，请重试');
    } finally {
      finished = true;
      deadline.cancel();
      client.close(force: true);
    }
  }
}

Future<Map<String, dynamic>> _readJson(
  Stream<List<int>> stream,
  Duration idleTimeout,
) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream.timeout(idleTimeout)) {
    if (bytes.length + chunk.length > _maxResponseBytes) {
      throw const DomesticTtsException('响应过长，请缩短文本');
    }
    bytes.add(chunk);
  }
  final body = jsonDecode(utf8.decode(bytes.takeBytes()));
  if (body is! Map<String, dynamic>) {
    throw const DomesticTtsException('供应商响应格式异常');
  }
  return body;
}

void _checkMiniMaxStatus(Map body) {
  final base = body['base_resp'];
  if (base is! Map || base['status_code'] is! int) {
    throw const DomesticTtsException('MiniMax 响应缺少状态码');
  }
  if (base['status_code'] != 0) {
    throw DomesticTtsException(
      'MiniMax 服务端错误（${base['status_code']}），请检查额度、音色和模型权限',
    );
  }
}

DomesticTtsAudio decodeMiniMaxAudio(Map body) {
  _checkMiniMaxStatus(body);
  final data = body['data'];
  if (data is! Map || data['status'] != 2) {
    throw const DomesticTtsException('MiniMax 音频未完整生成');
  }
  final hex = data['audio'];
  if (hex is! String ||
      hex.isEmpty ||
      hex.length.isOdd ||
      hex.length > _maxAudioBytes * 2 ||
      !RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) {
    throw const DomesticTtsException('MiniMax 音频数据无效');
  }
  final audio = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < audio.length; i++) {
    audio[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  final extra = body['extra_info'];
  final usage = extra is Map ? extra['usage_characters'] : null;
  return DomesticTtsAudio(audio, usage is int && usage > 0 ? usage : 0);
}

Future<DomesticTtsAudio> decodeQwenEvents(
  Stream<List<int>> stream, {
  DomesticTtsCancellation? cancellation,
  Duration idleTimeout = const Duration(seconds: 60),
}) => _decodeEvents(stream, false, cancellation, idleTimeout);

Future<DomesticTtsAudio> decodeDoubaoEvents(
  Stream<List<int>> stream, {
  DomesticTtsCancellation? cancellation,
  Duration idleTimeout = const Duration(seconds: 60),
}) => _decodeEvents(stream, true, cancellation, idleTimeout);

Future<DomesticTtsAudio> _decodeEvents(
  Stream<List<int>> stream,
  bool doubao,
  DomesticTtsCancellation? cancellation,
  Duration idleTimeout,
) async {
  final token = cancellation ?? DomesticTtsCancellation();
  final label = doubao ? '豆包' : '千问';
  final audio = BytesBuilder(copy: false);
  var characters = 0;
  var event = '';
  var received = 0;
  final dataLines = <String>[];
  DomesticTtsAudio? dispatch() {
    final currentEvent = event;
    event = '';
    if (dataLines.isEmpty) return null;
    final encoded = dataLines.join('\n');
    dataLines.clear();
    if (encoded == '[DONE]') return null;
    final raw = jsonDecode(encoded);
    if (raw is! Map) throw DomesticTtsException('$label 响应格式异常');
    String? chunk;
    var completed = false;
    if (doubao) {
      final code = raw['code'];
      if (code is! int) throw const DomesticTtsException('豆包响应缺少状态码');
      if (currentEvent == '151') throw const DomesticTtsException('豆包合成已取消');
      if (currentEvent == '153' || (code != 0 && code != 20000000)) {
        throw DomesticTtsException('豆包服务端错误（$code），请检查音色授权、服务资源和额度');
      }
      if (currentEvent == '352') {
        if (code != 0 || raw['data'] is! String) {
          throw const DomesticTtsException('豆包音频片段无效');
        }
        chunk = raw['data'] as String;
      }
      completed = currentEvent == '152';
      if (completed && code != 20000000) {
        throw const DomesticTtsException('豆包音频未完整生成');
      }
      final usage = raw['usage'];
      if (usage is Map && usage['text_words'] is int) {
        characters = max(characters, usage['text_words'] as int);
      }
    } else {
      if (raw['code'] != null && raw['code'] != '' && raw['code'] != 200) {
        throw const DomesticTtsException('千问服务端合成失败，请检查音色、语言、模型权限及账户额度');
      }
      final output = raw['output'];
      if (output is Map) {
        final part = output['audio'];
        if (part is Map && part['data'] is String) {
          chunk = part['data'] as String;
        }
        completed = output['finish_reason'] == 'stop';
      }
      final usage = raw['usage'];
      if (usage is Map && usage['characters'] is num) {
        characters = max(characters, (usage['characters'] as num).toInt());
      }
    }
    if (chunk != null && chunk.isNotEmpty) {
      final bytes = base64Decode(chunk);
      if (audio.length + bytes.length > _maxAudioBytes) {
        throw DomesticTtsException('$label 音频过长，请缩短文本');
      }
      audio.add(bytes);
    }
    if (!completed) return null;
    if (audio.isEmpty) throw DomesticTtsException('$label 音频未完整生成');
    return DomesticTtsAudio(audio.takeBytes(), characters);
  }

  final lines = stream
      .map((chunk) {
        received += chunk.length;
        if (received > _maxResponseBytes) {
          throw DomesticTtsException('$label 响应过长，请缩短文本');
        }
        return chunk;
      })
      .timeout(idleTimeout)
      .transform(utf8.decoder)
      .transform(const LineSplitter());
  final iterator = StreamIterator(lines);
  try {
    while (await token.race(iterator.moveNext())) {
      token.check();
      final line = iterator.current;
      if (line.isEmpty) {
        final result = dispatch();
        if (result != null) return result;
      } else if (line.startsWith('event:')) {
        event = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        dataLines.add(line.substring(5).trimLeft());
      }
    }
    final result = dispatch();
    if (result != null) return result;
    throw DomesticTtsException('$label 音频流提前结束，请重试');
  } on FormatException {
    throw DomesticTtsException('$label 音频响应格式异常');
  } finally {
    await iterator.cancel();
  }
}
