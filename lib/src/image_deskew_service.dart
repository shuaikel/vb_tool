part of '../main.dart';

class ImageDeskewService {
  static const _channel = MethodChannel('xw_tool/image_deskew');

  Future<ImageDeskewResult> deskew({
    required String inputPath,
    required String outputPath,
    required ImageDeskewMethod method,
    required ImageDeskewBackend backend,
  }) async {
    final resolvedInputPath = _expandHome(inputPath.trim());
    final resolvedOutputPath = _expandHome(outputPath.trim());
    if (resolvedInputPath.isEmpty) {
      throw const FormatException('图片路径不能为空');
    }
    if (resolvedOutputPath.isEmpty) {
      throw const FormatException('输出路径不能为空');
    }

    final input = File(resolvedInputPath);
    if (!await input.exists()) {
      throw FileSystemException('图片不存在', resolvedInputPath);
    }

    final output = File(resolvedOutputPath);
    await output.parent.create(recursive: true);

    return switch (backend) {
      ImageDeskewBackend.dart => _deskewWithDart(
        input: input,
        output: output,
        method: method,
      ),
      ImageDeskewBackend.native => _deskewWithNative(
        inputPath: resolvedInputPath,
        outputPath: resolvedOutputPath,
        method: method,
      ),
    };
  }

  Future<ImageDeskewResult> _deskewWithDart({
    required File input,
    required File output,
    required ImageDeskewMethod method,
  }) async {
    final source = img.decodeImage(await input.readAsBytes());
    if (source == null) {
      throw FormatException('无法读取图片：${input.path}');
    }

    final normalizedSource = img.bakeOrientation(source);
    final angle = _estimateDartAngle(normalizedSource, method);
    final corrected = angle.abs() < 0.05
        ? img.Image.from(normalizedSource)
        : img.copyRotate(
            normalizedSource,
            angle: -angle,
            interpolation: img.Interpolation.linear,
          );
    await output.writeAsBytes(_encodeDeskewImage(corrected, output.path));

    return ImageDeskewResult(
      inputPath: input.path,
      outputPath: output.path,
      method: method,
      backend: ImageDeskewBackend.dart,
      angle: angle,
      width: corrected.width,
      height: corrected.height,
    );
  }

  Future<ImageDeskewResult> _deskewWithNative({
    required String inputPath,
    required String outputPath,
    required ImageDeskewMethod method,
  }) async {
    final response = await _channel.invokeMethod<Object?>('deskew', {
      'inputPath': inputPath,
      'outputPath': outputPath,
      'method': imageDeskewMethodValue(method),
    });
    if (response is! Map) {
      throw const FormatException('原生纠偏返回数据格式不正确');
    }
    return ImageDeskewResult.fromJson({
      ...response,
      'backend': imageDeskewBackendValue(ImageDeskewBackend.native),
    });
  }
}

double _estimateDartAngle(img.Image source, ImageDeskewMethod method) {
  final analysisImage = _resizeForDeskewAnalysis(source);
  final gray = _buildGrayscale(analysisImage);
  final threshold = _otsuThreshold(gray);
  final foreground = _buildForegroundMask(gray, threshold);

  return switch (method) {
    ImageDeskewMethod.contour => _estimateContourAngle(foreground),
    ImageDeskewMethod.hough => _estimateHoughAngle(gray, foreground),
  };
}

img.Image _resizeForDeskewAnalysis(img.Image source) {
  const maxSide = 900;
  final longest = max(source.width, source.height);
  if (longest <= maxSide) return source;

  final scale = maxSide / longest;
  return img.copyResize(
    source,
    width: max(1, (source.width * scale).round()),
    height: max(1, (source.height * scale).round()),
    interpolation: img.Interpolation.average,
  );
}

_DeskewGrayImage _buildGrayscale(img.Image source) {
  final values = Uint8List(source.width * source.height);
  var index = 0;
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      values[index++] = source.getPixel(x, y).luminance.round().clamp(0, 255);
    }
  }
  return _DeskewGrayImage(
    width: source.width,
    height: source.height,
    values: values,
  );
}

int _otsuThreshold(_DeskewGrayImage gray) {
  final histogram = List<int>.filled(256, 0);
  for (final value in gray.values) {
    histogram[value]++;
  }

  final total = gray.values.length;
  var sum = 0.0;
  for (var i = 0; i < histogram.length; i++) {
    sum += i * histogram[i];
  }

  var backgroundWeight = 0;
  var backgroundSum = 0.0;
  var bestVariance = -1.0;
  var threshold = 127;
  for (var i = 0; i < histogram.length; i++) {
    backgroundWeight += histogram[i];
    if (backgroundWeight == 0) continue;

    final foregroundWeight = total - backgroundWeight;
    if (foregroundWeight == 0) break;

    backgroundSum += i * histogram[i];
    final backgroundMean = backgroundSum / backgroundWeight;
    final foregroundMean = (sum - backgroundSum) / foregroundWeight;
    final variance =
        backgroundWeight *
        foregroundWeight *
        pow(backgroundMean - foregroundMean, 2);
    if (variance > bestVariance) {
      bestVariance = variance.toDouble();
      threshold = i;
    }
  }
  return threshold;
}

_DeskewMask _buildForegroundMask(_DeskewGrayImage gray, int threshold) {
  final mask = Uint8List(gray.values.length);
  var darkCount = 0;
  for (final value in gray.values) {
    if (value <= threshold) darkCount++;
  }

  final useDarkForeground = darkCount <= gray.values.length * 0.8;
  for (var i = 0; i < gray.values.length; i++) {
    final isForeground = useDarkForeground
        ? gray.values[i] <= threshold
        : gray.values[i] > threshold;
    mask[i] = isForeground ? 1 : 0;
  }

  return _DeskewMask(width: gray.width, height: gray.height, values: mask);
}

double _estimateContourAngle(_DeskewMask foreground) {
  var n = 0.0;
  var sumX = 0.0;
  var sumY = 0.0;
  var sumXY = 0.0;
  var sumX2 = 0.0;

  final sampleStep = max(1, sqrt(foreground.values.length / 20000).floor());
  for (var y = 0; y < foreground.height; y += sampleStep) {
    final row = y * foreground.width;
    for (var x = 0; x < foreground.width; x += sampleStep) {
      if (foreground.values[row + x] == 0) continue;
      n += 1;
      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumX2 += x * x;
    }
  }

  final denominator = n * sumX2 - sumX * sumX;
  if (n < 2 || denominator.abs() < 0.0001) return 0;

  final slope = (n * sumXY - sumX * sumY) / denominator;
  return _normalizeDeskewAngle(atan(slope) * 180 / pi);
}

double _estimateHoughAngle(_DeskewGrayImage gray, _DeskewMask foreground) {
  final edges = <Point<int>>[];
  final sampleStep = max(1, sqrt(gray.values.length / 30000).floor());
  for (var y = 1; y < gray.height - 1; y += sampleStep) {
    for (var x = 1; x < gray.width - 1; x += sampleStep) {
      final index = y * gray.width + x;
      if (foreground.values[index] == 0) continue;

      final gx =
          -gray.at(x - 1, y - 1) -
          2 * gray.at(x - 1, y) -
          gray.at(x - 1, y + 1) +
          gray.at(x + 1, y - 1) +
          2 * gray.at(x + 1, y) +
          gray.at(x + 1, y + 1);
      final gy =
          -gray.at(x - 1, y - 1) -
          2 * gray.at(x, y - 1) -
          gray.at(x + 1, y - 1) +
          gray.at(x - 1, y + 1) +
          2 * gray.at(x, y + 1) +
          gray.at(x + 1, y + 1);
      if (gx * gx + gy * gy >= 80 * 80) {
        edges.add(Point<int>(x, y));
      }
    }
  }

  if (edges.length < 8) return _estimateContourAngle(foreground);

  final diagonal = sqrt(gray.width * gray.width + gray.height * gray.height);
  final histogramSize = (diagonal * 2).ceil() + 3;
  final offset = diagonal;
  var bestScore = -1.0;
  var bestAngle = 0.0;

  for (var angle = -30.0; angle <= 30.0001; angle += 0.5) {
    final radians = angle * pi / 180;
    final sinA = sin(radians);
    final cosA = cos(radians);
    final histogram = Uint16List(histogramSize);

    for (final point in edges) {
      final projectedRow = point.y * cosA - point.x * sinA;
      final bin = (projectedRow + offset).round();
      if (bin >= 0 && bin < histogram.length) {
        histogram[bin]++;
      }
    }

    var score = 0.0;
    for (final count in histogram) {
      if (count > 1) score += count * count;
    }
    if (score > bestScore) {
      bestScore = score;
      bestAngle = angle;
    }
  }

  return _normalizeDeskewAngle(bestAngle);
}

double _normalizeDeskewAngle(double angle) {
  var normalized = angle;
  while (normalized <= -45) {
    normalized += 90;
  }
  while (normalized > 45) {
    normalized -= 90;
  }
  return normalized;
}

Uint8List _encodeDeskewImage(img.Image image, String outputPath) {
  final lower = outputPath.toLowerCase();
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return img.encodeJpg(image, quality: 95);
  }
  return img.encodePng(image);
}

class _DeskewGrayImage {
  const _DeskewGrayImage({
    required this.width,
    required this.height,
    required this.values,
  });

  final int width;
  final int height;
  final Uint8List values;

  int at(int x, int y) => values[y * width + x];
}

class _DeskewMask {
  const _DeskewMask({
    required this.width,
    required this.height,
    required this.values,
  });

  final int width;
  final int height;
  final Uint8List values;
}
