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

/// 是否用外部 reFlutter CLI 做引擎替换(patch)并产出可重签 ipa 的配置。
class FlutterIpaReFlutterOptions {
  const FlutterIpaReFlutterOptions({
    required this.executable,
    required this.ipaPath,
    this.timeout,
  });

  /// reFlutter 可执行文件路径(如 ~/.local/bin/reflutter)或命令名。
  final String executable;

  /// 传给 reFlutter 的 ipa 路径(通常为源砸壳 ipa)。
  final String ipaPath;

  /// 单次 patch 运行的超时;为空则不限时(下载/解包可能较慢)。
  final Duration? timeout;
}

class FlutterIpaAnalysisResult {
  const FlutterIpaAnalysisResult({
    required this.sourceIpaPath,
    required this.archiveDirectory,
    required this.archivedIpaPath,
    required this.reportPath,
    required this.appFrameworkPath,
    required this.appFrameworkBytes,
    required this.detectedFlutterVersions,
    required this.selectedFlutterVersion,
    this.reFlutterPatchIpaPath,
    this.reFlutterLogPath,
    this.reFlutterSnapshotHash,
  });

  final String sourceIpaPath;
  final String archiveDirectory;
  final String archivedIpaPath;
  final String reportPath;
  final String appFrameworkPath;
  final int appFrameworkBytes;
  final List<String> detectedFlutterVersions;
  final String selectedFlutterVersion;

  /// reFlutter 引擎替换后产出的可重签 ipa(未启用 patch 时为空)。
  final String? reFlutterPatchIpaPath;

  /// reFlutter 运行日志文件路径。
  final String? reFlutterLogPath;

  /// reFlutter 从 App 二进制识别出的 Dart snapshot hash(决定引擎匹配)。
  final String? reFlutterSnapshotHash;
}

/// 重签名默认参数:默认使用 davinci 开发证书(可在重签页 UI 覆盖)。
const defaultResignSigningIdentity = '42186D5975AA742FF53B92FF930909B1F773BEBE';

const defaultResignCertificateDirectory =
    '/Users/shuaike/Downloads/达芬奇组新iOS开发环境证书_new 2';

/// davinci_dev 描述文件(AppID `H6T46C3NS6.com.davinci.camapp`,非通配)。
const defaultResignProfilePath =
    '$defaultResignCertificateDirectory/davinci_dev.mobileprovision';

/// 与默认 profile 匹配的目标 bundle id;留空则沿用源 ipa 的 bundle id。
const defaultResignBundleIdentifier = 'com.davinci.camapp';

/// 钥匙串中一个可用于代码签名的身份(`security find-identity` 输出)。
class CodeSigningIdentity {
  const CodeSigningIdentity({required this.sha1, required this.commonName});

  final String sha1;
  final String commonName;

  String get label => '$sha1 · $commonName';
}

/// 一次 ipa 重签的输入参数,全部可被外部覆盖。
class IpaResignConfig {
  const IpaResignConfig({
    required this.ipaPath,
    required this.outputDirectory,
    required this.signingIdentity,
    required this.profilePath,
    required this.newBundleId,
    this.newAppName = '',
    this.certificateDirectory = '',
    this.p12Password = '',
    this.excludedTargetIds = const [],
  });

  final String ipaPath;
  final String outputDirectory;

  /// 签名身份:接受 SHA-1 或证书常用名(如 Apple Development: Yihan Wang ...)。
  final String signingIdentity;

  /// .mobileprovision 描述文件路径。
  final String profilePath;

  /// 新 bundle id;为空字符串表示保留源 ipa 的 bundle id。
  final String newBundleId;

  /// 新 App 名称;为空字符串表示保留源 ipa 的显示名称。
  final String newAppName;

  /// 包含 .p12 与各 target .mobileprovision 的证书目录。
  final String certificateDirectory;

  /// .p12 导入密码;为空时会尝试从证书目录说明文本中读取。
  final String p12Password;

  /// 需要从 IPA 中剔除的 target id。id 使用 `Payload/*.app/...` 相对路径。
  final List<String> excludedTargetIds;
}

class IpaResignTargetInfo {
  const IpaResignTargetInfo({
    required this.id,
    required this.bundlePath,
    required this.bundleId,
    required this.displayName,
    required this.executable,
    required this.kind,
    required this.isMain,
  });

  final String id;
  final String bundlePath;
  final String bundleId;
  final String displayName;
  final String executable;
  final String kind;
  final bool isMain;

  bool get canRemove => !isMain;

  String get kindLabel {
    return switch (kind) {
      'main' => '主 App',
      'extension' => 'Extension',
      'watch' => 'Watch App',
      'appClip' => 'App Clip',
      'app' => 'App',
      _ => 'Target',
    };
  }

  String get title => displayName.isNotEmpty ? displayName : _lastPathPart(id);

  String get summary {
    final bundle = bundleId.isEmpty ? 'bundle id 未识别' : bundleId;
    return '$kindLabel · $bundlePath · $bundle';
  }

  static String _lastPathPart(String value) {
    return value.replaceAll('\\', '/').split('/').last;
  }
}

class IpaProvisioningProfileInfo {
  const IpaProvisioningProfileInfo({
    required this.path,
    required this.name,
    required this.applicationIdentifier,
    required this.teamId,
    required this.bundleId,
    required this.isWildcard,
  });

  final String path;
  final String name;
  final String applicationIdentifier;
  final String teamId;
  final String bundleId;
  final bool isWildcard;

  String get fileName => path.replaceAll('\\', '/').split('/').last;

  bool matchesBundleId(String targetBundleId) {
    if (targetBundleId.isEmpty) return false;
    if (isWildcard) {
      final prefix = bundleId.replaceAll('*', '');
      return targetBundleId.startsWith(prefix);
    }
    return bundleId == targetBundleId;
  }
}

class IpaResignCertificateBundle {
  const IpaResignCertificateBundle({
    required this.directoryPath,
    required this.p12Path,
    required this.p12Password,
    required this.profiles,
  });

  final String directoryPath;
  final String p12Path;
  final String p12Password;
  final List<IpaProvisioningProfileInfo> profiles;

  IpaProvisioningProfileInfo? profileForBundleId(String bundleId) {
    for (final profile in profiles) {
      if (!profile.isWildcard && profile.matchesBundleId(bundleId)) {
        return profile;
      }
    }
    for (final profile in profiles) {
      if (profile.matchesBundleId(bundleId)) return profile;
    }
    return null;
  }

  IpaProvisioningProfileInfo? profileForRetainedTarget({
    required String targetBundleId,
    required String originalMainBundleId,
    required String effectiveMainBundleId,
  }) {
    final exact = profileForBundleId(targetBundleId);
    if (exact != null) return exact;

    if (originalMainBundleId.isEmpty ||
        effectiveMainBundleId.isEmpty ||
        originalMainBundleId == effectiveMainBundleId ||
        !targetBundleId.startsWith('$originalMainBundleId.')) {
      return null;
    }

    final suffix = targetBundleId.substring(originalMainBundleId.length);
    final rewrittenBundleId = '$effectiveMainBundleId$suffix';
    for (final profile in profiles) {
      if (profile.bundleId.toLowerCase() == rewrittenBundleId.toLowerCase()) {
        return profile;
      }
    }
    final normalizedSuffix = _normalizedBundleSuffix(suffix);
    for (final profile in profiles) {
      final profileBundleId = profile.bundleId;
      if (!profileBundleId.toLowerCase().startsWith(
        effectiveMainBundleId.toLowerCase(),
      )) {
        continue;
      }
      final profileSuffix = profileBundleId.substring(
        effectiveMainBundleId.length,
      );
      if (_normalizedBundleSuffix(profileSuffix) == normalizedSuffix) {
        return profile;
      }
    }
    return profileForBundleId(rewrittenBundleId);
  }

  static String _normalizedBundleSuffix(String value) {
    final parts = value
        .toLowerCase()
        .split('.')
        .where((part) => part.trim().isNotEmpty)
        .map((part) {
          final normalized = part.replaceAll(RegExp(r'[^a-z0-9]+'), '');
          if (normalized.length > 1 && normalized.endsWith('s')) {
            return normalized.substring(0, normalized.length - 1);
          }
          return normalized;
        })
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.join('.');
  }
}

class IpaResignResult {
  const IpaResignResult({
    required this.sourceIpaPath,
    required this.outputIpaPath,
    required this.effectiveBundleId,
    required this.appName,
    required this.appVersion,
    required this.excludedTargets,
    required this.signedBinaryCount,
    required this.logLines,
  });

  final String sourceIpaPath;
  final String outputIpaPath;
  final String effectiveBundleId;
  final String appName;
  final String appVersion;

  /// 本次被剔除的非主 target 说明(相对主 .app 的路径),为空表示源包没有扩展。
  final List<String> excludedTargets;

  /// 重签的 Mach-O 数量(不含主程序本身)。
  final int signedBinaryCount;

  /// 全程命令日志。
  final List<String> logLines;
}
