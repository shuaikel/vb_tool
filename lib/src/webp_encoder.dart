part of '../main.dart';

const _webpEncodeChannel = MethodChannel('xw_tool/webp');

/// Formats handled by the shared Lottie packaging path.
const _webpLottieExtensions = {'png', 'jpg', 'jpeg', 'bmp', 'tif', 'tiff'};

/// Formats the standalone image converter accepts. HEIC/HEIF are decoded by
/// the macOS ImageIO channel; they fall back to an error if that channel is
/// unavailable.
const _webpImageExtensions = {..._webpLottieExtensions, 'heic', 'heif'};

bool _canConvertToWebp(String extension) =>
    _webpLottieExtensions.contains(_normalizedWebpExtension(extension));

bool _isWebpConvertibleImage(String extension) =>
    _webpImageExtensions.contains(_normalizedWebpExtension(extension));

String _normalizedWebpExtension(String extension) =>
    extension.toLowerCase().replaceFirst(RegExp(r'^\.'), '');

/// Encodes [bytes] to lossy WebP, preferring the native libwebp channel.
/// Both backends carry the ICC profile matching the encoded RGB values. This
/// shared path is used by the standalone converter and Lottie image packaging.
///
/// Returns `null` when neither the native channel nor the pure Dart fallback
/// can decode or encode the image.
Future<Uint8List?> _encodeWebp(Uint8List bytes, int quality) async {
  try {
    final native = await _webpEncodeChannel.invokeMethod<Uint8List>(
      'convertImage',
      {'bytes': bytes, 'quality': quality},
    );
    if (native != null && native.isNotEmpty) return native;
  } on Object {
    // Fall back to the pure Dart encoder when the native channel is absent.
  }

  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    return img.encodeWebP(
      img.bakeOrientation(decoded),
      lossless: false,
      quality: quality.clamp(1, 100),
      method: 4,
      alphaQuality: 100,
    );
  } on Object {
    return null;
  }
}
