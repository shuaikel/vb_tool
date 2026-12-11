part of '../main.dart';

List<VoiceOption> parseVoiceOptions(String jsonText) {
  final decoded = jsonDecode(jsonText);
  if (decoded is! List) {
    throw const FormatException('voice JSON 顶层必须是数组');
  }

  return [
    for (final item in decoded)
      if (item is Map)
        VoiceOption(
          identifier: _requiredString(item, 'identifier'),
          displayName: _voiceDisplayName(item['name']),
          gender: _requiredString(item, 'gender'),
        ),
  ];
}

String _requiredString(Map<dynamic, dynamic> map, String key) {
  final value = map[key];
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }
  throw FormatException('voice 配置缺少字段 $key');
}

String _voiceDisplayName(Object? value) {
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }

  if (value is Map) {
    for (final key in const ['en', 'zh', 'cht', 'es', 'pt']) {
      final name = value[key];
      if (name is String && name.trim().isNotEmpty) {
        return name.trim();
      }
    }
  }

  throw const FormatException('voice 配置缺少可显示的 name');
}

final _cjkRegExp = RegExp(
  r'[\u4E00-\u9FFF\u3400-\u4DBF\u3040-\u309F\u30A0-\u30FF\uAC00-\uD7AF]',
);

List<String> splitAsrText(String text) {
  final cleaned = text.replaceAll('\n', ' ').trim();
  if (cleaned.isEmpty) return const [];

  if (_cjkRegExp.hasMatch(cleaned)) {
    return [
      for (final rune in cleaned.runes)
        if (String.fromCharCode(rune).trim().isNotEmpty)
          String.fromCharCode(rune),
    ];
  }

  return cleaned
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
}

List<AsrWordTimestamp> generateWordTimestamps(
  String text,
  double totalDuration,
) {
  if (totalDuration <= 0) {
    throw const FormatException('音频时长必须大于 0');
  }

  final tokens = splitAsrText(text);
  if (tokens.isEmpty) return const [];

  final step = totalDuration / tokens.length;
  return [
    for (var i = 0; i < tokens.length; i++)
      AsrWordTimestamp(word: tokens[i], start: i * step, end: (i + 1) * step),
  ];
}

Future<double> readWavDurationSeconds(File file) async {
  final bytes = await file.readAsBytes();
  if (bytes.length < 44) {
    throw const FormatException('WAV 文件过短');
  }

  final data = ByteData.sublistView(bytes);
  final riff = ascii.decode(bytes.sublist(0, 4), allowInvalid: true);
  final wave = ascii.decode(bytes.sublist(8, 12), allowInvalid: true);
  if (riff != 'RIFF' || wave != 'WAVE') {
    throw const FormatException('无法自动读取该音频时长，请手动填写秒数');
  }

  int? byteRate;
  int? dataSize;
  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final chunkId = ascii.decode(
      bytes.sublist(offset, offset + 4),
      allowInvalid: true,
    );
    final chunkSize = data.getUint32(offset + 4, Endian.little).toInt();
    final chunkStart = offset + 8;
    if (chunkStart + chunkSize > bytes.length) break;

    if (chunkId == 'fmt ' && chunkSize >= 16) {
      byteRate = data.getUint32(chunkStart + 8, Endian.little);
    } else if (chunkId == 'data') {
      dataSize = chunkSize;
    }

    offset = chunkStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
  }

  if (byteRate == null || byteRate <= 0 || dataSize == null) {
    throw const FormatException('无法从 WAV 读取音频时长，请手动填写秒数');
  }

  return dataSize / byteRate;
}

String _formatTimestamp(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');

  return '${value.year}${two(value.month)}${two(value.day)}_'
      '${two(value.hour)}${two(value.minute)}${two(value.second)}';
}

double _round2(double value) {
  return double.parse(value.toStringAsFixed(2));
}

String audioExtensionForMimeType(String mimeType) {
  final normalized = mimeType.toLowerCase().split(';').first.trim();
  if (!normalized.startsWith('audio/')) {
    return 'bin';
  }

  return switch (normalized) {
    'audio/wav' || 'audio/wave' || 'audio/x-wav' => 'wav',
    'audio/mpeg' || 'audio/mp3' => 'mp3',
    'audio/mp4' || 'audio/x-m4a' => 'm4a',
    'audio/aac' => 'aac',
    'audio/ogg' => 'ogg',
    'audio/webm' => 'webm',
    'audio/flac' => 'flac',
    'audio/basic' => 'au',
    _ => _extensionFromMimeSubtype(normalized),
  };
}

String _extensionFromMimeSubtype(String mimeType) {
  final slashIndex = mimeType.indexOf('/');
  if (slashIndex < 0 || slashIndex == mimeType.length - 1) {
    return 'bin';
  }

  final subtype = mimeType.substring(slashIndex + 1);
  final withoutPrefix = subtype.startsWith('x-')
      ? subtype.substring(2)
      : subtype;
  final clean = withoutPrefix.replaceAll(RegExp(r'[^a-z0-9]+'), '');
  return clean.isEmpty ? 'bin' : clean;
}

Uint8List encodeTtsJsonPayload(Map<String, Object> payload) {
  return Uint8List.fromList(utf8.encode(jsonEncode(payload)));
}

String formatTtsRequestParameters({
  required String content,
  required String voice,
  required String langCode,
}) {
  final utf8Bytes = utf8.encode(content).length;
  final resolvedLangCode = langCode.trim().isEmpty ? '自动' : langCode.trim();
  return [
    '内容:',
    content,
    '',
    '音色: $voice',
    'langCode: $resolvedLangCode',
    '字符数: ${content.characters.length}',
    'UTF-8 bytes: $utf8Bytes',
  ].join('\n');
}

String formatSystemTtsRequestParameters({
  required String content,
  required String voice,
  required String voiceLanguage,
  required String langCode,
}) {
  final utf8Bytes = utf8.encode(content).length;
  final resolvedLangCode = langCode.trim().isEmpty ? '自动' : langCode.trim();
  return [
    '引擎: macOS system say',
    '内容:',
    content,
    '',
    '系统音色: $voice',
    '系统音色语言: $voiceLanguage',
    'langCode: $resolvedLangCode',
    '字符数: ${content.characters.length}',
    'UTF-8 bytes: $utf8Bytes',
  ].join('\n');
}

Map<String, Object> buildRemoteTtsRequestPayload({
  required String content,
  required String voice,
  required String langCode,
}) {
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
    'la_text': content,
    'la_voiceName': voice,
    'la_idfa_id': 'C45ED45C-CC3A-44A7-8B57-C9EFCBE13A17',
  };

  final trimmedLangCode = langCode.trim();
  if (trimmedLangCode.isNotEmpty) {
    payload['la_langCode'] = trimmedLangCode;
  }

  return payload;
}

SystemVoiceOption? parseSystemVoiceOption(String line) {
  final match = RegExp(
    r'^(.+?)\s+([a-z]{2,3}_[A-Z0-9]{2,3})\s+#\s*(.*)$',
  ).firstMatch(line.trimRight());
  if (match == null) return null;

  return SystemVoiceOption(
    name: match.group(1)!.trimRight(),
    languageCode: match.group(2)!,
    sample: match.group(3)!.trim(),
  );
}

List<SystemVoiceOption> parseSystemVoiceOptions(String output) {
  return [for (final line in output.split('\n')) ?parseSystemVoiceOption(line)];
}

String systemTtsOutputFileName(DateTime timestamp, {String extension = 'mp3'}) {
  final safeExtension = extension
      .trim()
      .replaceAll(RegExp(r'^\.+'), '')
      .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '')
      .toLowerCase();
  return 'system-tts-output-${_formatTimestamp(timestamp)}.'
      '${safeExtension.isEmpty ? 'mp3' : safeExtension}';
}

String buildSystemTtsFfmpegKitMp3Command({
  required String inputPath,
  required String outputPath,
}) {
  return [
    '-y',
    '-i',
    _quoteFfmpegArgument(inputPath),
    '-vn',
    '-codec:a',
    'libmp3lame',
    '-q:a',
    '2',
    _quoteFfmpegArgument(outputPath),
  ].join(' ');
}

String _quoteFfmpegArgument(String value) {
  return "'${value.replaceAll("'", r"'\''")}'";
}

List<SystemVoiceOption> filterSystemVoices(
  List<SystemVoiceOption> voices,
  String query,
) {
  final normalizedQuery = query.trim().toLowerCase();
  final sorted = [...voices]..sort(_compareSystemVoices);
  if (normalizedQuery.isEmpty) return sorted;

  return [
    for (final voice in sorted)
      if (_systemVoiceMatches(voice, normalizedQuery)) voice,
  ];
}

Map<String, List<SystemVoiceOption>> groupSystemVoicesByLanguage(
  List<SystemVoiceOption> voices,
) {
  final grouped = <String, List<SystemVoiceOption>>{};
  final sorted = [...voices]..sort(_compareSystemVoices);
  for (final voice in sorted) {
    grouped.putIfAbsent(voice.languageCode, () => []).add(voice);
  }
  return grouped;
}

int _compareSystemVoices(SystemVoiceOption a, SystemVoiceOption b) {
  final languageCompare = a.languageCode.compareTo(b.languageCode);
  if (languageCompare != 0) return languageCompare;
  return a.name.compareTo(b.name);
}

bool _systemVoiceMatches(SystemVoiceOption voice, String normalizedQuery) {
  final haystack = [
    voice.name,
    voice.languageCode,
    voice.sample,
  ].join(' ').toLowerCase();
  return haystack.contains(normalizedQuery) ||
      _isSubsequence(normalizedQuery, haystack);
}

bool _isSubsequence(String needle, String haystack) {
  if (needle.isEmpty) return true;
  var index = 0;
  for (final codeUnit in haystack.codeUnits) {
    if (codeUnit == needle.codeUnitAt(index)) {
      index++;
      if (index == needle.length) return true;
    }
  }
  return false;
}

Map<String, Object> buildGeminiTtsRequestPayload({
  required String content,
  required String voice,
  required String langCode,
}) {
  final speechConfig = <String, Object>{
    'voiceConfig': {
      'prebuiltVoiceConfig': {'voiceName': voice},
    },
  };
  if (langCode.trim().isNotEmpty) {
    speechConfig['languageCode'] = langCode.trim();
  }

  return {
    'contents': [
      {
        'parts': [
          {'text': content},
        ],
      },
    ],
    'generationConfig': {
      'responseModalities': ['AUDIO'],
      'speechConfig': speechConfig,
    },
  };
}

String formatGeminiTtsRequestParameters({
  required String content,
  required String voice,
  required String langCode,
  required String model,
  required String baseUrl,
}) {
  final utf8Bytes = utf8.encode(content).length;
  final resolvedBaseUrl = baseUrl.trim().isEmpty
      ? 'Google 官方 API'
      : baseUrl.trim();
  final resolvedLangCode = langCode.trim().isEmpty ? '自动' : langCode.trim();
  return [
    '内容:',
    content,
    '',
    '音色: $voice',
    'langCode: $resolvedLangCode',
    '模型: $model',
    'Base URL: $resolvedBaseUrl',
    '字符数: ${content.characters.length}',
    'UTF-8 bytes: $utf8Bytes',
  ].join('\n');
}

Uri buildGeminiGenerateContentUri({
  required String model,
  required String apiKey,
  required String baseUrl,
}) {
  final normalizedBaseUrl = baseUrl.trim().isEmpty
      ? 'https://generativelanguage.googleapis.com'
      : baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  return Uri.parse(
    '$normalizedBaseUrl/v1beta/models/$model:generateContent'
    '?key=${Uri.encodeQueryComponent(apiKey)}',
  );
}

String resolveGeminiApiKey(String userInput, Map<String, String> environment) {
  final trimmed = userInput.trim();
  if (trimmed.isNotEmpty) return trimmed;

  final environmentValue = environment[geminiTtsApiKeyEnvironmentVariable]
      ?.trim();
  if (environmentValue != null && environmentValue.isNotEmpty) {
    return environmentValue;
  }

  throw const FormatException(
    'Gemini API Key 不能为空。请手动填写，或设置 GEMINI_TTS_API_KEY 环境变量。',
  );
}

String resolveGeminiImageApiKey(
  String userInput,
  Map<String, String> environment,
) {
  final trimmed = userInput.trim();
  if (trimmed.isNotEmpty) return trimmed;

  for (final key in [
    geminiImageApiKeyEnvironmentVariable,
    geminiTtsApiKeyEnvironmentVariable,
  ]) {
    final environmentValue = environment[key]?.trim();
    if (environmentValue != null && environmentValue.isNotEmpty) {
      return environmentValue;
    }
  }

  throw const FormatException(
    'Gemini API Key 不能为空。请手动填写，或设置 GEMINI_API_KEY 环境变量。',
  );
}

Uri buildGeminiInteractionsUri({required String baseUrl}) {
  final normalizedBaseUrl = baseUrl.trim().isEmpty
      ? 'https://generativelanguage.googleapis.com'
      : baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  return Uri.parse('$normalizedBaseUrl/v1beta/interactions');
}

Map<String, Object> buildGeminiImageRequestPayload({
  required String prompt,
  required List<GeminiImageInput> images,
  required String aspectRatio,
  required String outputMimeType,
  String? previousInteractionId,
}) {
  return {
    'model': geminiImageDefaultModel,
    'input': [
      {'type': 'text', 'text': prompt.trim()},
      for (final image in images)
        {'type': 'image', 'mime_type': image.mimeType, 'data': image.data},
    ],
    if (previousInteractionId?.trim().isNotEmpty == true)
      'previous_interaction_id': previousInteractionId!.trim(),
    'response_format': {
      'type': 'image',
      'mime_type': outputMimeType,
      'aspect_ratio': aspectRatio,
      'image_size': '1K',
    },
  };
}

String geminiImageOutputExtension(String mimeType) {
  return switch (mimeType.toLowerCase()) {
    'image/jpeg' || 'image/jpg' => 'jpg',
    'image/webp' => 'webp',
    _ => 'png',
  };
}

String geminiImageInputMimeType(String filePath) {
  final extension = path.extension(filePath).toLowerCase();
  return switch (extension) {
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.webp' => 'image/webp',
    '.gif' => 'image/gif',
    '.heic' || '.heif' => 'image/heic',
    _ => 'image/png',
  };
}

String formatGeminiImageRequestParameters({
  required String prompt,
  required int imageCount,
  required String aspectRatio,
  required String outputMimeType,
  required String baseUrl,
  required bool continuesPreviousInteraction,
}) {
  final resolvedBaseUrl = baseUrl.trim().isEmpty
      ? 'Google 官方 API'
      : baseUrl.trim();
  return [
    '模型: $geminiImageDefaultModel',
    '模式: ${continuesPreviousInteraction
        ? '连续编辑'
        : imageCount == 0
        ? '文生图'
        : '图片编辑'}',
    '提示词:',
    prompt.trim(),
    '',
    '参考图片: $imageCount 张',
    '宽高比: $aspectRatio',
    '输出格式: $outputMimeType',
    '输出尺寸: 1K (1024px)',
    '继续上一轮: ${continuesPreviousInteraction ? '是' : '否'}',
    'Base URL: $resolvedBaseUrl',
  ].join('\n');
}

GeminiImageOutput? parseGeminiImageOutput(Object? responseData) {
  if (responseData is! Map) return null;
  final interactionId = responseData['id']?.toString() ?? '';
  final directImage = _parseGeminiImageContent(responseData['output_image']);
  if (directImage != null) {
    return GeminiImageOutput(
      data: directImage.data,
      mimeType: directImage.mimeType,
      interactionId: interactionId,
    );
  }

  final steps = responseData['steps'];
  if (steps is! List) return null;
  for (final step in steps.reversed) {
    if (step is! Map) continue;
    final content = step['content'];
    if (content is! List) continue;
    for (final part in content.reversed) {
      final image = _parseGeminiImageContent(part);
      if (image == null) continue;
      return GeminiImageOutput(
        data: image.data,
        mimeType: image.mimeType,
        interactionId: interactionId,
      );
    }
  }
  return null;
}

GeminiImageInput? _parseGeminiImageContent(Object? content) {
  if (content is! Map || content['type'] != 'image') return null;
  final data = content['data'];
  if (data is! String || data.isEmpty) return null;
  final mimeType = content['mime_type'] ?? content['mimeType'];
  return GeminiImageInput(
    data: data,
    mimeType: mimeType is String && mimeType.isNotEmpty
        ? mimeType
        : 'image/jpeg',
  );
}

Uint8List wavBytesFromPcm16(Uint8List pcmData, {int sampleRate = 24000}) {
  const headerSize = 44;
  final wav = Uint8List(headerSize + pcmData.length);
  final data = ByteData.sublistView(wav);

  void writeAscii(int offset, String value) {
    wav.setRange(offset, offset + value.length, ascii.encode(value));
  }

  writeAscii(0, 'RIFF');
  data.setUint32(4, 36 + pcmData.length, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  data.setUint32(40, pcmData.length, Endian.little);
  wav.setRange(headerSize, wav.length, pcmData);

  return wav;
}

String _defaultDesktopPath() {
  final home = Platform.environment['HOME'];
  if (home == null || home.isEmpty) {
    return Directory.current.path;
  }
  return '$home/Desktop';
}

String _defaultVoiceConfigPath() {
  final home = Platform.environment['HOME'];
  if (home == null || home.isEmpty) {
    return '';
  }
  return '$home/Desktop/ailistenv110voice.json';
}

String voiceConfigPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 voice JSON 配置")';
}

String firebaseServiceAccountPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 Firebase Service Account JSON")';
}

String firebaseUploadSymbolsPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 Firebase upload-symbols 脚本")';
}

String googleServiceInfoPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 GoogleService-Info.plist")';
}

String firebaseDsymZipPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 dSYM zip 文件")';
}

String textFilePickerScript() {
  return 'POSIX path of (choose file with prompt "选择文本文件")';
}

String ipaPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 IPA 或 .app 安装包")';
}

String defaultFlutterIpaAnalysisOutputDirectory() {
  return '${_defaultDesktopPath()}/Flutter-IPA-Analysis';
}

List<String> detectFlutterVersionsFromBinary(Uint8List bytes) {
  final text = latin1.decode(bytes, allowInvalid: true);
  final expression = RegExp(
    r'(?:Flutter|flutter)[^0-9]{0,48}(\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?)',
  );
  final versions = <String>[];
  for (final match in expression.allMatches(text)) {
    final version = match.group(1);
    if (version != null && !versions.contains(version)) {
      versions.add(version);
    }
  }
  return versions;
}

String resolveFlutterIpaVersion({
  required String manuallySelectedVersion,
  required List<String> detectedVersions,
}) {
  final manual = manuallySelectedVersion.trim();
  if (manual.isNotEmpty) return manual;
  return detectedVersions.isEmpty ? '' : detectedVersions.first;
}

String formatFlutterIpaAnalysisSummary(FlutterIpaAnalysisResult result) {
  final reFlutterPatchIpaPath = result.reFlutterPatchIpaPath;
  final lines = <String>[
    '原 IPA: ${result.sourceIpaPath}',
    '归档 IPA: ${result.archivedIpaPath}',
    '分析报告: ${result.reportPath}',
    'App.framework: ${result.appFrameworkPath}',
    'App.framework 大小: ${formatBytes(result.appFrameworkBytes)}',
    '自动识别版本: ${result.detectedFlutterVersions.isEmpty ? '未识别' : result.detectedFlutterVersions.join(', ')}',
    '最终选择版本: ${result.selectedFlutterVersion.isEmpty ? '未指定' : result.selectedFlutterVersion}',
  ];
  if (reFlutterPatchIpaPath != null) {
    lines.add('reFlutter Patch IPA: $reFlutterPatchIpaPath');
    if (result.reFlutterSnapshotHash case final hash?) {
      lines.add('Dart SnapshotHash: $hash');
    }
    if (result.reFlutterLogPath case final logPath?) {
      lines.add('reFlutter 日志: $logPath');
    }
  }
  return lines.join('\n');
}

/// 返回 reFlutter 可执行文件的默认解析结果:
/// 优先绝对路径(本机 pip 安装位置),缺失时退回命令名交由 PATH 查找。
String defaultReFlutterExecutable() {
  const absolutePath = '/Users/shuaike/.local/bin/reflutter';
  if (File(absolutePath).existsSync()) return absolutePath;
  return 'reflutter';
}

/// 从 reFlutter stdout 中提取 Dart snapshot hash。
///
/// 成功分支打印 "SnapshotHash: <32hex>",引擎不支持分支打印
/// "Engine SnapshotHash: <32hex>",统一按可选 "Engine " 前缀匹配。
String? parseReFlutterSnapshotHash(String logText) {
  for (final line in const LineSplitter().convert(logText)) {
    final match = RegExp(
      r'(?:Engine\s+)?SnapshotHash:\s*([0-9a-f]{32})',
      caseSensitive: false,
    ).firstMatch(line.trim());
    if (match != null) return match.group(1);
  }
  return null;
}

String folderPickerScript(String prompt) {
  return 'POSIX path of (choose folder with prompt "$prompt")';
}

String videoFilePickerScript() {
  return 'POSIX path of (choose file with prompt "选择视频文件")';
}

String videoOutputPickerScript() {
  return 'POSIX path of (choose file name with prompt "选择输出视频位置" default name "video-output.mp4")';
}

String imageDeskewOutputPickerScript() {
  return 'POSIX path of (choose file name with prompt "选择纠偏图片输出位置" default name "image-deskew-output.jpg")';
}

String defaultConfiguratorIpaCacheDirectory({String? home}) {
  final resolvedHome = home ?? Platform.environment['HOME'] ?? '';
  if (resolvedHome.isEmpty) return '';
  return '$resolvedHome/Library/Group Containers/'
      'K36BKF7T3D.group.com.apple.configurator/Library/Caches/Assets/'
      'TemporaryItems/MobileApps';
}

String defaultConfiguratorIpaOutputDirectory({String? home}) {
  final resolvedHome = home ?? Platform.environment['HOME'] ?? '';
  if (resolvedHome.isEmpty) return '';
  return '$resolvedHome/Desktop/Configurator-IPAs';
}

/// IPA 重签名产物默认输出目录(桌面)。
String defaultIpaResignOutputDirectory() {
  return _defaultDesktopPath();
}

/// 重签描述文件选择器脚本(通用文件选择,靠扩展名校验)。
String profilePickerScript() {
  return 'POSIX path of (choose file with prompt "选择 .mobileprovision 描述文件")';
}

/// 解析 `security find-identity -v -p codesigning` 输出为身份列表。
List<CodeSigningIdentity> parseCodeSigningIdentities(String output) {
  final expression = RegExp(
    r'^\s*\d+\)\s+([0-9A-F]{40})\s+"([^"]+)"',
    multiLine: true,
  );
  final seen = <String>{};
  final identities = <CodeSigningIdentity>[];
  for (final match in expression.allMatches(output)) {
    final sha1 = match.group(1)!;
    final commonName = match.group(2)!;
    if (seen.add(sha1)) {
      identities.add(CodeSigningIdentity(sha1: sha1, commonName: commonName));
    }
  }
  return identities;
}

/// 重签结果多行摘要。
String formatIpaResignSummary(IpaResignResult result) {
  final lines = <String>[
    '源 IPA: ${result.sourceIpaPath}',
    '重签产物: ${result.outputIpaPath}',
    '生效 bundle id: ${result.effectiveBundleId}',
    if (result.appName.isNotEmpty) 'App 名称: ${result.appName}',
    if (result.appVersion.isNotEmpty) '版本: ${result.appVersion}',
    if (result.excludedTargets.isNotEmpty)
      '剔除非主 target(${result.excludedTargets.length}):\n'
          '  ${result.excludedTargets.join('\n  ')}'
    else
      '非主 target: 无(源包无扩展)',
    '重签 Mach-O(不含主程序): ${result.signedBinaryCount}',
  ];
  return lines.join('\n');
}

ConfiguratorIpaMetadata parseConfiguratorIpaInfoPlistXml(String input) {
  final document = xml.XmlDocument.parse(input);
  xml.XmlElement? dict;
  for (final element in document.findAllElements('dict')) {
    dict = element;
    break;
  }
  if (dict == null) return _emptyConfiguratorIpaMetadata;

  final values = <String, String>{};
  String? currentKey;
  for (final child in dict.children.whereType<xml.XmlElement>()) {
    final tag = child.name.local;
    if (tag == 'key') {
      currentKey = child.innerText.trim();
      continue;
    }

    if (currentKey == null) continue;
    if (tag == 'string' || tag == 'integer') {
      values[currentKey] = child.innerText.trim();
    }
    currentKey = null;
  }

  return ConfiguratorIpaMetadata(
    displayName: values['CFBundleDisplayName'] ?? values['CFBundleName'] ?? '',
    bundleId: values['CFBundleIdentifier'] ?? '',
    version: values['CFBundleShortVersionString'] ?? '',
    build: values['CFBundleVersion'] ?? '',
  );
}

String configuratorIpaOutputFileName(
  ConfiguratorIpaMetadata metadata, {
  String fallback = 'app',
}) {
  final parts = [
    metadata.displayName.isNotEmpty ? metadata.displayName : fallback,
    if (metadata.version.isNotEmpty) metadata.version,
    if (metadata.build.isNotEmpty) metadata.build,
  ];
  final name = parts
      .join('_')
      .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return '${name.isEmpty ? 'app' : name}.ipa';
}

String formatConfiguratorIpaExtractionSummary(ConfiguratorIpaExtraction item) {
  final appName = item.metadata.displayName.isEmpty
      ? '未知应用'
      : item.metadata.displayName;
  final bundle = item.metadata.bundleId.isEmpty ? '-' : item.metadata.bundleId;
  final version = item.metadata.version.isEmpty
      ? '-'
      : '${item.metadata.version}'
            '${item.metadata.build.isEmpty ? '' : ' (${item.metadata.build})'}';
  return [
    '应用: $appName',
    'Bundle ID: $bundle',
    '版本: $version',
    '大小: ${formatBytes(item.bytes)}',
    '输出: ${item.outputPath}',
  ].join('\n');
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}

const _emptyConfiguratorIpaMetadata = ConfiguratorIpaMetadata(
  displayName: '',
  bundleId: '',
  version: '',
  build: '',
);

String ocrImagePickerScript() {
  return 'POSIX path of (choose file with prompt "选择 OCR 图片" of type {"public.image"})';
}

String geminiImagePickerScript() {
  return 'POSIX path of (choose file with prompt "选择 Gemini 参考图片" of type {"public.image"})';
}

String defaultIosOcrAnnotatedImageOutputPath() {
  return '${_defaultDesktopPath()}/local-ocr-boxes-${_formatTimestamp(DateTime.now())}.png';
}

String formatIosOcrAnnotatedImageSummary(IosOcrAnnotatedImageResult result) {
  return [
    '标注 ${result.boxCount} 个文本区域',
    if (result.imageWidth > 0 && result.imageHeight > 0)
      '图片尺寸: ${result.imageWidth} x ${result.imageHeight}',
    '输出: ${result.outputPath}',
  ].join('\n');
}

String lottieJsonPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 Lottie JSON" of type {"public.json"})';
}

String lottieOutputPickerScript(String defaultName) {
  final safeName = defaultName.replaceAll('"', '').replaceAll('\\', '');
  return 'POSIX path of (choose file name with prompt "选择 .lottie 输出位置" '
      'default name "${safeName.isEmpty ? 'output.lottie' : safeName}")';
}

String formatLottieConversionSummary(LottieConversionResult result) {
  final keptParts = <String>['WebP ${result.webpConvertedCount} 张'];
  if (result.originalKeptCount > 0) {
    keptParts.add('保留原图 ${result.originalKeptCount} 张');
  }
  if (result.webpFailedCount > 0) {
    keptParts.add('转换失败 ${result.webpFailedCount} 张');
  }
  return [
    '动画 ID: ${result.animationId}',
    '动画尺寸: ${result.width} x ${result.height}',
    '帧数: ${result.frameCount}'
        '${result.durationSeconds > 0 ? ' · ${result.durationSeconds.toStringAsFixed(2)} s' : ''}',
    '图片资源: ${result.imageAssetCount} 张（${keptParts.join('，')}）',
    if (result.remoteAssetCount > 0)
      '远程图片: ${result.remoteAssetCount} 张（未打包，保留外链）',
    'Lottie JSON: ${formatBytes(result.sourceJsonBytes)}',
    '输出体积: ${formatBytes(result.outputBytes)}',
    '耗时: ${_formatDurationMs(result.elapsedMs.toDouble())}',
    '输出: ${result.outputPath}',
  ].join('\n');
}

String webpImagesPickerScript() {
  return '''
set chosenFiles to choose file with prompt "选择需要转换为 WebP 的图片（可多选）" of type {"public.image"} with multiple selections allowed
set outputPaths to ""
repeat with chosenFile in chosenFiles
  set outputPaths to outputPaths & (POSIX path of chosenFile) & linefeed
end repeat
return outputPaths
''';
}

String defaultImageWebpOutputDirectory() {
  return '${_defaultDesktopPath()}/WebP-Output';
}

String formatImageWebpSummary(ImageWebpBatchResult result) {
  final lines = <String>[
    '共 ${result.totalCount} 张：成功 ${result.convertedCount}，'
        '跳过 ${result.skippedCount}，失败 ${result.failedCount}',
  ];
  if (result.convertedCount > 0) {
    lines.add(
      '体积：${formatBytes(result.convertedSourceBytes)} → '
      '${formatBytes(result.writtenBytes)}'
      '（节省 ${(result.savedRatio * 100).toStringAsFixed(1)}%，'
      '${formatBytes(result.savedBytes)}）',
    );
  }
  lines
    ..add('质量：${result.quality}')
    ..add('耗时：${_formatDurationMs(result.elapsedMs.toDouble())}')
    ..add('输出目录：${result.outputDirectory}');
  return lines.join('\n');
}

String imageDeskewPickerScript() {
  return 'POSIX path of (choose file with prompt "选择需要纠偏的图片" of type {"public.image"})';
}

String defaultImageDeskewOutputPath() {
  return '${_defaultDesktopPath()}/image-deskew-output-${_formatTimestamp(DateTime.now())}.jpg';
}

String formatImageDeskewSummary(ImageDeskewResult result) {
  return [
    result.wasDocumentDetected ? '已检测到文档边缘并完成透视校正' : '未检测到文档边缘，已使用原图继续增强',
    if (result.wasDocumentDetected)
      '检测置信度: ${(result.confidence * 100).toStringAsFixed(1)}%',
    '处理耗时: ${result.processingTimeMs} ms',
    if (result.width > 0 && result.height > 0)
      '输出尺寸: ${result.width} x ${result.height}',
    '处理阶段: ${result.stages.length} 个',
    '输出: ${result.outputPath}',
  ].join('\n');
}

double _jsonDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int _jsonInt(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

Map<String, Object?> _jsonObjectMap(Map<dynamic, dynamic> json) {
  return <String, Object?>{
    for (final entry in json.entries) entry.key.toString(): entry.value,
  };
}

FirebaseServiceAccountCredential parseFirebaseServiceAccountJson(String input) {
  final decoded = jsonDecode(input);
  if (decoded is! Map) {
    throw const FormatException('SA JSON 根节点必须是对象');
  }
  return FirebaseServiceAccountCredential.fromJson(decoded);
}

Uri buildFirebaseCrashReportsListUri({
  required String projectId,
  required String appId,
}) {
  final parent = _firebaseCrashAppParent(projectId: projectId, appId: appId);
  return Uri.https(
    'firebasecrashlytics.googleapis.com',
    '/v1alpha/$parent/reports',
  );
}

Uri buildFirebaseCrashReportGetUri({
  required String reportName,
  int pageSize = 25,
  String filterJson = '',
  String pageToken = '',
}) {
  return Uri.https(
    'firebasecrashlytics.googleapis.com',
    '/v1alpha/${_trimLeadingSlash(reportName)}',
    <String, String>{
      'pageSize': pageSize.clamp(1, 100).toString(),
      ...firebaseCrashFilterQueryParameters(filterJson),
      if (pageToken.trim().isNotEmpty) 'pageToken': pageToken.trim(),
    },
  );
}

Uri buildFirebaseCrashIssueGetUri({required String issueName}) {
  return Uri.https(
    'firebasecrashlytics.googleapis.com',
    '/v1alpha/${_trimLeadingSlash(issueName)}',
  );
}

Uri buildFirebaseCrashEventsListUri({
  required String projectId,
  required String appId,
  String issueId = '',
  String filterJson = '',
  int pageSize = 10,
  String pageToken = '',
}) {
  final filterQuery = filterJson.trim().isNotEmpty
      ? firebaseCrashFilterQueryParameters(filterJson)
      : <String, String>{
          if (issueId.trim().isNotEmpty) 'filter.issue.id': issueId.trim(),
        };
  final parent = _firebaseCrashAppParent(projectId: projectId, appId: appId);
  return Uri.https(
    'firebasecrashlytics.googleapis.com',
    '/v1alpha/$parent/events',
    <String, String>{
      'pageSize': pageSize.clamp(1, 100).toString(),
      ...filterQuery,
      if (pageToken.trim().isNotEmpty) 'pageToken': pageToken.trim(),
    },
  );
}

Map<String, String> firebaseCrashFilterQueryParameters(String filterJson) {
  final trimmed = filterJson.trim();
  if (trimmed.isEmpty) return const {};

  final decoded = jsonDecode(trimmed);
  if (decoded is! Map) {
    throw const FormatException('Firebase filter JSON 根节点必须是对象');
  }

  final query = <String, String>{};
  void flatten(String prefix, Object? value) {
    if (value == null) return;

    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty) continue;
        flatten(prefix.isEmpty ? key : '$prefix.$key', entry.value);
      }
      return;
    }

    if (value is Iterable && value is! String) {
      final values = value
          .map((item) => item?.toString().trim() ?? '')
          .where((item) => item.isNotEmpty)
          .join(',');
      if (prefix.isNotEmpty && values.isNotEmpty) {
        query['filter.$prefix'] = values;
      }
      return;
    }

    if (prefix.isNotEmpty) {
      query['filter.$prefix'] = value.toString();
    }
  }

  flatten('', decoded);
  return query;
}

Uri buildFirebaseIosAppsListUri({
  required String projectId,
  int pageSize = 100,
  String pageToken = '',
}) {
  final normalizedProjectId = projectId.trim();
  if (normalizedProjectId.isEmpty) {
    throw const FormatException('Firebase Project ID 不能为空');
  }
  return Uri.https(
    'firebase.googleapis.com',
    '/v1beta1/projects/$normalizedProjectId/iosApps',
    <String, String>{
      'pageSize': pageSize.clamp(1, 100).toString(),
      'showDeleted': 'false',
      if (pageToken.trim().isNotEmpty) 'pageToken': pageToken.trim(),
    },
  );
}

String selectDefaultFirebaseAppId(
  List<FirebaseAppOption> apps, {
  required String currentAppId,
}) {
  final current = currentAppId.trim();
  if (current.isNotEmpty && apps.any((app) => app.appId == current)) {
    return current;
  }
  if (apps.isNotEmpty) return apps.first.appId;
  return current;
}

List<FirebaseCrashRecord> parseFirebaseCrashRecordsFromReport(
  Map<dynamic, dynamic> report,
) {
  final reportName = report['name']?.toString() ?? '';
  final records = <FirebaseCrashRecord>[];

  void visitGroup(Object? value) {
    if (value is List) {
      for (final item in value) {
        visitGroup(item);
      }
      return;
    }
    if (value is! Map) return;

    final issue = value['issue'];
    if (issue is Map) {
      final issueId = issue['id']?.toString() ?? '';
      final intervals = value['intervals'];
      final interval = intervals is List && intervals.isNotEmpty
          ? intervals.first
          : const {};
      final intervalMap = interval is Map ? interval : const {};
      records.add(
        FirebaseCrashRecord(
          issueId: issueId,
          issueName:
              issue['name']?.toString() ??
              deriveFirebaseIssueName(reportName: reportName, issueId: issueId),
          title: issue['title']?.toString() ?? '',
          subtitle: issue['subtitle']?.toString() ?? '',
          errorType: issue['errorType']?.toString() ?? '',
          state: issue['state']?.toString() ?? '',
          eventsCount: _jsonInt(intervalMap['eventsCount']),
          impactedUsersCount: _jsonInt(intervalMap['impactedUsersCount']),
          sessionsCount: _jsonInt(intervalMap['sessionsCount']),
          raw: _jsonObjectMap(value),
        ),
      );
      return;
    }

    for (final entry in value.entries) {
      visitGroup(entry.value);
    }
  }

  visitGroup(report['groups']);
  return records;
}

bool shouldScanFirebaseCrashReportForRecords(FirebaseCrashReport report) {
  final name = report.name.toLowerCase();
  if (name.endsWith('/reports/topissues')) return true;
  if (name.contains('/reports/topvariants')) return false;
  final text = '${report.displayName} ${report.raw['usage'] ?? ''}'
      .toLowerCase();
  return text.contains('issue') && !text.contains('variant');
}

String deriveFirebaseIssueName({
  required String reportName,
  required String issueId,
}) {
  final normalizedReportName = reportName.trim();
  final normalizedIssueId = issueId.trim();
  if (normalizedReportName.isEmpty || normalizedIssueId.isEmpty) return '';
  final index = normalizedReportName.indexOf('/reports/');
  if (index < 0) return '';
  return '${normalizedReportName.substring(0, index)}/issues/$normalizedIssueId';
}

String formatFirebaseCrashMcpConfig(String url) {
  return const JsonEncoder.withIndent('  ').convert({
    'mcpServers': {
      'xwtool-firebase-crash': {'type': 'http', 'url': url},
    },
  });
}

String firebaseCrashContextText({
  FirebaseCrashIssue? issue,
  List<FirebaseCrashRecord> records = const [],
  required List<FirebaseCrashEvent> events,
  required List<String> sourceHints,
}) {
  final lines = <String>[
    '# Firebase Crash Context',
    if (issue != null) ...[
      'Issue: ${issue.label}',
      if (issue.state.isNotEmpty) 'State: ${issue.state}',
      if (issue.errorType.isNotEmpty) 'ErrorType: ${issue.errorType}',
      '',
      'Issue JSON:',
      const JsonEncoder.withIndent('  ').convert(issue.raw),
      '',
    ],
    if (records.isNotEmpty) ...[
      'Crash Records:',
      for (final record in records)
        '- ${record.title.isEmpty ? record.issueId : record.title}'
            '${record.issueId.isEmpty ? '' : ' · ${record.issueId}'}'
            ' · ${record.eventsCount} events'
            ' · ${record.impactedUsersCount} users'
            '${record.state.isEmpty ? '' : ' · ${record.state}'}',
      '',
      'Crash Record JSON:',
      const JsonEncoder.withIndent(
        '  ',
      ).convert(records.map((record) => record.toJson()).toList()),
      '',
    ],
    if (events.isNotEmpty) ...[
      'Events:',
      for (final event in events)
        '- ${event.eventId.isEmpty ? event.name : event.eventId}'
            '${event.eventTime.isEmpty ? '' : ' · ${event.eventTime}'}'
            '${event.appVersion.isEmpty ? '' : ' · ${event.appVersion}'}',
      '',
      'Event JSON:',
      const JsonEncoder.withIndent(
        '  ',
      ).convert(events.map((event) => event.raw).toList()),
      '',
    ],
    if (sourceHints.isNotEmpty) ...[
      'Likely source files:',
      for (final hint in sourceHints) '- $hint',
    ],
  ];
  return lines.join('\n').trim();
}

String _firebaseCrashAppParent({
  required String projectId,
  required String appId,
}) {
  final normalizedProjectId = projectId.trim();
  final normalizedAppId = appId.trim();
  if (normalizedProjectId.isEmpty) {
    throw const FormatException('Firebase Project ID 不能为空');
  }
  if (normalizedAppId.isEmpty) {
    throw const FormatException('Firebase App ID 不能为空');
  }
  return 'projects/$normalizedProjectId/apps/$normalizedAppId';
}

String _trimLeadingSlash(String value) {
  return value.trim().replaceFirst(RegExp(r'^/+'), '');
}

List<IosDevice> parseConnectedIosDeviceUdids(String output) {
  return [
    for (final line in output.split('\n'))
      if (line.trim().isNotEmpty) IosDevice(udid: line.trim()),
  ];
}

List<String> buildIpaInstallArguments({
  required String ipaPath,
  required String deviceUdid,
}) {
  return [
    if (deviceUdid.trim().isNotEmpty) ...['-u', deviceUdid.trim()],
    '-i',
    ipaPath,
  ];
}

List<IosSimulator> parseBootedIosSimulators(String output) {
  final simulators = <IosSimulator>[];
  var runtime = '';

  for (final line in output.split('\n')) {
    final normalizedLine = line.trimRight();
    final runtimeMatch = RegExp(
      r'^--\s+(.+?)\s+--$',
    ).firstMatch(normalizedLine.trim());
    if (runtimeMatch != null) {
      runtime = runtimeMatch.group(1) ?? '';
      continue;
    }

    if (!runtime.startsWith('iOS')) continue;

    final deviceMatch = RegExp(
      r'^\s*(.+)\s+\(([0-9A-Fa-f-]+)\)\s+\(Booted\)$',
    ).firstMatch(normalizedLine);
    if (deviceMatch == null) continue;

    simulators.add(
      IosSimulator(
        name: deviceMatch.group(1)?.trim() ?? '',
        udid: deviceMatch.group(2)?.trim() ?? '',
        runtime: runtime,
      ),
    );
  }

  return simulators;
}

List<String> buildSimulatorInstallArguments({
  required String appPath,
  required String simulatorUdid,
}) {
  return ['simctl', 'install', simulatorUdid, appPath];
}

List<String> parseAppleSkuInput(String input) {
  final seen = <String>{};
  final ids = <String>[];
  for (final part in input.split(RegExp(r'[\s,;]+'))) {
    final id = part.trim();
    if (id.isEmpty || seen.contains(id)) continue;
    seen.add(id);
    ids.add(id);
  }
  return ids;
}

String formatAppleSkuLookupSummary(AppleSkuLookupResult result) {
  final missing = result.items.where((item) => !item.found).length;
  return '找到 ${result.foundCount}/${result.items.length} 个商品'
      '${missing > 0 ? '，未返回 $missing 个' : ''}';
}

String iosOcrRecognitionLevelValue(IosOcrRecognitionLevel level) {
  return switch (level) {
    IosOcrRecognitionLevel.accurate => 'accurate',
    IosOcrRecognitionLevel.fast => 'fast',
  };
}

String iosOcrRecognitionLevelLabel(IosOcrRecognitionLevel level) {
  return switch (level) {
    IosOcrRecognitionLevel.accurate => '准确',
    IosOcrRecognitionLevel.fast => '快速',
  };
}

List<String> parseIosOcrLanguages(String input) {
  final seen = <String>{};
  final values = <String>[];
  for (final raw in input.split(RegExp(r'[\n,;，；\s]+'))) {
    final value = raw.trim();
    if (value.isEmpty || seen.contains(value)) continue;
    seen.add(value);
    values.add(value);
  }
  return values;
}

String formatIosOcrSummary(IosOcrResult result) {
  final size = result.imageWidth > 0 && result.imageHeight > 0
      ? ' · ${result.imageWidth.toStringAsFixed(0)}x${result.imageHeight.toStringAsFixed(0)}'
      : '';
  final duration = result.processingTimeMs > 0
      ? ' · 耗时 ${_formatDurationMs(result.processingTimeMs)}'
      : '';
  return '识别 ${result.boxes.length} 个文本区域$size$duration';
}

String _formatDurationMs(double milliseconds) {
  if (milliseconds < 1000) {
    return '${milliseconds.toStringAsFixed(0)} ms';
  }
  return '${(milliseconds / 1000).toStringAsFixed(2)} s';
}

String _stringValue(Object? value) {
  if (value == null) return '';
  return value.toString();
}

double _doubleValue(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? 0;
  return 0;
}

String _formatAppleSubscriptionPeriod(Object? value) {
  if (value is! Map) return '';
  final unit = _stringValue(value['unit']);
  final count = _stringValue(value['value']);
  if (unit.isEmpty || count.isEmpty) return '';
  return '$count $unit';
}

String videoEffectModeValue(VideoEffectMode mode) {
  return switch (mode) {
    VideoEffectMode.blur => 'blur',
    VideoEffectMode.overlay => 'overlay',
    VideoEffectMode.both => 'both',
  };
}

String videoEffectModeLabel(VideoEffectMode mode) {
  return switch (mode) {
    VideoEffectMode.blur => '高斯模糊',
    VideoEffectMode.overlay => '颜色叠加',
    VideoEffectMode.both => '模糊 + 叠加',
  };
}

String videoOverlayMethodValue(VideoOverlayMethod method) {
  return switch (method) {
    VideoOverlayMethod.overlay => 'overlay',
    VideoOverlayMethod.blend => 'blend',
  };
}

String videoOverlayMethodLabel(VideoOverlayMethod method) {
  return switch (method) {
    VideoOverlayMethod.overlay => '普通叠加',
    VideoOverlayMethod.blend => '混合模式',
  };
}

String videoAudioCodecValue(VideoAudioCodec codec) {
  return switch (codec) {
    VideoAudioCodec.copy => 'copy',
    VideoAudioCodec.aac => 'aac',
  };
}

String parseVideoOverlayPosition(String position) {
  return switch (position.trim()) {
    'center' => '(W-w)/2:(H-h)/2',
    'top' => '(W-w)/2:0',
    'bottom' => '(W-w)/2:H-h',
    'left' => '0:(H-h)/2',
    'right' => 'W-w:(H-h)/2',
    final value when value.isNotEmpty => value,
    _ => '(W-w)/2:(H-h)/2',
  };
}

(String, String) parseVideoDrawboxPosition(
  String position,
  String widthExpr,
  String heightExpr,
) {
  return switch (position.trim()) {
    'center' => ('(iw-$widthExpr)/2', '(ih-$heightExpr)/2'),
    'top' => ('(iw-$widthExpr)/2', '0'),
    'bottom' => ('(iw-$widthExpr)/2', 'ih-$heightExpr'),
    'left' => ('0', '(ih-$heightExpr)/2'),
    'right' => ('iw-$widthExpr', '(ih-$heightExpr)/2'),
    final value when value.contains(':') => _parseVideoCoordinatePair(value),
    _ => ('(iw-$widthExpr)/2', '(ih-$heightExpr)/2'),
  };
}

(String, String) _parseVideoCoordinatePair(String value) {
  final parts = value.split(':');
  if (parts.length == 2 &&
      parts[0].trim().isNotEmpty &&
      parts[1].trim().isNotEmpty) {
    return (parts[0].trim(), parts[1].trim());
  }
  return ('0', '0');
}

(String, String) parseVideoOverlaySize(String size) {
  final parts = size.split(':');
  if (parts.length == 2 &&
      parts[0].trim().isNotEmpty &&
      parts[1].trim().isNotEmpty) {
    return (parts[0].trim(), parts[1].trim());
  }
  return ('iw', 'ih');
}

String normalizeVideoOverlayColor(String color, {double defaultAlpha = 0.3}) {
  final raw = color.trim();
  if (raw.isEmpty) return 'black@${_formatUnitDouble(defaultAlpha)}';

  if (raw.startsWith('#')) {
    final hex = raw.substring(1).toUpperCase();
    if (!RegExp(r'^[0-9A-F]+$').hasMatch(hex)) {
      return 'black@${_formatUnitDouble(defaultAlpha)}';
    }
    if (hex.length == 8) {
      final alphaHex = hex.substring(0, 2);
      final rgbHex = hex.substring(2);
      final alpha = int.tryParse(alphaHex, radix: 16);
      if (alpha == null) return 'black@${_formatUnitDouble(defaultAlpha)}';
      return '0x$rgbHex@${_formatUnitDouble(alpha / 255)}';
    }
    if (hex.length == 6) {
      return '0x$hex@${_formatUnitDouble(defaultAlpha)}';
    }
    return 'black@${_formatUnitDouble(defaultAlpha)}';
  }

  if (raw.contains('@')) return raw;
  return '$raw@${_formatUnitDouble(defaultAlpha)}';
}

(String, double) parseVideoColorAndAlpha(
  String color, {
  double defaultAlpha = 0.3,
}) {
  final raw = color.trim();
  if (raw.isEmpty) return ('black', defaultAlpha);

  if (raw.startsWith('#')) {
    final hex = raw.substring(1).toUpperCase();
    if (!RegExp(r'^[0-9A-F]+$').hasMatch(hex)) {
      return ('black', defaultAlpha);
    }
    if (hex.length == 8) {
      final alpha = int.tryParse(hex.substring(0, 2), radix: 16);
      if (alpha == null) return ('black', defaultAlpha);
      return ('0x${hex.substring(2)}', _clampUnit(alpha / 255));
    }
    if (hex.length == 6) return ('0x$hex', defaultAlpha);
    return ('black', defaultAlpha);
  }

  if (raw.contains('@')) {
    final split = raw.lastIndexOf('@');
    final colorPart = raw.substring(0, split).trim();
    final alphaPart = raw.substring(split + 1).trim();
    final alpha = double.tryParse(alphaPart) ?? defaultAlpha;
    return (colorPart.isEmpty ? 'black' : colorPart, _clampUnit(alpha));
  }

  return (raw, defaultAlpha);
}

String buildVideoFilterComplex({
  required VideoEffectMode mode,
  required double blurSigma,
  required String overlayColor,
  required String overlayPosition,
  required String overlaySize,
  required VideoOverlayMethod overlayMethod,
  required String blendMode,
  required double? blendOpacity,
  required double duration,
}) {
  if (mode == VideoEffectMode.blur) {
    return '[0:v]gblur=sigma=$blurSigma[vout]';
  }

  if (overlayMethod == VideoOverlayMethod.blend) {
    if (duration <= 0) {
      throw const FormatException('blend 叠加模式需要有效的视频时长');
    }
    final (colorValue, alphaValue) = parseVideoColorAndAlpha(overlayColor);
    final opacity = _formatUnitDouble(_clampUnit(blendOpacity ?? alphaValue));
    final baseFilter = mode == VideoEffectMode.both
        ? 'gblur=sigma=$blurSigma,format=rgba'
        : 'format=rgba';
    final durationOption = duration > 0 ? ':d=$duration' : '';
    return '[0:v]$baseFilter[base];'
        'color=c=$colorValue:s=16x16$durationOption,format=rgba[c];'
        '[c][base]scale2ref=w=iw:h=ih[overlay][base2];'
        '[base2][overlay]blend=all_mode=$blendMode:all_opacity=$opacity[vout]';
  }

  final (widthExpr, heightExpr) = parseVideoOverlaySize(overlaySize);
  final (drawboxX, drawboxY) = parseVideoDrawboxPosition(
    overlayPosition,
    widthExpr,
    heightExpr,
  );
  final colorValue = normalizeVideoOverlayColor(overlayColor);
  final drawbox =
      'drawbox=x=$drawboxX:y=$drawboxY:w=$widthExpr:h=$heightExpr:'
      'color=$colorValue:t=fill';
  if (mode == VideoEffectMode.both) {
    return '[0:v]gblur=sigma=$blurSigma,$drawbox[vout]';
  }
  return '[0:v]$drawbox[vout]';
}

List<String> buildVideoFfmpegArguments({
  required String inputFile,
  required String outputFile,
  required String filterComplex,
  required String vcodec,
  required int crf,
  required String preset,
  required String pixFmt,
  required String bitrate,
  required bool faststart,
  required VideoAudioCodec acodec,
  required String audioBitrate,
}) {
  final resolvedVcodec = vcodec.trim().isEmpty ? 'libx264' : vcodec.trim();
  final resolvedPreset = preset.trim().isEmpty ? 'medium' : preset.trim();
  return [
    '-i',
    inputFile,
    '-filter_complex',
    filterComplex,
    '-map',
    '[vout]',
    '-map',
    '0:a?',
    '-c:v',
    resolvedVcodec,
    if (bitrate.trim().isNotEmpty) ...[
      '-b:v',
      bitrate.trim(),
    ] else if ({'libx264', 'libx265'}.contains(resolvedVcodec)) ...[
      '-crf',
      crf.toString(),
      '-preset',
      resolvedPreset,
    ],
    if (pixFmt.trim().isNotEmpty) ...['-pix_fmt', pixFmt.trim()],
    if (acodec == VideoAudioCodec.copy) ...[
      '-c:a',
      'copy',
    ] else ...[
      '-c:a',
      videoAudioCodecValue(acodec),
      '-b:a',
      audioBitrate.trim().isEmpty ? '192k' : audioBitrate.trim(),
    ],
    if (faststart) ...['-movflags', '+faststart'],
    '-y',
    outputFile,
  ];
}

String defaultVideoOutputPath() {
  return '${_defaultDesktopPath()}/video-output-${_formatTimestamp(DateTime.now())}.mp4';
}

double _clampUnit(double value) {
  if (value < 0) return 0;
  if (value > 1) return 1;
  return value;
}

String _formatUnitDouble(double value) {
  final fixed = value.toStringAsFixed(6);
  return fixed
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String _expandHome(String path) {
  if (path == '~') {
    return Platform.environment['HOME'] ?? path;
  }

  if (path.startsWith('~/')) {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return path;
    return '$home/${path.substring(2)}';
  }

  return path;
}
