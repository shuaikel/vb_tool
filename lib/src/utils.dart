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
  return [
    '内容:',
    content,
    '',
    '音色: $voice',
    'langCode: $langCode',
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
  return [
    '引擎: macOS system say',
    '内容:',
    content,
    '',
    '系统音色: $voice',
    '系统音色语言: $voiceLanguage',
    'langCode: $langCode',
    '字符数: ${content.characters.length}',
    'UTF-8 bytes: $utf8Bytes',
  ].join('\n');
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

String systemTtsOutputFileName(DateTime timestamp) {
  return 'system-tts-output-${_formatTimestamp(timestamp)}.mp3';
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
  return [
    '内容:',
    content,
    '',
    '音色: $voice',
    'langCode: $langCode',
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
