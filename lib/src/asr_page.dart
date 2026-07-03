part of '../main.dart';

class AsrPage extends StatefulWidget {
  const AsrPage({super.key});

  @override
  State<AsrPage> createState() => _AsrPageState();
}

class _AsrPageState extends State<AsrPage> {
  final _audioPathController = TextEditingController();
  final _textController = TextEditingController();
  final _durationController = TextEditingController();
  final _outputDirController = TextEditingController(
    text: _defaultDesktopPath(),
  );

  bool _isRunning = false;
  List<AsrWordTimestamp> _timestamps = const [];
  File? _outputFile;
  String? _error;

  @override
  void dispose() {
    _audioPathController.dispose();
    _textController.dispose();
    _durationController.dispose();
    _outputDirController.dispose();
    super.dispose();
  }

  Future<void> _chooseAudioFile() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        'POSIX path of (choose file with prompt "选择音频文件")',
      ]);
      if (result.exitCode != 0) return;

      final path = result.stdout.toString().trim();
      if (path.isEmpty) return;

      _audioPathController.text = path;
      await _tryFillAudioDuration(path);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _tryFillAudioDuration(String path) async {
    try {
      final duration = await readWavDurationSeconds(File(_expandHome(path)));
      if (!mounted) return;
      _durationController.text = duration.toStringAsFixed(2);
    } on Object {
      // Non-WAV formats can still be used when the user fills duration manually.
    }
  }

  Future<void> _generate() async {
    if (_isRunning) return;

    setState(() {
      _isRunning = true;
      _timestamps = const [];
      _outputFile = null;
      _error = null;
    });

    try {
      final audioPath = _expandHome(_audioPathController.text.trim());
      if (audioPath.isEmpty) {
        throw const FormatException('音频路径不能为空');
      }

      final audioFile = File(audioPath);
      if (!await audioFile.exists()) {
        throw FileSystemException('音频文件不存在', audioPath);
      }

      final duration = await _resolveDuration(audioFile);
      final timestamps = generateWordTimestamps(_textController.text, duration);
      if (timestamps.isEmpty) {
        throw const FormatException('ASR 文本不能为空');
      }

      final outputFile = await _writeAsrJson(timestamps);
      if (!mounted) return;
      setState(() {
        _timestamps = timestamps;
        _outputFile = outputFile;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
      }
    }
  }

  Future<double> _resolveDuration(File audioFile) async {
    final manual = _durationController.text.trim();
    if (manual.isNotEmpty) {
      final duration = double.tryParse(manual);
      if (duration == null || duration <= 0) {
        throw const FormatException('音频时长必须是大于 0 的数字');
      }
      return duration;
    }

    final duration = await readWavDurationSeconds(audioFile);
    _durationController.text = duration.toStringAsFixed(2);
    return duration;
  }

  Future<File> _writeAsrJson(List<AsrWordTimestamp> timestamps) async {
    final outputDir = _expandHome(
      _outputDirController.text.trim().isEmpty
          ? _defaultDesktopPath()
          : _outputDirController.text.trim(),
    );
    final directory = Directory(outputDir);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final file = File(
      '${directory.path}/asr-output-${_formatTimestamp(DateTime.now())}.json',
    );
    const encoder = JsonEncoder.withIndent('  ');
    final jsonText = encoder.convert([
      for (final timestamp in timestamps) timestamp.toJson(),
    ]);
    return file.writeAsString(jsonText, flush: true);
  }

  Future<void> _revealOutputFile() async {
    final file = _outputFile;
    if (file == null) return;
    await Process.run('open', ['-R', file.path]);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ASR 时间戳'),
        backgroundColor: const Color(0xFFF8FAFD),
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isWide ? 48 : 20,
            20,
            isWide ? 48 : 20,
            32,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionCard(
                    title: '音频',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _audioPathController,
                                enabled: !_isRunning,
                                decoration: const InputDecoration(
                                  labelText: '音频路径',
                                  prefixIcon: Icon(Icons.audio_file_rounded),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            OutlinedButton.icon(
                              onPressed: _isRunning ? null : _chooseAudioFile,
                              icon: const Icon(Icons.folder_open_rounded),
                              label: const Text('选择音频'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _durationController,
                          enabled: !_isRunning,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: '音频时长（秒）',
                            prefixIcon: Icon(Icons.timer_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '文本',
                    child: TextField(
                      controller: _textController,
                      enabled: !_isRunning,
                      minLines: 7,
                      maxLines: 12,
                      decoration: const InputDecoration(
                        labelText: 'ASR 文本',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '输出',
                    child: TextField(
                      controller: _outputDirController,
                      enabled: !_isRunning,
                      decoration: const InputDecoration(
                        labelText: '输出目录',
                        prefixIcon: Icon(Icons.save_alt_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: _isRunning ? null : _generate,
                        icon: _isRunning
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded),
                        label: Text(_isRunning ? '处理中' : '生成时间戳'),
                      ),
                      const SizedBox(width: 12),
                      if (_outputFile != null)
                        OutlinedButton.icon(
                          onPressed: _revealOutputFile,
                          icon: const Icon(Icons.folder_rounded),
                          label: const Text('在 Finder 中显示'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '生成失败',
                      message: _error!,
                    ),
                  if (_timestamps.isNotEmpty)
                    _StatusPanel(
                      icon: Icons.check_circle_rounded,
                      color: const Color(0xFF188038),
                      title: '生成完成',
                      message:
                          '${_outputFile?.path ?? ''}\n${jsonEncode(_timestamps.take(3).map((item) => item.toJson()).toList())}',
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
