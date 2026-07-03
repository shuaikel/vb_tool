part of '../main.dart';

class TtsService {
  static final _endpoint = Uri.parse(
    'https://chat.ailisten.ai/listen/testenv/ai/tts/create',
  );

  Future<TtsResult> createAudio({
    required TtsInputSource inputSource,
    required String text,
    required String filePath,
    required String voice,
    required String langCode,
    required String outputDir,
  }) async {
    final resolvedVoice = voice.isEmpty ? 'Sulafat' : voice;
    final resolvedLangCode = langCode.isEmpty ? 'en-US' : langCode;
    final resolvedOutputDir = _expandHome(
      outputDir.isEmpty ? _defaultDesktopPath() : outputDir,
    );
    final inputText = await _resolveInputText(inputSource, text, filePath);

    if (inputText.trim().isEmpty) {
      throw const FormatException('输入内容不能为空');
    }

    final requestParameters = formatTtsRequestParameters(
      content: inputText,
      voice: resolvedVoice,
      langCode: resolvedLangCode,
    );
    debugPrint('TTS 请求参数:\n$requestParameters');

    final payload = <String, Object>{
      'la_ios_ver': '17.5.1',
      'la_applicaiton_id': 'YQEMXWSNGXRBCERW',
      'os': 'ios',
      'la_applicaiton_version': '105',
      'la_lang': 'zh-HK',
      'la_mother_land': 'HK',
      'la_source': 'ios',
      'la_util_ver_code': 100,
      'la_mother_land_code': 'HK',
      'la_applicaiton_user_id': 'c05937474627bc6d574bafcf4db066e8',
      'la_text': inputText,
      'la_voiceName': resolvedVoice,
      'la_langCode': resolvedLangCode,
      'la_idfa_id': 'C45ED45C-CC3A-44A7-8B57-C9EFCBE13A17',
    };

    final responseData = await _postJson(payload);
    _throwIfApiError(responseData);

    final rawBase64 = _findKey(responseData, 'fileBase64');
    if (rawBase64 is! String || rawBase64.isEmpty) {
      final keys = responseData is Map
          ? responseData.keys.join(', ')
          : responseData.runtimeType.toString();
      throw FormatException('响应中没有找到 fileBase64。顶层字段: $keys');
    }

    final match = RegExp(r'^data:([^;]+);base64,(.+)$').firstMatch(rawBase64);
    if (match == null) {
      throw const FormatException('fileBase64 格式不符合 data:<mime>;base64,<data>');
    }

    final mimeType = match.group(1)!;
    final audio = base64Decode(match.group(2)!);
    final outputFile = await _writeAudioFile(
      resolvedOutputDir,
      audio,
      audioExtensionForMimeType(mimeType),
    );

    return TtsResult(
      file: outputFile,
      bytes: audio.length,
      mimeType: mimeType,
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

  Future<Object?> _postJson(Map<String, Object> payload) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      final request = await client
          .postUrl(_endpoint)
          .timeout(const Duration(seconds: 20));
      final bodyBytes = encodeTtsJsonPayload(payload);
      request.headers
        ..set(HttpHeaders.userAgentHeader, 'Dart/3.10 (dart:io)')
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.acceptEncodingHeader, 'gzip')
        ..set(
          HttpHeaders.authorizationHeader,
          'Basic QUlMSVNURU46QjdBdG0hbiEmN2cqZm1RJmN6',
        )
        ..set(HttpHeaders.contentTypeHeader, 'application/json')
        ..set(HttpHeaders.contentLengthHeader, bodyBytes.length);
      request.add(bodyBytes);

      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      final body = await utf8.decoder.bind(response).join();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'HTTP ${response.statusCode}: $body',
          uri: _endpoint,
        );
      }

      return jsonDecode(body);
    } on TimeoutException {
      throw TimeoutException('TTS 请求超时');
    } finally {
      client.close(force: true);
    }
  }

  Future<File> _writeAudioFile(
    String outputDir,
    List<int> audio,
    String extension,
  ) async {
    final directory = Directory(outputDir);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final timestamp = DateTime.now();
    final fileName = 'tts-output-${_formatTimestamp(timestamp)}.$extension';
    final file = File('${directory.path}/$fileName');
    return file.writeAsBytes(audio, flush: true);
  }

  void _throwIfApiError(Object? responseData) {
    if (responseData is! Map) return;

    final status = responseData['status'] ?? responseData['la_response'];
    if (status == null || status == 200 || status == '200') return;

    final title = responseData['title'] ?? 'Unknown error';
    final detail = responseData['detail'] ?? '';
    final errorName = responseData['error_name'] ?? '';
    throw HttpException(
      'API returned status $status\n$title\n$detail\n$errorName'.trim(),
      uri: _endpoint,
    );
  }
}

Object? _findKey(Object? object, String key) {
  if (object is Map) {
    for (final entry in object.entries) {
      if (entry.key == key) {
        return entry.value;
      }
      final child = _findKey(entry.value, key);
      if (child != null) {
        return child;
      }
    }
  }

  if (object is List) {
    for (final item in object) {
      final child = _findKey(item, key);
      if (child != null) {
        return child;
      }
    }
  }

  return null;
}
