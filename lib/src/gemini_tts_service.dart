part of '../main.dart';

class GeminiTtsService {
  Future<TtsResult> createAudio({
    required TtsInputSource inputSource,
    required String text,
    required String filePath,
    required String voice,
    required String langCode,
    required String model,
    required String apiKey,
    required String baseUrl,
    required String outputDir,
  }) async {
    final resolvedVoice = voice.isEmpty ? 'Kore' : voice;
    final resolvedLangCode = langCode.isEmpty ? 'en-US' : langCode;
    final resolvedModel = model.isEmpty ? geminiTtsDefaultModel : model;
    final resolvedApiKey = resolveGeminiApiKey(apiKey, Platform.environment);
    final resolvedOutputDir = _expandHome(
      outputDir.isEmpty ? _defaultDesktopPath() : outputDir,
    );
    final inputText = await _resolveInputText(inputSource, text, filePath);

    if (inputText.trim().isEmpty) {
      throw const FormatException('输入内容不能为空');
    }

    final requestParameters = formatGeminiTtsRequestParameters(
      content: inputText,
      voice: resolvedVoice,
      langCode: resolvedLangCode,
      model: resolvedModel,
      baseUrl: baseUrl,
    );
    debugPrint('Gemini TTS 请求参数:\n$requestParameters');

    final payload = buildGeminiTtsRequestPayload(
      content: inputText,
      voice: resolvedVoice,
      langCode: resolvedLangCode,
    );
    final responseData = await _postGenerateContent(
      model: resolvedModel,
      apiKey: resolvedApiKey,
      baseUrl: baseUrl,
      payload: payload,
    );
    _throwIfGeminiApiError(responseData);

    final audio = _findGeminiInlineAudio(responseData);
    if (audio == null) {
      throw const FormatException('Gemini 响应中没有找到音频 inlineData');
    }

    final pcm = base64Decode(audio.data);
    final wavBytes = wavBytesFromPcm16(Uint8List.fromList(pcm));
    final outputFile = await _writeWavFile(resolvedOutputDir, wavBytes);

    return TtsResult(
      file: outputFile,
      bytes: wavBytes.length,
      mimeType: 'audio/wav',
      requestParameters: requestParameters,
    );
  }

  Future<String> _resolveInputText(
    TtsInputSource inputSource,
    String text,
    String filePath,
  ) async {
    if (inputSource == TtsInputSource.text) {
      return text;
    }

    final resolvedPath = _expandHome(filePath.trim());
    if (resolvedPath.isEmpty) {
      throw const FormatException('文件路径不能为空');
    }

    final file = File(resolvedPath);
    if (!await file.exists()) {
      throw FileSystemException('文件不存在', resolvedPath);
    }

    return file.readAsString();
  }

  Future<Object?> _postGenerateContent({
    required String model,
    required String apiKey,
    required String baseUrl,
    required Map<String, Object> payload,
  }) async {
    final uri = buildGeminiGenerateContentUri(
      model: model,
      apiKey: apiKey,
      baseUrl: baseUrl,
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 45);

    try {
      final request = await client
          .postUrl(uri)
          .timeout(const Duration(seconds: 45));
      final bodyBytes = encodeTtsJsonPayload(payload);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.contentTypeHeader, 'application/json')
        ..set(HttpHeaders.contentLengthHeader, bodyBytes.length);
      request.add(bodyBytes);

      final response = await request.close().timeout(
        const Duration(seconds: 90),
      );
      final body = await utf8.decoder.bind(response).join();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}: $body', uri: uri);
      }

      return jsonDecode(body);
    } on TimeoutException {
      throw TimeoutException(
        'Gemini TTS 请求超时。通常是当前网络无法访问 Google Gemini API；'
        '请确认网络/VPN，或在 Gemini 配置中填写可访问的 Base URL 中转地址。',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<File> _writeWavFile(String outputDir, Uint8List wavBytes) async {
    final directory = Directory(outputDir);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final fileName =
        'gemini-tts-output-${_formatTimestamp(DateTime.now())}.wav';
    final file = File('${directory.path}/$fileName');
    return file.writeAsBytes(wavBytes, flush: true);
  }

  void _throwIfGeminiApiError(Object? responseData) {
    if (responseData is! Map) return;

    final error = responseData['error'];
    if (error is Map) {
      final code = error['code'] ?? 'unknown';
      final message = error['message'] ?? 'Unknown Gemini API error';
      final status = error['status'] ?? '';
      throw HttpException('Gemini API $code $status\n$message'.trim());
    }

    final candidate = _firstGeminiCandidate(responseData);
    if (candidate == null) return;

    final finishReason =
        candidate['finishReason'] ?? candidate['finish_reason'];
    if (finishReason != null && finishReason != 'STOP') {
      throw FormatException('Gemini 请求未正常完成: $finishReason');
    }
  }
}

class _GeminiInlineAudio {
  const _GeminiInlineAudio({required this.data, required this.mimeType});

  final String data;
  final String mimeType;
}

Map<dynamic, dynamic>? _firstGeminiCandidate(Object? responseData) {
  if (responseData is! Map) return null;

  final candidates = responseData['candidates'];
  if (candidates is List && candidates.isNotEmpty && candidates.first is Map) {
    return candidates.first as Map<dynamic, dynamic>;
  }

  return null;
}

_GeminiInlineAudio? _findGeminiInlineAudio(Object? object) {
  if (object is Map) {
    final inlineData = object['inlineData'] ?? object['inline_data'];
    if (inlineData is Map) {
      final data = inlineData['data'];
      final mimeType = inlineData['mimeType'] ?? inlineData['mime_type'];
      if (data is String && data.isNotEmpty) {
        return _GeminiInlineAudio(
          data: data,
          mimeType: mimeType is String ? mimeType : 'audio/L16;rate=24000',
        );
      }
    }

    for (final value in object.values) {
      final audio = _findGeminiInlineAudio(value);
      if (audio != null) return audio;
    }
  }

  if (object is List) {
    for (final value in object) {
      final audio = _findGeminiInlineAudio(value);
      if (audio != null) return audio;
    }
  }

  return null;
}
