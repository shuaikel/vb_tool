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
    final resolvedLangCode = langCode.isEmpty ? 'en-US' : langCode;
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

    final outputFile = await _writeMp3WithSay(
      text: inputText,
      voiceName: voice.name,
      outputDir: resolvedOutputDir,
    );
    final bytes = await outputFile.length();

    return TtsResult(
      file: outputFile,
      bytes: bytes,
      mimeType: 'audio/mpeg',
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

  Future<File> _writeMp3WithSay({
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
      final fileName = systemTtsOutputFileName(DateTime.now());
      final outputFile = File('${directory.path}/$fileName');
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

      await _convertAiffToMp3(tempAiffFile, outputFile);

      return outputFile;
    } finally {
      try {
        await tempDirectory.delete(recursive: true);
      } on Object {
        // Temporary cleanup failure should not hide the TTS result/error.
      }
    }
  }

  Future<void> _convertAiffToMp3(File inputFile, File outputFile) async {
    final failures = <String>[];
    for (final encoder in _mp3Encoders(inputFile.path, outputFile.path)) {
      if (encoder.executable.startsWith('/') &&
          !await File(encoder.executable).exists()) {
        continue;
      }

      final result = await Process.run(encoder.executable, encoder.arguments);
      if (result.exitCode == 0 && await outputFile.exists()) {
        return;
      }

      failures.add(
        '${encoder.executable}: ${result.stderr.toString().trim()}'.trim(),
      );
    }

    throw ProcessException('lame', [
      inputFile.path,
      outputFile.path,
    ], 'MP3 转换失败。请安装可用的 lame 编码器。\n${failures.join('\n')}');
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
