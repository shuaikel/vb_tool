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

String textFilePickerScript() {
  return 'POSIX path of (choose file with prompt "选择文本文件")';
}

String ipaPickerScript() {
  return 'POSIX path of (choose file with prompt "选择 IPA 或 .app 安装包")';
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
  return 'POSIX path of (choose file name with prompt "选择纠偏图片输出位置" default name "image-deskew-output.png")';
}

String weeklyReportRepositoryPickerScript() {
  return 'POSIX path of (choose folder with prompt "选择本地 Git 仓库")';
}

String weeklyReportSchedulePickerScript() {
  return 'POSIX path of (choose file with prompt "选择项目排期表")';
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

String imageDeskewPickerScript() {
  return 'POSIX path of (choose file with prompt "选择需要纠偏的图片" of type {"public.image"})';
}

String defaultImageDeskewOutputPath() {
  return '${_defaultDesktopPath()}/image-deskew-output-${_formatTimestamp(DateTime.now())}.png';
}

String imageDeskewMethodValue(ImageDeskewMethod method) {
  return switch (method) {
    ImageDeskewMethod.contour => 'contour',
    ImageDeskewMethod.hough => 'hough',
  };
}

ImageDeskewMethod parseImageDeskewMethod(String value) {
  return switch (value.trim().toLowerCase()) {
    'hough' => ImageDeskewMethod.hough,
    _ => ImageDeskewMethod.contour,
  };
}

String imageDeskewMethodLabel(ImageDeskewMethod method) {
  return switch (method) {
    ImageDeskewMethod.contour => '基于轮廓',
    ImageDeskewMethod.hough => 'Hough 变换',
  };
}

String imageDeskewBackendValue(ImageDeskewBackend backend) {
  return switch (backend) {
    ImageDeskewBackend.dart => 'dart',
    ImageDeskewBackend.native => 'native',
  };
}

ImageDeskewBackend parseImageDeskewBackend(String value) {
  return switch (value.trim().toLowerCase()) {
    'native' => ImageDeskewBackend.native,
    _ => ImageDeskewBackend.dart,
  };
}

String imageDeskewBackendLabel(ImageDeskewBackend backend) {
  return switch (backend) {
    ImageDeskewBackend.dart => '纯 Dart',
    ImageDeskewBackend.native => '原生 MethodChannel',
  };
}

String formatImageDeskewSummary(ImageDeskewResult result) {
  return [
    '后端: ${imageDeskewBackendLabel(result.backend)}',
    '方法: ${imageDeskewMethodLabel(result.method)}',
    '纠偏角度: ${result.angle.toStringAsFixed(2)}°',
    if (result.width > 0 && result.height > 0)
      '输出尺寸: ${result.width} x ${result.height}',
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

WeeklyReportRange currentNaturalWeekRange(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final start = today.subtract(Duration(days: today.weekday - DateTime.monday));
  return WeeklyReportRange(
    start: start,
    endExclusive: start.add(const Duration(days: 7)),
  );
}

String formatWeeklyReportDateRange(WeeklyReportRange range) {
  String two(int value) => value.toString().padLeft(2, '0');
  final endInclusive = range.endExclusive.subtract(const Duration(days: 1));
  return '${range.start.year}.${two(range.start.month)}.${two(range.start.day)}-'
      '${endInclusive.year}.${two(endInclusive.month)}.${two(endInclusive.day)}';
}

List<String> parseWeeklyReportRepositoryInput(String input) {
  final seen = <String>{};
  final values = <String>[];
  for (final line in input.split('\n')) {
    final value = line.trim();
    if (value.isEmpty || seen.contains(value)) continue;
    seen.add(value);
    values.add(value);
  }
  return values;
}

List<String> parseWeeklyReportFileInput(String input) {
  return parseWeeklyReportRepositoryInput(input);
}

List<WeeklyGitCommit> parseWeeklyGitLogOutput({
  required String project,
  required String output,
}) {
  return [
    for (final record in output.split('\x1e'))
      if (record.trim().isNotEmpty)
        ?_parseWeeklyGitCommitRecord(project: project, record: record.trim()),
  ];
}

WeeklyGitCommit? _parseWeeklyGitCommitRecord({
  required String project,
  required String record,
}) {
  final parts = record.split('\x1f');
  if (parts.length < 5) return null;
  return WeeklyGitCommit(
    project: project,
    hash: parts[0].trim(),
    author: parts[1].trim(),
    email: parts[2].trim(),
    date: DateTime.tryParse(parts[3].trim()) ?? DateTime(1970),
    subject: parts.sublist(4).join('\x1f').trim(),
  );
}

List<WeeklyScheduleItem> parseWeeklyScheduleTable(
  String input, {
  required String sourceName,
  required String ownerKeyword,
}) {
  final lines = input
      .split('\n')
      .map((line) => line.trimRight())
      .where((line) => line.trim().isNotEmpty)
      .toList();
  if (lines.length < 2) return const [];

  final delimiter = _detectWeeklyScheduleDelimiter(lines.first);
  final rows = [for (final line in lines) _parseDelimitedLine(line, delimiter)];
  return parseWeeklyScheduleRows(
    rows,
    sourceName: sourceName,
    ownerKeyword: ownerKeyword,
  );
}

List<WeeklyScheduleItem> parseWeeklyScheduleXlsxBytes(
  List<int> bytes, {
  required String sourceName,
  required String ownerKeyword,
}) {
  final workbook = archive.ZipDecoder().decodeBytes(bytes);
  final sharedStrings = _readWeeklyXlsxSharedStrings(workbook);
  final sheetFiles = _readWeeklyXlsxSheetFiles(workbook);
  final items = <WeeklyScheduleItem>[];
  for (final entry in sheetFiles.entries) {
    final rows = _readWeeklyXlsxRows(
      workbook,
      sheetPath: entry.value,
      sharedStrings: sharedStrings,
    );
    items.addAll(
      parseWeeklyScheduleRows(
        rows,
        sourceName: '$sourceName#${entry.key}',
        ownerKeyword: ownerKeyword,
      ),
    );
  }
  return items;
}

Map<String, String> _readWeeklyXlsxSheetFiles(archive.Archive workbook) {
  final workbookXml = _readWeeklyArchiveText(workbook, 'xl/workbook.xml');
  final relsXml = _readWeeklyArchiveText(
    workbook,
    'xl/_rels/workbook.xml.rels',
  );
  if (workbookXml == null || relsXml == null) return const {};

  final workbookDocument = xml.XmlDocument.parse(workbookXml);
  final relsDocument = xml.XmlDocument.parse(relsXml);
  final relTargets = <String, String>{};
  for (final rel in relsDocument.findAllElements('Relationship')) {
    final id = rel.getAttribute('Id');
    final target = rel.getAttribute('Target');
    if (id == null || target == null) continue;
    relTargets[id] = target.startsWith('xl/') ? target : 'xl/$target';
  }

  final sheets = <String, String>{};
  for (final sheet in workbookDocument.findAllElements('sheet')) {
    final name = sheet.getAttribute('name') ?? 'Sheet${sheets.length + 1}';
    final relationshipId =
        sheet.getAttribute('r:id') ?? sheet.getAttribute('id');
    final target = relationshipId == null ? null : relTargets[relationshipId];
    if (target != null) sheets[name] = target;
  }
  return sheets;
}

List<String> _readWeeklyXlsxSharedStrings(archive.Archive workbook) {
  final sharedStringsXml = _readWeeklyArchiveText(
    workbook,
    'xl/sharedStrings.xml',
  );
  if (sharedStringsXml == null) return const [];

  final document = xml.XmlDocument.parse(sharedStringsXml);
  return [
    for (final item in document.findAllElements('si'))
      item.findAllElements('t').map((node) => node.innerText).join(),
  ];
}

List<List<String>> _readWeeklyXlsxRows(
  archive.Archive workbook, {
  required String sheetPath,
  required List<String> sharedStrings,
}) {
  final sheetXml = _readWeeklyArchiveText(workbook, sheetPath);
  if (sheetXml == null) return const [];

  final document = xml.XmlDocument.parse(sheetXml);
  final rows = <List<String>>[];
  for (final row in document.findAllElements('row')) {
    final values = <int, String>{};
    var maxColumn = -1;
    for (final cell in row.findElements('c')) {
      final columnIndex = _weeklyXlsxColumnIndex(cell.getAttribute('r'));
      if (columnIndex == null) continue;
      maxColumn = max(maxColumn, columnIndex);
      values[columnIndex] = _weeklyXlsxCellXmlToString(cell, sharedStrings);
    }
    if (maxColumn < 0) continue;
    rows.add([
      for (var index = 0; index <= maxColumn; index++) values[index] ?? '',
    ]);
  }
  return rows;
}

String _weeklyXlsxCellXmlToString(
  xml.XmlElement cell,
  List<String> sharedStrings,
) {
  final type = cell.getAttribute('t');
  if (type == 'inlineStr') {
    return cell.findAllElements('t').map((node) => node.innerText).join();
  }

  final raw = cell.findElements('v').firstOrNull?.innerText.trim() ?? '';
  if (raw.isEmpty) return '';
  if (type == 's') {
    final index = int.tryParse(raw);
    if (index == null || index < 0 || index >= sharedStrings.length) return '';
    return sharedStrings[index];
  }
  if (type == 'b') return raw == '1' ? 'true' : 'false';
  return raw;
}

int? _weeklyXlsxColumnIndex(String? cellReference) {
  if (cellReference == null || cellReference.isEmpty) return null;
  final letters = RegExp(
    r'^[A-Z]+',
    caseSensitive: false,
  ).firstMatch(cellReference)?.group(0)?.toUpperCase();
  if (letters == null || letters.isEmpty) return null;

  var index = 0;
  for (final codeUnit in letters.codeUnits) {
    index = index * 26 + (codeUnit - 64);
  }
  return index - 1;
}

String? _readWeeklyArchiveText(archive.Archive workbook, String path) {
  final file = workbook.files.where((file) => file.name == path).firstOrNull;
  if (file == null || !file.isFile) return null;
  final content = file.content;
  if (content is List<int>) return utf8.decode(content, allowMalformed: true);
  return null;
}

List<WeeklyScheduleItem> parseWeeklyScheduleRows(
  List<List<String>> rows, {
  required String sourceName,
  required String ownerKeyword,
}) {
  final normalizedRows = rows
      .map((row) => row.map((cell) => cell.trim()).toList())
      .where((row) => row.any((cell) => cell.isNotEmpty))
      .toList();
  if (normalizedRows.length < 2) return const [];

  final headers = normalizedRows.first.map(_normalizeWeeklyHeader).toList();
  final projectIndex = _findWeeklyColumn(headers, const [
    '项目',
    '项目名称',
    'project',
  ]);
  final titleIndex = _findWeeklyColumn(headers, const [
    '需求',
    '需求名称',
    '任务',
    '任务名称',
    '事项',
    '标题',
    'name',
    'title',
  ]);
  final ownerIndex = _findWeeklyColumn(headers, const [
    '负责人',
    '责任人',
    '开发',
    '开发人员',
    'owner',
    'assignee',
  ]);
  final statusIndex = _findWeeklyColumn(headers, const ['状态', '进度', 'status']);
  final planIndex = _findWeeklyColumn(headers, const [
    '排期',
    '计划',
    '版本',
    '周期',
    '计划版本',
    'schedule',
    'plan',
    'version',
  ]);

  if (ownerIndex == null) return const [];

  final items = <WeeklyScheduleItem>[];
  for (final cells in normalizedRows.skip(1)) {
    String valueAt(int? index) {
      if (index == null || index >= cells.length) return '';
      return cells[index].trim();
    }

    final owner = valueAt(ownerIndex);
    if (!owner.contains(ownerKeyword)) continue;
    final title = valueAt(titleIndex);
    final project = valueAt(projectIndex).isEmpty
        ? _projectNameFromScheduleSource(sourceName)
        : valueAt(projectIndex);
    if (title.isEmpty && project.isEmpty) continue;
    items.add(
      WeeklyScheduleItem(
        project: project.isEmpty ? '未命名项目' : project,
        title: title.isEmpty ? '未命名需求' : title,
        owner: owner,
        status: valueAt(statusIndex),
        plan: valueAt(planIndex),
        sourceName: sourceName,
      ),
    );
  }
  return items;
}

String _detectWeeklyScheduleDelimiter(String headerLine) {
  if (headerLine.contains('\t')) return '\t';
  if (headerLine.contains('|')) return '|';
  return ',';
}

List<String> _parseDelimitedLine(String line, String delimiter) {
  if (delimiter != ',') {
    return line
        .split(delimiter)
        .map((cell) => cell.trim().replaceAll(RegExp(r'^\|+|\|+$'), ''))
        .toList();
  }

  final cells = <String>[];
  final buffer = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (char == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        buffer.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (char == ',' && !quoted) {
      cells.add(buffer.toString().trim());
      buffer.clear();
    } else {
      buffer.write(char);
    }
  }
  cells.add(buffer.toString().trim());
  return cells;
}

String _normalizeWeeklyHeader(String value) {
  return value.trim().toLowerCase().replaceAll(RegExp(r'[\s_/\-（）()：:]+'), '');
}

int? _findWeeklyColumn(List<String> headers, List<String> candidates) {
  final normalizedCandidates = candidates.map(_normalizeWeeklyHeader).toList();
  for (var i = 0; i < headers.length; i++) {
    final header = headers[i];
    if (normalizedCandidates.any(
      (candidate) => header == candidate || header.contains(candidate),
    )) {
      return i;
    }
  }
  return null;
}

String _projectNameFromScheduleSource(String sourceName) {
  final fileName = sourceName.split(Platform.pathSeparator).last;
  final dotIndex = fileName.lastIndexOf('.');
  return dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
}

WeeklyReportResult buildWeeklyReportResult({
  required WeeklyReportRange range,
  required List<WeeklyGitCommit> commits,
  required List<WeeklyScheduleItem> schedules,
}) {
  final projectNames = <String>{
    for (final item in schedules) item.project,
    for (final commit in commits) commit.project,
  }.where((project) => project.trim().isNotEmpty).toList()..sort();

  final projects = <WeeklyProjectReport>[
    for (final project in projectNames)
      WeeklyProjectReport(
        project: project,
        commits: commits.where((commit) => commit.project == project).toList(),
        schedules: schedules.where((item) => item.project == project).toList(),
        summary: _buildWeeklyProjectSummary(
          project: project,
          commits: commits
              .where((commit) => commit.project == project)
              .toList(),
          schedules: schedules
              .where((item) => item.project == project)
              .toList(),
        ),
      ),
  ];

  final text = [
    '周报周期：${formatWeeklyReportDateRange(range)}',
    '',
    if (projects.isEmpty)
      '本周未读取到匹配的提交记录或排期记录。'
    else
      for (final project in projects) project.summary,
  ].join('\n');

  final rawLog = [
    for (final project in projects) ...[
      '[$project]',
      for (final item in project.schedules)
        '排期: ${item.title}${item.plan.isEmpty ? '' : ' · ${item.plan}'}'
            '${item.status.isEmpty ? '' : ' · ${item.status}'}',
      for (final commit in project.commits)
        '提交: ${commit.hash.length > 8 ? commit.hash.substring(0, 8) : commit.hash} '
            '${commit.subject}',
      '',
    ],
  ].join('\n');

  return WeeklyReportResult(
    range: range,
    projects: projects,
    text: text,
    rawLog: rawLog,
  );
}

String _buildWeeklyProjectSummary({
  required String project,
  required List<WeeklyGitCommit> commits,
  required List<WeeklyScheduleItem> schedules,
}) {
  final plans = _uniqueNonEmpty(schedules.map((item) => item.plan));
  final scheduleTitles = _uniqueNonEmpty(schedules.map((item) => item.title));
  final commitSubjects = _uniqueNonEmpty(
    commits
        .map((commit) => _cleanWeeklyCommitSubject(commit.subject))
        .where((subject) => subject.isNotEmpty),
  );
  final evidence = [...scheduleTitles, ...commitSubjects];
  final themes = _weeklyWorkThemes(evidence);
  final planText = plans.isEmpty
      ? project
      : '${plans.take(2).join('、')} 版本需求收尾';
  final focusText = _joinChineseList(
    (themes.isNotEmpty ? themes : scheduleTitles).take(4).toList(),
  );
  final scheduleFocusText = _joinChineseList(scheduleTitles.take(3).toList());
  final statusText = _joinChineseList(
    _uniqueNonEmpty(schedules.map((item) => item.status)).take(3).toList(),
  );

  final lines = <String>[
    '【$project】',
    if (focusText.isEmpty)
      '本周主要围绕 $planText 相关事项展开，完成需求开发、问题修复和对稿联调等工作。'
    else if (scheduleFocusText.isNotEmpty)
      '本周主要围绕 $planText和$focusText展开，完成$scheduleFocusText等相关开发、联调与对稿工作。'
    else
      '本周主要围绕 $planText和$focusText展开，完成相关开发、联调与对稿工作。',
  ];

  final voiceTheme = themes.firstWhere(
    (theme) => theme.contains('音色') || theme.contains('多语言'),
    orElse: () => '',
  );
  if (voiceTheme.isNotEmpty) {
    lines.add('重点完成了$voiceTheme重构与适配，覆盖音色语言映射、语言注册、本地配置和能力映射，降低多语言场景下的异常匹配问题。');
  }

  final productThemes = themes
      .where((theme) => theme != voiceTheme)
      .take(4)
      .toList();
  if (productThemes.isNotEmpty) {
    lines.add(
      '同时完成${_joinChineseList(productThemes)}等功能体验优化，配合推进资源补齐、问题修复和版本收尾。',
    );
  } else if (commitSubjects.isNotEmpty) {
    lines.add('同时结合提交记录完成相关问题修复、体验优化和版本收尾。');
  }

  if (statusText.isNotEmpty || schedules.length > 1 || commits.isNotEmpty) {
    final schedulePart = schedules.length > 1
        ? '同步跟进 ${schedules.length} 项排期记录'
        : '同步跟进项目排期';
    final commitPart = commits.isNotEmpty ? '，整理 ${commits.length} 条提交记录' : '';
    final statusPart = statusText.isNotEmpty ? '，当前状态包含 $statusText' : '';
    lines.add('$schedulePart$commitPart$statusPart，按项目维度完成周报归档。');
  }
  return lines.join('\n');
}

List<String> _weeklyWorkThemes(List<String> evidence) {
  final text = evidence.join(' ');
  final themes = <String>[];

  void addIf(bool condition, String theme) {
    if (condition && !themes.contains(theme)) themes.add(theme);
  }

  bool hasAny(List<String> words) => words.any(text.contains);

  addIf(hasAny(['la_voice', '音色', 'voice', '语言', '口音', '多语言']), '多语言业务映射与音色模型');
  addIf(hasAny(['订阅', 'SKU', 'sku', '会员', '价格', '周期']), '订阅页');
  addIf(hasAny(['协议', '链接', '隐私', 'terms']), '协议链接');
  addIf(hasAny(['试听', '音频', '资源', 'audio']), '试听音频');
  addIf(hasAny(['引导', '评分', '评价', 'guide']), '引导与评分');
  addIf(hasAny(['Library', 'Segment', '主页', '页面', 'UI']), '页面 UI');
  addIf(hasAny(['bug', 'Bug', '修复', 'fix']), '问题修复');
  addIf(hasAny(['联调', '合并', 'develop', 'merge']), '联调与分支合并');

  if (themes.isNotEmpty) return themes;
  return _uniqueNonEmpty(evidence).take(4).toList();
}

String buildWeeklyAiSummaryContext({
  required WeeklyReportRange range,
  required List<WeeklyProjectReport> projects,
}) {
  final buffer = StringBuffer()
    ..writeln('请基于以下结构化工作依据生成中文周报。')
    ..writeln('要求：')
    ..writeln('1. 以项目为维度，每个项目输出 1-3 段自然中文。')
    ..writeln('2. 不要逐条罗列 Git 提交，不要输出 hash，不要写流水账。')
    ..writeln('3. 优先归纳业务主题、版本收尾、体验优化、重构、资源补齐、联调和问题修复。')
    ..writeln('4. 只使用给定依据，不要编造未出现的项目或需求。')
    ..writeln()
    ..writeln('周期：${formatWeeklyReportDateRange(range)}');

  for (final project in projects) {
    buffer
      ..writeln()
      ..writeln('项目：${project.project}')
      ..writeln('排期记录：');
    if (project.schedules.isEmpty) {
      buffer.writeln('- 无');
    } else {
      for (final item in project.schedules) {
        buffer.writeln(
          '- ${item.title}'
          '${item.plan.isEmpty ? '' : '；版本/计划：${item.plan}'}'
          '${item.status.isEmpty ? '' : '；状态：${item.status}'}'
          '；负责人：${item.owner}',
        );
      }
    }

    buffer.writeln('Git 提交摘要：');
    final subjects = _uniqueNonEmpty(
      project.commits
          .map((commit) => _cleanWeeklyCommitSubject(commit.subject))
          .where((subject) => subject.isNotEmpty),
    );
    if (subjects.isEmpty) {
      buffer.writeln('- 无');
    } else {
      for (final subject in subjects.take(40)) {
        buffer.writeln('- $subject');
      }
    }
  }

  return buffer.toString().trim();
}

String parseWeeklyAiResponseText(Map<dynamic, dynamic> json) {
  final direct = json['output_text'];
  if (direct is String && direct.trim().isNotEmpty) return direct.trim();

  final chunks = <String>[];
  final output = json['output'];
  if (output is List) {
    for (final item in output) {
      if (item is! Map) continue;
      final content = item['content'];
      if (content is! List) continue;
      for (final part in content) {
        if (part is! Map) continue;
        final text = part['text'];
        final type = part['type'];
        if (text is String &&
            (type == null || type == 'output_text' || type == 'text')) {
          chunks.add(text.trim());
        }
      }
    }
  }

  final choices = json['choices'];
  if (choices is List) {
    for (final choice in choices) {
      if (choice is! Map) continue;
      final message = choice['message'];
      if (message is Map && message['content'] is String) {
        chunks.add((message['content'] as String).trim());
      }
      final text = choice['text'];
      if (text is String) chunks.add(text.trim());
    }
  }

  return chunks.where((chunk) => chunk.isNotEmpty).join('\n').trim();
}

String parseWeeklyAnthropicResponseText(Map<dynamic, dynamic> json) {
  final chunks = <String>[];
  final content = json['content'];
  if (content is List) {
    for (final part in content) {
      if (part is! Map) continue;
      final text = part['text'];
      final type = part['type'];
      if (text is String && (type == null || type == 'text')) {
        chunks.add(text.trim());
      }
    }
  }
  return chunks.where((chunk) => chunk.isNotEmpty).join('\n').trim();
}

List<String> buildWeeklyOpencodeArguments({
  required String model,
  required String prompt,
}) {
  final trimmedModel = model.trim();
  return [
    'run',
    if (trimmedModel.isNotEmpty) ...['--model', trimmedModel],
    prompt,
  ];
}

String weeklyAiProviderLabel(WeeklyAiProvider provider) {
  switch (provider) {
    case WeeklyAiProvider.openAiCompatible:
      return 'OpenAI 兼容';
    case WeeklyAiProvider.anthropicClaude:
      return 'Anthropic Claude';
    case WeeklyAiProvider.opencodeCli:
      return 'opencode CLI';
  }
}

String weeklyAiProviderDefaultModel(WeeklyAiProvider provider) {
  switch (provider) {
    case WeeklyAiProvider.openAiCompatible:
      return 'gpt-5.2';
    case WeeklyAiProvider.anthropicClaude:
      return 'claude-sonnet-4-5';
    case WeeklyAiProvider.opencodeCli:
      return 'anthropic/claude-sonnet-4-5';
  }
}

String weeklyAiProviderDefaultBaseUrl(WeeklyAiProvider provider) {
  switch (provider) {
    case WeeklyAiProvider.openAiCompatible:
      return 'https://api.openai.com/v1';
    case WeeklyAiProvider.anthropicClaude:
      return 'https://api.anthropic.com/v1';
    case WeeklyAiProvider.opencodeCli:
      return 'opencode';
  }
}

List<String> _uniqueNonEmpty(Iterable<String> values) {
  final seen = <String>{};
  final result = <String>[];
  for (final value in values) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || seen.contains(trimmed)) continue;
    seen.add(trimmed);
    result.add(trimmed);
  }
  return result;
}

String _cleanWeeklyCommitSubject(String subject) {
  return subject
      .replaceFirst(
        RegExp(r'^(feat|fix|refactor|chore|docs|style|test)(\(.+?\))?:\s*'),
        '',
      )
      .replaceFirst(RegExp(r'^Merge\s+branch\s+.+$', caseSensitive: false), '')
      .trim();
}

String _joinChineseList(List<String> values) {
  if (values.isEmpty) return '';
  if (values.length == 1) return values.first;
  return values.join('、');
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
