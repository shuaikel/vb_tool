part of '../main.dart';

class VideoBlurOverlayService {
  Future<VideoProcessResult> process(VideoProcessConfig config) async {
    final inputPath = _expandHome(config.inputPath.trim());
    final outputPath = _expandHome(config.outputPath.trim());
    if (inputPath.isEmpty) {
      throw const FormatException('输入视频不能为空');
    }
    if (outputPath.isEmpty) {
      throw const FormatException('输出路径不能为空');
    }

    final inputFile = File(inputPath);
    if (!await inputFile.exists()) {
      throw FileSystemException('输入视频不存在', inputPath);
    }

    final outputParent = File(outputPath).parent;
    if (!await outputParent.exists()) {
      await outputParent.create(recursive: true);
    }

    final ffmpeg = await _resolveWorkingExecutable('ffmpeg', const [
      '/opt/homebrew/bin/ffmpeg',
      '/usr/local/bin/ffmpeg',
      '/Applications/Recordly.app/Contents/Resources/app.asar.unpacked/node_modules/ffmpeg-static/ffmpeg',
      '/Applications/Swift Converter.app/Contents/MacOS/ffmpeg',
    ]);
    final duration =
        config.mode != VideoEffectMode.blur &&
            config.overlayMethod == VideoOverlayMethod.blend
        ? await _readVideoDurationSecondsWithFfmpeg(inputPath, ffmpeg)
        : 0.0;
    final filterComplex = buildVideoFilterComplex(
      mode: config.mode,
      blurSigma: config.blurSigma,
      overlayColor: config.overlayColor,
      overlayPosition: config.overlayPosition,
      overlaySize: config.overlaySize,
      overlayMethod: config.overlayMethod,
      blendMode: config.blendMode,
      blendOpacity: config.blendOpacity,
      duration: duration,
    );
    final args = buildVideoFfmpegArguments(
      inputFile: inputPath,
      outputFile: outputPath,
      filterComplex: filterComplex,
      vcodec: config.vcodec,
      crf: config.crf,
      preset: config.preset,
      pixFmt: config.pixFmt,
      bitrate: config.bitrate,
      faststart: config.faststart,
      acodec: config.acodec,
      audioBitrate: config.audioBitrate,
    );

    ProcessResult result;
    try {
      result = await Process.run(ffmpeg, args);
    } on ProcessException catch (error) {
      throw ProcessException(
        ffmpeg,
        args,
        '${error.message}\n\n${_ffmpegInstallHint()}',
        error.errorCode,
      );
    }

    final output = [
      if (result.stdout.toString().trim().isNotEmpty)
        result.stdout.toString().trim(),
      if (result.stderr.toString().trim().isNotEmpty)
        result.stderr.toString().trim(),
    ].join('\n');

    if (result.exitCode != 0) {
      throw ProcessException(
        ffmpeg,
        args,
        '$output\n\n${_ffmpegInstallHint()}',
        result.exitCode,
      );
    }

    return VideoProcessResult(
      inputPath: inputPath,
      outputPath: outputPath,
      command: [ffmpeg, ...args],
      output: output,
    );
  }

  Future<double> readVideoDurationSeconds(String inputPath) async {
    final ffprobe = await _resolveWorkingExecutable('ffprobe', const [
      '/opt/homebrew/bin/ffprobe',
      '/usr/local/bin/ffprobe',
    ]);

    final result = await Process.run(ffprobe, [
      '-v',
      'quiet',
      '-show_entries',
      'format=duration',
      '-of',
      'csv=p=0',
      inputPath,
    ]);
    if (result.exitCode != 0) {
      final output = [
        if (result.stdout.toString().trim().isNotEmpty)
          result.stdout.toString().trim(),
        if (result.stderr.toString().trim().isNotEmpty)
          result.stderr.toString().trim(),
      ].join('\n');
      throw ProcessException(
        ffprobe,
        const [
          '-v',
          'quiet',
          '-show_entries',
          'format=duration',
          '-of',
          'csv=p=0',
        ],
        '$output\n\n${_ffmpegInstallHint()}',
        result.exitCode,
      );
    }
    return double.tryParse(result.stdout.toString().trim()) ?? 0;
  }

  Future<double> _readVideoDurationSecondsWithFfmpeg(
    String inputPath,
    String ffmpeg,
  ) async {
    final result = await Process.run(ffmpeg, ['-i', inputPath]);
    final output = [
      if (result.stdout.toString().trim().isNotEmpty)
        result.stdout.toString().trim(),
      if (result.stderr.toString().trim().isNotEmpty)
        result.stderr.toString().trim(),
    ].join('\n');
    final match = RegExp(
      r'Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)',
    ).firstMatch(output);
    if (match == null) {
      throw ProcessException(
        ffmpeg,
        ['-i', inputPath],
        '无法读取视频时长，blend 叠加模式需要有效时长来限制颜色源。\n\n$output',
        result.exitCode,
      );
    }

    final hours = int.parse(match.group(1)!);
    final minutes = int.parse(match.group(2)!);
    final seconds = double.parse(match.group(3)!);
    final duration = hours * 3600 + minutes * 60 + seconds;
    if (duration <= 0) {
      throw FormatException('无法读取有效的视频时长: $inputPath');
    }
    return duration;
  }

  Future<String> _resolveWorkingExecutable(
    String fallback,
    List<String> candidates,
  ) async {
    final failures = <String>[];
    final executablePaths = <String>[...candidates, fallback];
    final seen = <String>{};

    for (final executable in executablePaths) {
      if (!seen.add(executable)) continue;
      if (executable.contains('/') && !await File(executable).exists()) {
        continue;
      }

      final ProcessResult result;
      try {
        result = await Process.run(executable, const ['-version']);
      } on ProcessException catch (error) {
        failures.add('$executable:\n${error.message}');
        continue;
      }

      if (result.exitCode == 0) {
        return executable;
      }

      final output = [
        if (result.stdout.toString().trim().isNotEmpty)
          result.stdout.toString().trim(),
        if (result.stderr.toString().trim().isNotEmpty)
          result.stderr.toString().trim(),
      ].join('\n');
      failures.add('$executable:\n$output');
    }

    throw ProcessException(
      fallback,
      const ['-version'],
      [
        '未找到可用的 $fallback，或当前安装的 $fallback 无法启动。',
        if (failures.isNotEmpty) failures.join('\n\n'),
        _ffmpegInstallHint(),
      ].join('\n\n'),
    );
  }

  String _ffmpegInstallHint() {
    return '请修复本机 FFmpeg 安装。Homebrew 常见修复命令: '
        'brew reinstall ffmpeg x265，或 brew upgrade ffmpeg x265。';
  }
}
