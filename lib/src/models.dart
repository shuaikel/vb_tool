part of '../main.dart';

enum TtsInputSource { text, filePath }

enum TtsEngine { remote, system }

enum IpaInstallTarget { physicalDevice, simulator }

enum VideoEffectMode { blur, overlay, both }

enum VideoOverlayMethod { overlay, blend }

enum VideoAudioCodec { copy, aac }

enum IosOcrRecognitionLevel { accurate, fast }

enum GeminiImageMode { generate, edit }

const geminiTtsApiKeyEnvironmentVariable = 'GEMINI_TTS_API_KEY';

const geminiImageApiKeyEnvironmentVariable = 'GEMINI_API_KEY';

const geminiImageDefaultModel = 'gemini-3.1-flash-lite-image';

const geminiImageAspectRatios = <String>[
  '1:1',
  '3:2',
  '2:3',
  '3:4',
  '4:3',
  '4:5',
  '5:4',
  '9:16',
  '16:9',
  '21:9',
];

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

class ConfiguratorIpaMetadata {
  const ConfiguratorIpaMetadata({
    required this.displayName,
    required this.bundleId,
    required this.version,
    required this.build,
  });

  final String displayName;
  final String bundleId;
  final String version;
  final String build;

  bool get isEmpty =>
      displayName.isEmpty &&
      bundleId.isEmpty &&
      version.isEmpty &&
      build.isEmpty;
}

class ConfiguratorIpaExtraction {
  const ConfiguratorIpaExtraction({
    required this.sourcePath,
    required this.outputPath,
    required this.bytes,
    required this.metadata,
    required this.copiedAt,
  });

  final String sourcePath;
  final String outputPath;
  final int bytes;
  final ConfiguratorIpaMetadata metadata;
  final DateTime copiedAt;
}

class ImageDeskewStage {
  const ImageDeskewStage({required this.label, required this.path});

  factory ImageDeskewStage.fromJson(Map<dynamic, dynamic> json) {
    return ImageDeskewStage(
      label: json['label']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
    );
  }

  final String label;
  final String path;
}

class ImageDeskewResult {
  const ImageDeskewResult({
    required this.inputPath,
    required this.outputPath,
    required this.wasDocumentDetected,
    required this.confidence,
    required this.processingTimeMs,
    required this.width,
    required this.height,
    required this.stages,
  });

  factory ImageDeskewResult.fromJson(Map<dynamic, dynamic> json) {
    return ImageDeskewResult(
      inputPath: json['inputPath']?.toString() ?? '',
      outputPath: json['outputPath']?.toString() ?? '',
      wasDocumentDetected: json['wasDocumentDetected'] == true,
      confidence: _jsonDouble(json['confidence']),
      processingTimeMs: _jsonInt(json['processingTimeMs']),
      width: _jsonInt(json['width']),
      height: _jsonInt(json['height']),
      stages: [
        for (final stage in (json['stages'] as List? ?? const []))
          if (stage is Map) ImageDeskewStage.fromJson(stage),
      ],
    );
  }

  final String inputPath;
  final String outputPath;
  final bool wasDocumentDetected;
  final double confidence;
  final int processingTimeMs;
  final int width;
  final int height;
  final List<ImageDeskewStage> stages;
}

class VideoProcessConfig {
  const VideoProcessConfig({
    required this.inputPath,
    required this.outputPath,
    required this.mode,
    required this.blurSigma,
    required this.overlayColor,
    required this.overlayPosition,
    required this.overlaySize,
    required this.overlayMethod,
    required this.blendMode,
    required this.blendOpacity,
    required this.vcodec,
    required this.crf,
    required this.preset,
    required this.pixFmt,
    required this.bitrate,
    required this.faststart,
    required this.acodec,
    required this.audioBitrate,
  });

  final String inputPath;
  final String outputPath;
  final VideoEffectMode mode;
  final double blurSigma;
  final String overlayColor;
  final String overlayPosition;
  final String overlaySize;
  final VideoOverlayMethod overlayMethod;
  final String blendMode;
  final double? blendOpacity;
  final String vcodec;
  final int crf;
  final String preset;
  final String pixFmt;
  final String bitrate;
  final bool faststart;
  final VideoAudioCodec acodec;
  final String audioBitrate;
}

class VideoProcessResult {
  const VideoProcessResult({
    required this.inputPath,
    required this.outputPath,
    required this.command,
    required this.output,
  });

  final String inputPath;
  final String outputPath;
  final List<String> command;
  final String output;
}

class AppleSkuLookupResult {
  const AppleSkuLookupResult({required this.items});

  final List<AppleSkuInfo> items;

  int get foundCount => items.where((item) => item.found).length;
}

class AppleSkuInfo {
  const AppleSkuInfo({
    required this.id,
    required this.found,
    required this.displayName,
    required this.description,
    required this.displayPrice,
    required this.price,
    required this.type,
    required this.subscriptionPeriod,
    required this.raw,
  });

  final String id;
  final bool found;
  final String displayName;
  final String description;
  final String displayPrice;
  final String price;
  final String type;
  final String subscriptionPeriod;
  final Map<String, Object?> raw;

  factory AppleSkuInfo.fromJson(Map<dynamic, dynamic> json) {
    final subscriptionPeriodValue = json['subscriptionPeriod'];
    return AppleSkuInfo(
      id: _stringValue(json['id']),
      found: json['found'] == true,
      displayName: _stringValue(json['displayName']),
      description: _stringValue(json['description']),
      displayPrice: _stringValue(json['displayPrice']),
      price: _stringValue(json['price']),
      type: _stringValue(json['type']),
      subscriptionPeriod: _formatAppleSubscriptionPeriod(
        subscriptionPeriodValue,
      ),
      raw: {
        for (final entry in json.entries)
          if (entry.key is String) entry.key as String: entry.value,
      },
    );
  }
}

class IosOcrResult {
  const IosOcrResult({
    required this.success,
    required this.message,
    required this.text,
    required this.imageWidth,
    required this.imageHeight,
    required this.processingTimeMs,
    required this.boxes,
  });

  final bool success;
  final String message;
  final String text;
  final double imageWidth;
  final double imageHeight;
  final double processingTimeMs;
  final List<IosOcrBox> boxes;

  factory IosOcrResult.fromJson(Map<dynamic, dynamic> json) {
    final boxesValue = json['ocr_boxes'] ?? json['boxes'];
    return IosOcrResult(
      success: json['success'] == true,
      message: _stringValue(json['message']),
      text: _stringValue(
        json['ocr_result'] ?? json['ocr_text'] ?? json['text'],
      ),
      imageWidth: _doubleValue(json['image_width'] ?? json['imageWidth']),
      imageHeight: _doubleValue(json['image_height'] ?? json['imageHeight']),
      processingTimeMs: _doubleValue(
        json['processing_time_ms'] ??
            json['processingTimeMs'] ??
            json['duration_ms'] ??
            json['durationMs'],
      ),
      boxes: [
        if (boxesValue is List)
          for (final item in boxesValue)
            if (item is Map) IosOcrBox.fromJson(item),
      ],
    );
  }
}

class IosOcrBox {
  const IosOcrBox({
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final String text;
  final double x;
  final double y;
  final double width;
  final double height;

  factory IosOcrBox.fromJson(Map<dynamic, dynamic> json) {
    return IosOcrBox(
      text: _stringValue(json['text']),
      x: _doubleValue(json['x']),
      y: _doubleValue(json['y']),
      width: _doubleValue(json['w'] ?? json['width']),
      height: _doubleValue(json['h'] ?? json['height']),
    );
  }
}

class IosOcrAnnotatedImageResult {
  const IosOcrAnnotatedImageResult({
    required this.outputPath,
    required this.boxCount,
    required this.imageWidth,
    required this.imageHeight,
  });

  final String outputPath;
  final int boxCount;
  final int imageWidth;
  final int imageHeight;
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

class GeminiImageInput {
  const GeminiImageInput({required this.data, required this.mimeType});

  final String data;
  final String mimeType;
}

class GeminiImageOutput {
  const GeminiImageOutput({
    required this.data,
    required this.mimeType,
    required this.interactionId,
  });

  final String data;
  final String mimeType;
  final String interactionId;
}

class GeminiImageResult {
  const GeminiImageResult({
    required this.file,
    required this.bytes,
    required this.mimeType,
    required this.interactionId,
    required this.processingTime,
    required this.requestParameters,
  });

  final File file;
  final int bytes;
  final String mimeType;
  final String interactionId;
  final Duration processingTime;
  final String requestParameters;
}
