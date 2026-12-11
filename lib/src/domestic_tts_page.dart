part of '../main.dart';

class DomesticTtsPage extends StatefulWidget {
  const DomesticTtsPage({this.service, super.key});
  final DomesticTtsService? service;
  @override
  State<DomesticTtsPage> createState() => _DomesticTtsPageState();
}

class _DomesticTtsFields {
  _DomesticTtsFields(
    String voiceId, {
    String modelName = '',
    String languageCode = '',
  }) : voice = TextEditingController(text: voiceId),
       model = TextEditingController(text: modelName),
       language = TextEditingController(text: languageCode);
  final apiKey = TextEditingController();
  final TextEditingController voice;
  final TextEditingController model;
  final TextEditingController language;
  void dispose() {
    for (final controller in [apiKey, voice, model, language]) {
      controller.dispose();
    }
  }
}

class _DomesticTtsPageState extends State<DomesticTtsPage> {
  final _text = TextEditingController();
  final _filePath = TextEditingController();
  final _outputDir = TextEditingController(text: _defaultDesktopPath());
  final _fields = {
    DomesticTtsProvider.qwen: _DomesticTtsFields(QwenVoiceCatalog.defaultVoice),
    DomesticTtsProvider.minimax: _DomesticTtsFields(
      '',
      modelName: 'speech-2.8-turbo',
      languageCode: 'auto',
    ),
    DomesticTtsProvider.doubao: _DomesticTtsFields(
      DoubaoVoiceCatalog.defaultVoice,
      languageCode: 'auto',
    ),
  };
  late final _service = widget.service ?? DomesticTtsService();
  DomesticTtsProvider _provider = DomesticTtsProvider.qwen;
  TtsInputSource _source = TtsInputSource.text;
  List<DomesticVoice> _miniMaxVoices = [];
  DomesticTtsCancellation? _cancellation;
  bool _busy = false;
  bool _loadingVoices = false;
  String? _error;
  String? _voiceStatus;
  TtsResult? _result;
  Process? _player;
  int _playOperation = 0;
  bool _playing = false;
  _DomesticTtsFields get _config => _fields[_provider]!;

  @override
  void dispose() {
    _cancellation?.cancel();
    _playOperation++;
    _player?.kill();
    for (final fields in _fields.values) {
      fields.dispose();
    }
    _text.dispose();
    _filePath.dispose();
    _outputDir.dispose();
    super.dispose();
  }

  void _stopPlayback() {
    _playOperation++;
    _player?.kill();
    _player = null;
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _playAudio() async {
    final file = _result?.file;
    if (file == null) return;
    _stopPlayback();
    final operation = ++_playOperation;
    setState(() {
      _playing = true;
      _error = null;
    });
    try {
      final player = await Process.start('/usr/bin/afplay', [file.path]);
      if (!mounted || operation != _playOperation) {
        player.kill();
        return;
      }
      _player = player;
      // Drain both pipes so a native playback failure cannot block completion.
      unawaited(player.stdout.drain<void>());
      unawaited(player.stderr.drain<void>());
      final exitCode = await player.exitCode;
      if (mounted && operation == _playOperation && exitCode != 0) {
        setState(() => _error = '音频试听失败，请检查文件或音频设备');
      }
    } on Object {
      if (mounted && operation == _playOperation) {
        setState(() => _error = '无法启动音频试听');
      }
    } finally {
      if (mounted && operation == _playOperation) {
        _player = null;
        setState(() => _playing = false);
      }
    }
  }

  Future<void> _run() async {
    if (_busy) return;
    _stopPlayback();
    final token = DomesticTtsCancellation();
    _cancellation = token;
    final provider = _provider;
    final config = _config;
    final apiKey = config.apiKey.text;
    final voice = config.voice.text.trim();
    final model = config.model.text.trim();
    final language = config.language.text.trim();
    final outputDir = _expandHome(
      _outputDir.text.trim().isEmpty
          ? _defaultDesktopPath()
          : _outputDir.text.trim(),
    );
    setState(() {
      _busy = true;
      _result = null;
      _error = null;
    });
    File? partialFile;
    try {
      final text = _source == TtsInputSource.text
          ? _text.text
          : await _readInputFile();
      token.check();
      final options = DomesticTtsOptions(
        provider: provider,
        voice: voice,
        text: text,
        model: model,
        language: language,
      );
      final audio = await _service.synthesize(
        options,
        apiKey: apiKey,
        cancellation: token,
      );
      token.check();
      if (!mounted) return;
      final extension = audio.extension;
      final directory = Directory(outputDir);
      await directory.create(recursive: true);
      token.check();
      final fileName =
          '${provider.apiType}-tts-${DateTime.now().microsecondsSinceEpoch}.$extension';
      final outputPath = path.join(directory.path, fileName);
      partialFile = File('$outputPath.partial');
      await partialFile.writeAsBytes(audio.audio, flush: true);
      token.check();
      final file = await partialFile.rename(outputPath);
      partialFile = null;
      if (!mounted || token.isCancelled) {
        await file.delete();
        if (mounted) setState(() => _error = '请求已取消');
        return;
      }
      final requestParameters = const JsonEncoder.withIndent(
        '  ',
      ).convert(buildDomesticTtsRequest(options));
      setState(
        () => _result = TtsResult(
          file: file,
          bytes: audio.audio.length,
          mimeType: 'audio/${extension == 'mp3' ? 'mpeg' : 'wav'}',
          requestParameters:
              '${provider.label} · 本次 ${audio.billedCharacters} 计费字符\n$requestParameters',
        ),
      );
    } on DomesticTtsException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(
          () => _error = token.isCancelled
              ? '请求已取消'
              : '读取输入或保存音频失败，请检查文件路径、编码与目录权限',
        );
      }
    } finally {
      if (partialFile != null) {
        try {
          await partialFile.delete();
        } on Object {
          /* No completed output was published. */
        }
      }
      if (mounted) setState(() => _busy = false);
      _cancellation = null;
    }
  }

  Future<String> _readInputFile() async {
    final inputPath = _expandHome(_filePath.text.trim());
    if (inputPath.isEmpty) throw const DomesticTtsException('请选择 UTF-8 文本文件');
    return File(inputPath).readAsString();
  }

  Future<void> _chooseTextFile() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        textFilePickerScript(),
      ]);
      if (!mounted || result.exitCode != 0) return;
      final selected = result.stdout.toString().trim();
      if (selected.isNotEmpty) setState(() => _filePath.text = selected);
    } on Object {
      if (mounted) setState(() => _error = '无法打开文件选择器，可直接填写文件路径');
    }
  }

  Future<void> _loadMiniMaxVoices() async {
    if (_busy) return;
    final token = DomesticTtsCancellation();
    _cancellation = token;
    setState(() {
      _busy = true;
      _loadingVoices = true;
      _error = null;
    });
    try {
      final voices = await _service.getMiniMaxVoices(
        apiKey: _config.apiKey.text,
        cancellation: token,
      );
      if (!mounted || token.isCancelled) return;
      setState(() {
        _miniMaxVoices = voices;
        _voiceStatus = '已获取 ${voices.length} 个系统音色';
      });
    } on DomesticTtsException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '获取系统音色失败，请重试');
    } finally {
      _cancellation = null;
      if (mounted) {
        setState(() {
          _busy = false;
          _loadingVoices = false;
        });
      }
    }
  }

  List<DomesticVoice> get _voices => switch (_provider) {
    DomesticTtsProvider.qwen => [
      for (final group in QwenVoiceCatalog.groups)
        for (final voice in group.voices)
          DomesticVoice(
            id: voice.id,
            name: voice.name,
            description: '${voice.description}\n${group.model}',
            category: group.title,
            languages: voice.languages,
            gender: voice.gender,
          ),
    ],
    DomesticTtsProvider.minimax => _miniMaxVoices,
    DomesticTtsProvider.doubao =>
      DoubaoVoiceCatalog.voices.map((voice) => voice.voiceModel).toList(),
  };

  Future<void> _chooseVoice() async {
    final selection = await Navigator.of(context).push<DomesticVoice>(
      MaterialPageRoute(
        builder: (_) => DomesticTtsVoicePicker(
          provider: _provider,
          voices: _voices,
          selectedId: _config.voice.text.trim(),
        ),
      ),
    );
    if (mounted && selection != null) {
      setState(() => _config.voice.text = selection.id);
    }
  }

  Future<void> _reveal() async {
    try {
      final result = await Process.run('open', ['-R', _result!.file.path]);
      if (result.exitCode != 0) throw const FileSystemException();
    } on Object {
      if (mounted) setState(() => _error = '无法在 Finder 中显示文件');
    }
  }

  Widget _field(
    String label,
    TextEditingController controller,
    String hint, {
    Key? key,
    bool secret = false,
  }) => MacFieldBlock(
    label: label,
    child: MacTextField(
      controller: controller,
      placeholder: hint,
      enabled: !_busy,
      obscureText: secret,
      keyOverride: key,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('国内 TTS'),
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
                    title: '供应商与连接配置',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CupertinoSlidingSegmentedControl<DomesticTtsProvider>(
                          groupValue: _provider,
                          children: {
                            for (final provider in DomesticTtsProvider.values)
                              provider: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Text(provider.label),
                              ),
                          },
                          onValueChanged: (value) {
                            if (value == null || _busy) return;
                            setState(() {
                              _provider = value;
                              _error = null;
                            });
                          },
                        ),
                        const SizedBox(height: 16),
                        _field(
                          _provider == DomesticTtsProvider.doubao
                              ? '豆包语音 API Key（新版控制台）'
                              : _provider == DomesticTtsProvider.qwen
                              ? '千问 API Key（北京地域）'
                              : 'MiniMax API Key',
                          _config.apiKey,
                          '输入当前供应商 API Key',
                          secret: true,
                          key: const Key('domestic-api-key'),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'API Key 仅保留在当前页面内存中。',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF5F6368),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (_provider == DomesticTtsProvider.doubao)
                          const Text('服务资源：seed-tts-2.0 · X-Api-Key 认证')
                        else
                          _field(
                            '模型',
                            _config.model,
                            _provider == DomesticTtsProvider.qwen
                                ? '留空则随音色选择 3.1 / 3.0 Flash 模型'
                                : 'speech-2.8-turbo / speech-2.8-hd',
                          ),
                        const SizedBox(height: 14),
                        _field(
                          '合成语言',
                          _config.language,
                          _provider == DomesticTtsProvider.qwen
                              ? '留空则使用音色默认语言；可填写 zh / en / ja'
                              : 'auto（自动识别），或填写语言参数',
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: PopupMenuButton<String>(
                            enabled: !_busy,
                            tooltip: '选择语言预设',
                            onSelected: (value) =>
                                setState(() => _config.language.text = value),
                            itemBuilder: (_) => [
                              for (final entry in _languageLabels.entries)
                                PopupMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            child: const Text(
                              '选择语言预设',
                              style: TextStyle(color: Color(0xFF1A73E8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '音色',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          '原始音色 ID',
                          _config.voice,
                          '从目录选择，或填写供应商原始 ID',
                          key: const Key('domestic-voice-id'),
                        ),
                        const SizedBox(height: 8),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _config.voice,
                          builder: (_, value, _) {
                            final id = value.text.trim();
                            final voice = switch (_provider) {
                              DomesticTtsProvider.qwen => QwenVoiceCatalog.find(
                                id,
                              ),
                              DomesticTtsProvider.doubao =>
                                DoubaoVoiceCatalog.find(id)?.voiceModel,
                              DomesticTtsProvider.minimax =>
                                _miniMaxVoices
                                    .where((voice) => voice.id == id)
                                    .firstOrNull,
                            };
                            return Text(
                              voice == null
                                  ? '可填写未登记音色 ID，由供应商判断是否可用。'
                                  : '${voice.name}\n${voice.description}'
                                        '${_provider == DomesticTtsProvider.qwen ? '\n目录对应模型：${QwenVoiceCatalog.modelFor(id)}（模型留空时使用）' : ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF5F6368),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            MacButton(
                              label: '选择音色',
                              icon: Icons.person_search_rounded,
                              onPressed: _busy ? null : _chooseVoice,
                            ),
                            if (_provider == DomesticTtsProvider.minimax)
                              MacButton(
                                label: _loadingVoices ? '获取中' : '获取系统音色',
                                icon: Icons.refresh_rounded,
                                onPressed: _busy ? null : _loadMiniMaxVoices,
                              ),
                          ],
                        ),
                        if (_provider == DomesticTtsProvider.minimax &&
                            _voiceStatus != null) ...[
                          const SizedBox(height: 8),
                          Text(_voiceStatus!),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '输入与输出',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CupertinoSlidingSegmentedControl<TtsInputSource>(
                          groupValue: _source,
                          children: const {
                            TtsInputSource.text: Text('文本'),
                            TtsInputSource.filePath: Text('文本文件'),
                          },
                          onValueChanged: (value) {
                            if (!_busy && value != null) {
                              setState(() => _source = value);
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        if (_source == TtsInputSource.text)
                          MacFieldBlock(
                            label: '待合成文本',
                            child: MacTextField(
                              controller: _text,
                              enabled: !_busy,
                              minLines: 5,
                              maxLines: 12,
                              keyOverride: const Key('domestic-text'),
                              placeholder:
                                  '输入文本，可沿用 [excited]、[whispers] 等情感前缀',
                            ),
                          )
                        else ...[
                          _field(
                            'UTF-8 文本文件路径',
                            _filePath,
                            '/path/to/text.txt',
                            key: const Key('domestic-file-path'),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: MacButton(
                              label: '选择文本文件',
                              icon: Icons.folder_open_rounded,
                              onPressed: _busy ? null : _chooseTextFile,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        const Text(
                          '沿用各供应商现有情感标签映射；支持情况以服务响应为准。',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF5F6368),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _field(
                          '输出目录',
                          _outputDir,
                          '~/Desktop',
                          key: const Key('domestic-output-dir'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        label: _busy
                            ? (_loadingVoices ? '获取音色中' : '合成中')
                            : '合成并保存',
                        icon: Icons.graphic_eq_rounded,
                        filled: true,
                        onPressed: _busy ? null : _run,
                      ),
                      if (_busy)
                        MacButton(
                          label: '取消请求',
                          icon: Icons.stop_rounded,
                          onPressed: () => _cancellation?.cancel(),
                        ),
                      if (_result != null) ...[
                        MacButton(
                          label: _playing ? '停止试听' : '试听',
                          icon: _playing
                              ? Icons.stop_rounded
                              : Icons.play_arrow_rounded,
                          onPressed: _playing ? _stopPlayback : _playAudio,
                        ),
                        MacButton(
                          label: '在 Finder 中显示',
                          icon: Icons.folder_rounded,
                          onPressed: _reveal,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_result != null)
                    _StatusPanel(
                      icon: Icons.check_circle_rounded,
                      color: const Color(0xFF188038),
                      title: '合成完成',
                      message:
                          '${_result!.file.path}\n${_result!.bytes} bytes, ${_result!.mimeType}\n\n${_result!.requestParameters}',
                    ),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '操作未完成',
                      message: _error!,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Map<String, String> get _languageLabels => switch (_provider) {
    DomesticTtsProvider.qwen => {
      '': '音色默认语言',
      'zh': '中文',
      'en': '英语',
      'ja': '日语',
      'ko': '韩语',
      'fr': '法语',
      'de': '德语',
      'pt': '葡萄牙语',
      'it': '意大利语',
      'vi': '越南语',
      'id': '印尼语',
    },
    DomesticTtsProvider.minimax => miniMaxLanguageLabels,
    DomesticTtsProvider.doubao => {
      'auto': '自动（中英混读）',
      'zh-cn': '中文为主',
      'en': '仅英语',
    },
  };
}
