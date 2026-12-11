part of '../main.dart';

class GeminiImageService {
  Future<GeminiImageResult> generate({
    required String prompt,
    required List<String> imagePaths,
    required String apiKey,
    required String baseUrl,
    required String aspectRatio,
    required String outputDir,
    String? previousInteractionId,
  }) async {
    final resolvedPrompt = prompt.trim();
    if (resolvedPrompt.isEmpty) {
      throw const FormatException('提示词不能为空');
    }
    if (imagePaths.length > 14) {
      throw const FormatException('Gemini 图片模型最多支持 14 张参考图片');
    }

    final resolvedApiKey = resolveGeminiImageApiKey(
      apiKey,
      Platform.environment,
    );
    final resolvedOutputDir = _expandHome(
      outputDir.trim().isEmpty ? _defaultDesktopPath() : outputDir.trim(),
    );
    final images = await Future.wait(imagePaths.map(_readImageInput));
    const outputMimeType = 'image/jpeg';
    final requestParameters = formatGeminiImageRequestParameters(
      prompt: resolvedPrompt,
      imageCount: images.length,
      aspectRatio: aspectRatio,
      outputMimeType: outputMimeType,
      baseUrl: baseUrl,
      continuesPreviousInteraction:
          previousInteractionId?.trim().isNotEmpty == true,
    );
    final payload = buildGeminiImageRequestPayload(
      prompt: resolvedPrompt,
      images: images,
      aspectRatio: aspectRatio,
      outputMimeType: outputMimeType,
      previousInteractionId: previousInteractionId,
    );
    final stopwatch = Stopwatch()..start();
    final response = await _postInteraction(
      apiKey: resolvedApiKey,
      baseUrl: baseUrl,
      payload: payload,
    );
    stopwatch.stop();

    final image = parseGeminiImageOutput(response);
    if (image == null) {
      throw const FormatException('Gemini 响应中没有找到 output_image 图片数据');
    }

    late final Uint8List imageBytes;
    try {
      imageBytes = Uint8List.fromList(base64Decode(image.data));
    } on FormatException {
      throw const FormatException('Gemini 返回的图片数据不是有效的 Base64 编码');
    }
    if (imageBytes.isEmpty) {
      throw const FormatException('Gemini 返回的图片数据为空');
    }

    final outputFile = await _writeImageFile(
      outputDir: resolvedOutputDir,
      imageBytes: imageBytes,
      mimeType: image.mimeType,
    );
    return GeminiImageResult(
      file: outputFile,
      bytes: imageBytes.length,
      mimeType: image.mimeType,
      interactionId: image.interactionId,
      processingTime: stopwatch.elapsed,
      requestParameters: requestParameters,
    );
  }

  Future<GeminiImageInput> _readImageInput(String sourcePath) async {
    final resolvedPath = _expandHome(sourcePath.trim());
    if (resolvedPath.isEmpty) {
      throw const FormatException('参考图片路径不能为空');
    }

    final file = File(resolvedPath);
    if (!await file.exists()) {
      throw FileSystemException('参考图片不存在', resolvedPath);
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw FileSystemException('参考图片为空', resolvedPath);
    }
    return GeminiImageInput(
      data: base64Encode(bytes),
      mimeType: geminiImageInputMimeType(resolvedPath),
    );
  }

  Future<Object?> _postInteraction({
    required String apiKey,
    required String baseUrl,
    required Map<String, Object> payload,
  }) async {
    final uri = buildGeminiInteractionsUri(baseUrl: baseUrl);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 45);

    try {
      final request = await client
          .postUrl(uri)
          .timeout(const Duration(seconds: 45));
      final bodyBytes = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.contentTypeHeader, 'application/json')
        ..set('x-goog-api-key', apiKey)
        ..set(HttpHeaders.contentLengthHeader, bodyBytes.length);
      request.add(bodyBytes);

      final response = await request.close().timeout(
        const Duration(seconds: 120),
      );
      final body = await utf8.decoder.bind(response).join();
      Object? responseData;
      if (body.isNotEmpty) {
        try {
          responseData = jsonDecode(body);
        } on FormatException {
          responseData = body;
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          _formatGeminiImageHttpError(response.statusCode, responseData),
          uri: uri,
        );
      }
      _throwIfGeminiImageApiError(responseData);
      return responseData;
    } on TimeoutException {
      throw TimeoutException(
        'Gemini 图片请求超时。请确认网络/VPN，或在 Gemini 配置中填写可访问的 Base URL 中转地址。',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<File> _writeImageFile({
    required String outputDir,
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    final directory = Directory(outputDir);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final extension = geminiImageOutputExtension(mimeType);
    final file = File(
      '${directory.path}/gemini-image-output-${_formatTimestamp(DateTime.now())}.$extension',
    );
    return file.writeAsBytes(imageBytes, flush: true);
  }
}

void _throwIfGeminiImageApiError(Object? responseData) {
  if (responseData is! Map) return;
  final error = responseData['error'];
  if (error is! Map) return;
  final code = error['code'] ?? 'unknown';
  final status = error['status'] ?? '';
  final message = error['message'] ?? 'Unknown Gemini API error';
  throw HttpException('Gemini API $code $status\n$message'.trim());
}

String _formatGeminiImageHttpError(int statusCode, Object? responseData) {
  if (responseData is Map) {
    final error = responseData['error'];
    if (error is Map) {
      final message = error['message']?.toString().trim();
      if (message != null && message.isNotEmpty) {
        return 'HTTP $statusCode: $message';
      }
    }
  }
  return 'HTTP $statusCode: ${responseData?.toString() ?? ''}'.trim();
}
