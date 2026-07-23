part of '../main.dart';

const _defaultSystemVoice = SystemVoiceOption(
  name: 'Samantha',
  languageCode: 'en_US',
  sample: 'Hello! My name is Samantha.',
);

class SystemTtsService {
  Future<List<SystemVoiceOption>> loadVoices() async {
    final result = await Process.run('/usr/bin/say', ['-v', '?']);
    if (result.exitCode != 0) {
      throw ProcessException(
        '/usr/bin/say',
        const ['-v', '?'],
        result.stderr.toString(),
        result.exitCode,
      );
    }

    final voices = parseSystemVoiceOptions(result.stdout.toString());
    return voices.isEmpty ? const [_defaultSystemVoice] : voices;
  }

  Future<TtsResult> createAudio({
    required TtsInputSource inputSource,
    required String text,
    required String filePath,
    required SystemVoiceOption voice,
    required String langCode,
    required String outputDir,
  }) async {
    final resolvedLangCode = langCode.trim();
    final resolvedOutputDir = _expandHome(
      outputDir.isEmpty ? _defaultDesktopPath() : outputDir,
    );
    final inputText = await _resolveInputText(inputSource, text, filePath);

    if (inputText.trim().isEmpty) {
      throw const FormatException('输入内容不能为空');
    }

    final requestParameters = formatSystemTtsRequestParameters(
      content: inputText,
      voice: voice.name,
      voiceLanguage: voice.languageCode,
      langCode: resolvedLangCode,
    );
    debugPrint('系统 TTS 请求参数:\n$requestParameters');

    final outputFile = await _writeAudioWithSay(
      text: inputText,
      voiceName: voice.name,
      outputDir: resolvedOutputDir,
    );
    final bytes = await outputFile.length();
    final lowerOutputPath = outputFile.path.toLowerCase();
    final mimeType = lowerOutputPath.endsWith('.aiff')
        ? 'audio/aiff'
        : 'audio/mpeg';

    return TtsResult(
      file: outputFile,
      bytes: bytes,
      mimeType: mimeType,
      requestParameters: requestParameters,
    );
  }

  Future<String> _resolveInputText(
    TtsInputSource inputSource,
    String text,
    String filePath,
  ) async {
    if (inputSource == TtsInputSource.text) {
      return text;
    }

    final resolvedPath = _expandHome(filePath.trim());
    if (resolvedPath.isEmpty) {
      throw const FormatException('文件路径不能为空');
    }

    final file = File(resolvedPath);
    if (!await file.exists()) {
      throw FileSystemException('文件不存在', resolvedPath);
    }

    return file.readAsString();
  }

  Future<File> _writeAudioWithSay({
    required String text,
    required String voiceName,
    required String outputDir,
  }) async {
    final directory = Directory(outputDir);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final tempDirectory = await Directory.systemTemp.createTemp(
      'xwtool-system-tts-',
    );
    try {
      final inputFile = File('${tempDirectory.path}/input.txt');
      await inputFile.writeAsString(text, flush: true);

      final tempAiffFile = File('${tempDirectory.path}/system-tts.aiff');
      final timestamp = DateTime.now();
      final mp3File = File(
        '${directory.path}/${systemTtsOutputFileName(timestamp)}',
      );
      final aiffFile = File(
        '${directory.path}/${systemTtsOutputFileName(timestamp, extension: 'aiff')}',
      );
      final sayResult = await Process.run('/usr/bin/say', [
        '-v',
        voiceName,
        '-o',
        tempAiffFile.path,
        '-f',
        inputFile.path,
      ]);

      if (sayResult.exitCode != 0) {
        throw ProcessException(
          '/usr/bin/say',
          ['-v', voiceName, '-o', tempAiffFile.path, '-f', inputFile.path],
          sayResult.stderr.toString(),
          sayResult.exitCode,
        );
      }

      final mp3Failures = await _tryConvertAiffToMp3(tempAiffFile, mp3File);
      if (mp3Failures == null) return mp3File;

      await tempAiffFile.copy(aiffFile.path);
      if (await aiffFile.exists() && await aiffFile.length() > 0) {
        debugPrint('MP3 编码器不可用，已降级输出 AIFF:\n${mp3Failures.join('\n')}');
        return aiffFile;
      }

      throw ProcessException('say', [
        tempAiffFile.path,
        aiffFile.path,
      ], '音频转换失败。MP3 编码器不可用，且 AIFF 兜底文件写入失败。\n${mp3Failures.join('\n')}');
    } finally {
      try {
        await tempDirectory.delete(recursive: true);
      } on Object {
        // Temporary cleanup failure should not hide the TTS result/error.
      }
    }
  }

  Future<List<String>?> _tryConvertAiffToMp3(
    File inputFile,
    File outputFile,
  ) async {
    final failures = <String>[];
    final pluginFailure = await _tryConvertAiffToMp3WithFfmpegKit(
      inputFile,
      outputFile,
    );
    if (pluginFailure == null) return null;
    failures.add(pluginFailure);

    for (final encoder in _mp3Encoders(inputFile.path, outputFile.path)) {
      if (encoder.executable.startsWith('/') &&
          !await File(encoder.executable).exists()) {
        failures.add('${encoder.executable}: No such file or directory');
        continue;
      }

      try {
        final result = await Process.run(encoder.executable, encoder.arguments);
        if (result.exitCode == 0 &&
            await outputFile.exists() &&
            await outputFile.length() > 0) {
          return null;
        }

        failures.add(
          '${encoder.executable}: ${result.stderr.toString().trim()}'.trim(),
        );
      } on ProcessException catch (error) {
        failures.add('${encoder.executable}: ${error.message}'.trim());
        continue;
      }
    }

    return failures;
  }

  Future<String?> _tryConvertAiffToMp3WithFfmpegKit(
    File inputFile,
    File outputFile,
  ) async {
    try {
      final session = await FFmpegKit.execute(
        buildSystemTtsFfmpegKitMp3Command(
          inputPath: inputFile.path,
          outputPath: outputFile.path,
        ),
      );
      final returnCode = await session.getReturnCode();
      if (ReturnCode.isSuccess(returnCode) &&
          await outputFile.exists() &&
          await outputFile.length() > 0) {
        return null;
      }

      final logs = (await session.getAllLogsAsString())?.trim() ?? '';
      return 'ffmpeg_kit_flutter_new_audio: $logs'.trim();
    } on Object catch (error) {
      return 'ffmpeg_kit_flutter_new_audio: $error';
    }
  }

  List<_Mp3EncoderCommand> _mp3Encoders(String inputPath, String outputPath) {
    return [
      _Mp3EncoderCommand('/opt/homebrew/bin/lame', [
        '--quiet',
        inputPath,
        outputPath,
      ]),
      _Mp3EncoderCommand('/usr/local/bin/lame', [
        '--quiet',
        inputPath,
        outputPath,
      ]),
      _Mp3EncoderCommand('lame', ['--quiet', inputPath, outputPath]),
      _Mp3EncoderCommand('/opt/homebrew/bin/ffmpeg', [
        '-y',
        '-v',
        'error',
        '-i',
        inputPath,
        '-codec:a',
        'libmp3lame',
        '-q:a',
        '2',
        outputPath,
      ]),
      _Mp3EncoderCommand('/usr/local/bin/ffmpeg', [
        '-y',
        '-v',
        'error',
        '-i',
        inputPath,
        '-codec:a',
        'libmp3lame',
        '-q:a',
        '2',
        outputPath,
      ]),
      _Mp3EncoderCommand('ffmpeg', [
        '-y',
        '-v',
        'error',
        '-i',
        inputPath,
        '-codec:a',
        'libmp3lame',
        '-q:a',
        '2',
        outputPath,
      ]),
    ];
  }
}

class _Mp3EncoderCommand {
  const _Mp3EncoderCommand(this.executable, this.arguments);

  final String executable;
  final List<String> arguments;
}
