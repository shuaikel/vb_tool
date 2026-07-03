part of '../main.dart';

enum TtsInputSource { text, filePath }

enum TtsEngine { remote, system }

enum IpaInstallTarget { physicalDevice, simulator }

const geminiTtsApiKeyEnvironmentVariable = 'GEMINI_TTS_API_KEY';

const geminiTtsDefaultModel = 'gemini-2.5-flash-preview-tts';

const geminiTtsModels = <String, String>{
  'gemini-2.5-flash-preview-tts': '快速、低成本，适合一般使用',
  'gemini-3.1-flash-tts-preview': '最新预览版，100+ 语言',
};

const geminiTtsVoices = <String>[
  'Zephyr',
  'Puck',
  'Charon',
  'Kore',
  'Fenrir',
  'Leda',
  'Orus',
  'Aoede',
  'Callirrhoe',
  'Autonoe',
  'Enceladus',
  'Iapetus',
  'Umbriel',
  'Algieba',
  'Despina',
  'Erinome',
  'Algenib',
  'Rasalgethi',
  'Laomedeia',
  'Achernar',
  'Alnilam',
  'Schedar',
  'Gacrux',
];

class VoiceOption {
  const VoiceOption({
    required this.identifier,
    required this.displayName,
    required this.gender,
  });

  final String identifier;
  final String displayName;
  final String gender;
}

class SystemVoiceOption {
  const SystemVoiceOption({
    required this.name,
    required this.languageCode,
    required this.sample,
  });

  final String name;
  final String languageCode;
  final String sample;

  String get label => '$name · $languageCode';
}

class IosDevice {
  const IosDevice({required this.udid});

  final String udid;

  String get label {
    if (udid.length <= 12) return udid;
    return '${udid.substring(0, 8)}...${udid.substring(udid.length - 4)}';
  }
}

class IosSimulator {
  const IosSimulator({
    required this.name,
    required this.udid,
    required this.runtime,
  });

  final String name;
  final String udid;
  final String runtime;

  String get label => '$name · $runtime';
}

class IpaInstallResult {
  const IpaInstallResult({required this.ipaPath, required this.output});

  final String ipaPath;
  final String output;
}

class AsrWordTimestamp {
  const AsrWordTimestamp({
    required this.word,
    required this.start,
    required this.end,
  });

  final String word;
  final double start;
  final double end;

  Map<String, Object> toJson() {
    return {'word': word, 'start': _round2(start), 'end': _round2(end)};
  }
}

class TtsResult {
  const TtsResult({
    required this.file,
    required this.bytes,
    required this.mimeType,
    required this.requestParameters,
  });

  final File file;
  final int bytes;
  final String mimeType;
  final String requestParameters;
}
