part of '../main.dart';

class GeminiTtsPage extends StatefulWidget {
  const GeminiTtsPage({super.key});

  @override
  State<GeminiTtsPage> createState() => _GeminiTtsPageState();
}

class _GeminiTtsPageState extends State<GeminiTtsPage> {
  final _textController = TextEditingController();
  final _filePathController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _langCodeController = TextEditingController(text: 'en-US');
  final _outputDirController = TextEditingController(
    text: _defaultDesktopPath(),
  );
  final _service = GeminiTtsService();

  TtsInputSource _source = TtsInputSource.text;
  String _selectedModel = geminiTtsDefaultModel;
  String _selectedVoice = 'Kore';
  bool _isRunning = false;
  TtsResult? _result;
  String? _error;

  @override
  void dispose() {
    _textController.dispose();
    _filePathController.dispose();
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _langCodeController.dispose();
    _outputDirController.dispose();
    super.dispose();
  }

  Future<void> _runGeminiTts() async {
    if (_isRunning) return;

    setState(() {
      _isRunning = true;
      _result = null;
      _error = null;
    });

    try {
      final result = await _service.createAudio(
        inputSource: _source,
        text: _textController.text,
        filePath: _filePathController.text,
        voice: _selectedVoice,
        langCode: _langCodeController.text.trim(),
        model: _selectedModel,
        apiKey: _apiKeyController.text.trim(),
        baseUrl: _baseUrlController.text.trim(),
        outputDir: _outputDirController.text.trim(),
      );

      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已生成 ${result.file.path}')));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
      }
    }
  }

  Future<void> _chooseTextFile() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        textFilePickerScript(),
      ]);
      if (result.exitCode != 0) return;

      final path = result.stdout.toString().trim();
      if (path.isNotEmpty) {
        setState(() {
          _filePathController.text = path;
          _error = null;
        });
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _revealInFinder() async {
    final file = _result?.file;
    if (file == null) return;
    await Process.run('open', ['-R', file.path]);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('gemini tts 生成'),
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
                  _SectionCard(title: '输入', child: _buildInputSection()),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Gemini 配置',
                    child: _buildConfigSection(),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(title: '参数', child: _buildParameterSection()),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      MacButton(
                        onPressed: _isRunning ? null : _runGeminiTts,
                        icon: Icons.auto_awesome_rounded,
                        label: _isRunning ? '生成中' : '生成',
                        filled: true,
                      ),
                      const SizedBox(width: 12),
                      if (_result != null)
                        MacButton(
                          onPressed: _revealInFinder,
                          icon: Icons.folder_rounded,
                          label: '在 Finder 中显示',
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_result != null)
                    _StatusPanel(
                      icon: Icons.check_circle_rounded,
                      color: const Color(0xFF188038),
                      title: '生成完成',
                      message:
                          '${_result!.file.path}\n'
                          '${_result!.bytes} bytes, ${_result!.mimeType}\n\n'
                          '请求参数:\n${_result!.requestParameters}',
                    ),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '生成失败',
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

  Widget _buildInputSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 260,
          child: CupertinoSlidingSegmentedControl<TtsInputSource>(
            groupValue: _source,
            children: const {
              TtsInputSource.text: Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('文本'),
              ),
              TtsInputSource.filePath: Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('文本文件'),
              ),
            },
            onValueChanged: (value) {
              if (_isRunning || value == null) return;
              setState(() => _source = value);
            },
          ),
        ),
        const SizedBox(height: 16),
        if (_source == TtsInputSource.text)
          MacFieldBlock(
            label: '待生成文本',
            child: MacTextField(
              controller: _textController,
              enabled: !_isRunning,
              minLines: 7,
              maxLines: 12,
              placeholder: '输入要通过 Gemini 生成语音的文本',
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 560;
              final pathView = _SelectedTextFilePath(
                path: _filePathController.text,
              );
              final action = MacButton(
                onPressed: _isRunning ? null : _chooseTextFile,
                icon: Icons.folder_open_rounded,
                label: '选择文本文件',
              );

              return MacFieldBlock(
                label: '文本文件',
                icon: Icons.description_rounded,
                child: isCompact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          pathView,
                          const SizedBox(height: 10),
                          action,
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: pathView),
                          const SizedBox(width: 12),
                          action,
                        ],
                      ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildConfigSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 680;
        final apiKeyField = MacFieldBlock(
          label: 'Gemini API Key',
          icon: Icons.key_rounded,
          child: MacTextField(
            controller: _apiKeyController,
            enabled: !_isRunning,
            placeholder: '留空则读取 GEMINI_TTS_API_KEY',
          ),
        );
        final modelField = MacFieldBlock(
          label: '模型',
          icon: Icons.memory_rounded,
          helper: Text(
            geminiTtsModels[_selectedModel] ?? '',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
          ),
          child: MacPopupField<String>(
            enabled: !_isRunning,
            value: _selectedModel,
            items: [
              for (final model in geminiTtsModels.keys)
                MacPopupItem(model, model),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _selectedModel = value);
            },
          ),
        );
        final baseUrlField = MacFieldBlock(
          label: 'Base URL',
          icon: Icons.public_rounded,
          child: MacTextField(
            controller: _baseUrlController,
            enabled: !_isRunning,
            placeholder: '留空则使用 Google 官方 API；中转地址填根路径',
          ),
        );

        if (!twoColumns) {
          return Column(
            children: [
              apiKeyField,
              const SizedBox(height: 14),
              baseUrlField,
              const SizedBox(height: 14),
              modelField,
            ],
          );
        }

        return Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: apiKeyField),
                const SizedBox(width: 14),
                Expanded(child: modelField),
              ],
            ),
            const SizedBox(height: 14),
            baseUrlField,
          ],
        );
      },
    );
  }

  Widget _buildParameterSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 680;
        final voiceField = MacFieldBlock(
          label: 'voice',
          icon: Icons.record_voice_over_rounded,
          child: MacPopupField<String>(
            enabled: !_isRunning,
            value: _selectedVoice,
            items: [
              for (final voice in geminiTtsVoices) MacPopupItem(voice, voice),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _selectedVoice = value);
            },
          ),
        );
        final langField = MacFieldBlock(
          label: 'langCode',
          icon: Icons.language_rounded,
          child: MacTextField(
            controller: _langCodeController,
            enabled: !_isRunning,
            placeholder: 'en-US',
          ),
        );
        final outputField = MacFieldBlock(
          label: '输出目录',
          icon: Icons.save_alt_rounded,
          child: MacTextField(
            controller: _outputDirController,
            enabled: !_isRunning,
            placeholder: '~/Desktop',
          ),
        );

        if (!twoColumns) {
          return Column(
            children: [
              voiceField,
              const SizedBox(height: 14),
              langField,
              const SizedBox(height: 14),
              outputField,
            ],
          );
        }

        return Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: voiceField),
                const SizedBox(width: 14),
                Expanded(child: langField),
              ],
            ),
            const SizedBox(height: 14),
            outputField,
          ],
        );
      },
    );
  }
}
