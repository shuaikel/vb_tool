part of '../main.dart';

class TtsPage extends StatefulWidget {
  const TtsPage({super.key});

  @override
  State<TtsPage> createState() => _TtsPageState();
}

class _TtsPageState extends State<TtsPage> {
  final _textController = TextEditingController();
  final _filePathController = TextEditingController();
  final _langCodeController = TextEditingController(text: 'en-US');
  final _voiceConfigPathController = TextEditingController(
    text: _defaultVoiceConfigPath(),
  );
  final _outputDirController = TextEditingController(
    text: _defaultDesktopPath(),
  );
  final _ttsService = TtsService();
  final _systemTtsService = SystemTtsService();

  List<VoiceOption> _voiceOptions = const [
    VoiceOption(identifier: 'Sulafat', displayName: 'Sulafat', gender: '-'),
  ];
  List<SystemVoiceOption> _systemVoiceOptions = const [_defaultSystemVoice];
  String _selectedVoiceIdentifier = 'Sulafat';
  String _selectedSystemVoiceName = _defaultSystemVoice.name;
  TtsInputSource _source = TtsInputSource.text;
  TtsEngine _engine = TtsEngine.remote;
  bool _isRunning = false;
  TtsResult? _result;
  String? _error;
  String? _voiceConfigStatus;
  String? _voiceConfigError;

  @override
  void initState() {
    super.initState();
    _loadSystemVoices();
  }

  @override
  void dispose() {
    _textController.dispose();
    _filePathController.dispose();
    _langCodeController.dispose();
    _voiceConfigPathController.dispose();
    _outputDirController.dispose();
    super.dispose();
  }

  Future<void> _runTts() async {
    if (_isRunning) return;

    setState(() {
      _isRunning = true;
      _result = null;
      _error = null;
    });

    try {
      final result = _engine == TtsEngine.system
          ? await _systemTtsService.createAudio(
              inputSource: _source,
              text: _textController.text,
              filePath: _filePathController.text,
              voice: _selectedSystemVoice,
              langCode: _langCodeController.text.trim(),
              outputDir: _outputDirController.text.trim(),
            )
          : await _ttsService.createAudio(
              inputSource: _source,
              text: _textController.text,
              filePath: _filePathController.text,
              voice: _selectedVoiceIdentifier,
              langCode: _langCodeController.text.trim(),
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

  SystemVoiceOption get _selectedSystemVoice {
    return _systemVoiceOptions.firstWhere(
      (voice) => voice.name == _selectedSystemVoiceName,
      orElse: () => _systemVoiceOptions.first,
    );
  }

  Future<void> _loadSystemVoices() async {
    try {
      final voices = await _systemTtsService.loadVoices();
      if (!mounted) return;
      setState(() {
        _systemVoiceOptions = voices;
        if (!voices.any((voice) => voice.name == _selectedSystemVoiceName)) {
          _selectedSystemVoiceName = voices.first.name;
        }
      });
    } on Object {
      // Keep the built-in fallback so the page remains usable.
    }
  }

  Future<void> _revealInFinder() async {
    final file = _result?.file;
    if (file == null) return;
    await Process.run('open', ['-R', file.path]);
  }

  Future<void> _chooseVoiceConfigJson() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        voiceConfigPickerScript(),
      ]);
      if (result.exitCode != 0) return;

      final path = result.stdout.toString().trim();
      if (path.isNotEmpty) {
        _voiceConfigPathController.text = path;
        await _importVoiceConfig();
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _voiceConfigError = error.toString();
        _voiceConfigStatus = null;
      });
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

  Future<void> _importVoiceConfig() async {
    final path = _expandHome(_voiceConfigPathController.text.trim());
    if (path.isEmpty) {
      setState(() {
        _voiceConfigError = 'JSON 配置路径不能为空';
        _voiceConfigStatus = null;
      });
      return;
    }

    try {
      final content = await File(path).readAsString();
      final voices = parseVoiceOptions(content);
      if (voices.isEmpty) {
        throw const FormatException('JSON 配置中没有可用 voice');
      }

      final previous = _selectedVoiceIdentifier;
      setState(() {
        _voiceOptions = voices;
        _selectedVoiceIdentifier =
            voices.any((voice) => voice.identifier == previous)
            ? previous
            : voices.first.identifier;
        _voiceConfigStatus = '已导入 ${voices.length} 个 voice';
        _voiceConfigError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _voiceConfigError = error.toString();
        _voiceConfigStatus = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TTS 转录'),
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
                    title: '输入',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 260,
                          child:
                              CupertinoSlidingSegmentedControl<TtsInputSource>(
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
                            label: '待转语音文本',
                            child: MacTextField(
                              controller: _textController,
                              enabled: !_isRunning,
                              minLines: 7,
                              maxLines: 12,
                              placeholder: '输入要转成语音的文本',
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '生成引擎',
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: 300,
                        child: CupertinoSlidingSegmentedControl<TtsEngine>(
                          groupValue: _engine,
                          children: const {
                            TtsEngine.remote: Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text('远端 TTS'),
                            ),
                            TtsEngine.system: Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text('系统 TTS'),
                            ),
                          },
                          onValueChanged: (value) {
                            if (_isRunning || value == null) return;
                            setState(() => _engine = value);
                          },
                        ),
                      ),
                    ),
                  ),
                  if (_engine == TtsEngine.remote) ...[
                    const SizedBox(height: 16),
                    _SectionCard(
                      title: '语音配置',
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompact = constraints.maxWidth < 720;
                          final pathField = MacFieldBlock(
                            label: 'JSON 配置路径',
                            icon: Icons.data_object_rounded,
                            child: MacTextField(
                              keyOverride: const Key('voice_config_path'),
                              controller: _voiceConfigPathController,
                              enabled: !_isRunning,
                              placeholder: '~/Desktop/ailistenv110voice.json',
                            ),
                          );
                          final actions = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MacButton(
                                onPressed: _isRunning
                                    ? null
                                    : _chooseVoiceConfigJson,
                                icon: Icons.folder_open_rounded,
                                label: '选择 JSON',
                              ),
                              const SizedBox(width: 10),
                              MacButton(
                                onPressed: _isRunning
                                    ? null
                                    : _importVoiceConfig,
                                icon: Icons.upload_file_rounded,
                                label: '导入',
                              ),
                            ],
                          );

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (isCompact) ...[
                                pathField,
                                const SizedBox(height: 12),
                                actions,
                              ] else
                                Row(
                                  children: [
                                    Expanded(child: pathField),
                                    const SizedBox(width: 12),
                                    actions,
                                  ],
                                ),
                              if (_voiceConfigStatus != null) ...[
                                const SizedBox(height: 12),
                                _InlineInfo(
                                  icon: Icons.check_circle_rounded,
                                  color: const Color(0xFF188038),
                                  text: _voiceConfigStatus!,
                                ),
                              ],
                              if (_voiceConfigError != null) ...[
                                const SizedBox(height: 12),
                                _InlineInfo(
                                  icon: Icons.error_rounded,
                                  color: const Color(0xFFD93025),
                                  text: _voiceConfigError!,
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '参数',
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final twoColumns = constraints.maxWidth >= 680;
                        final fields = <Widget>[
                          if (_engine == TtsEngine.system)
                            _SystemVoiceSelector(
                              enabled: !_isRunning,
                              options: _systemVoiceOptions,
                              selectedName: _selectedSystemVoiceName,
                              onChanged: (name) {
                                if (name == null) return;
                                setState(() => _selectedSystemVoiceName = name);
                              },
                            )
                          else
                            VoiceSelector(
                              enabled: !_isRunning,
                              options: _voiceOptions,
                              selectedIdentifier: _selectedVoiceIdentifier,
                              onChanged: (identifier) {
                                if (identifier == null) return;
                                setState(
                                  () => _selectedVoiceIdentifier = identifier,
                                );
                              },
                            ),
                          MacFieldBlock(
                            label: 'langCode',
                            icon: Icons.language_rounded,
                            child: MacTextField(
                              controller: _langCodeController,
                              enabled: !_isRunning,
                              placeholder: 'en-US',
                            ),
                          ),
                        ];

                        if (!twoColumns) {
                          return Column(
                            children: [
                              fields[0],
                              const SizedBox(height: 14),
                              fields[1],
                              const SizedBox(height: 14),
                              MacFieldBlock(
                                label: '输出目录',
                                icon: Icons.save_alt_rounded,
                                child: MacTextField(
                                  controller: _outputDirController,
                                  enabled: !_isRunning,
                                  placeholder: '~/Desktop',
                                ),
                              ),
                            ],
                          );
                        }

                        return Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: fields[0]),
                                const SizedBox(width: 14),
                                Expanded(child: fields[1]),
                              ],
                            ),
                            const SizedBox(height: 14),
                            MacFieldBlock(
                              label: '输出目录',
                              icon: Icons.save_alt_rounded,
                              child: MacTextField(
                                controller: _outputDirController,
                                enabled: !_isRunning,
                                placeholder: '~/Desktop',
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      MacButton(
                        onPressed: _isRunning ? null : _runTts,
                        icon: Icons.play_arrow_rounded,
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
}

class _SelectedTextFilePath extends StatelessWidget {
  const _SelectedTextFilePath({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final hasPath = path.trim().isNotEmpty;
    return Container(
      constraints: const BoxConstraints(minHeight: 38),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        border: Border.all(color: const Color(0xFFD1D1D6)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Icon(
            hasPath ? Icons.article_rounded : Icons.insert_drive_file_rounded,
            size: 18,
            color: hasPath ? const Color(0xFF1A73E8) : const Color(0xFF8E8E93),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              hasPath ? path.trim() : '未选择文件',
              maxLines: 2,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: hasPath
                    ? const Color(0xFF202124)
                    : const Color(0xFF8E8E93),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SystemVoiceSelector extends StatelessWidget {
  const _SystemVoiceSelector({
    required this.enabled,
    required this.options,
    required this.selectedName,
    required this.onChanged,
  });

  final bool enabled;
  final List<SystemVoiceOption> options;
  final String selectedName;
  final ValueChanged<String?> onChanged;

  Future<void> _showPicker(BuildContext context) async {
    if (!enabled) return;

    final selected = await showDialog<SystemVoiceOption>(
      context: context,
      builder: (context) {
        return _SystemVoicePickerDialog(
          options: options,
          selectedName: selectedName,
        );
      },
    );
    if (selected != null) {
      onChanged(selected.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = options.firstWhere(
      (voice) => voice.name == selectedName,
      orElse: () => options.first,
    );

    return MacFieldBlock(
      label: '系统音色',
      icon: Icons.record_voice_over_rounded,
      helper: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaChip(
                icon: Icons.language_rounded,
                label: selected.languageCode,
              ),
              _MetaChip(icon: Icons.desktop_mac_rounded, label: 'macOS say'),
            ],
          ),
          if (selected.sample.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              selected.sample,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
            ),
          ],
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: enabled ? () => _showPicker(context) : null,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: enabled ? CupertinoColors.white : const Color(0xFFF5F5F7),
            border: Border.all(color: const Color(0xFFD1D1D6)),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF202124),
                  ),
                ),
              ),
              const Icon(
                CupertinoIcons.search,
                size: 15,
                color: Color(0xFF8E8E93),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SystemVoicePickerDialog extends StatefulWidget {
  const _SystemVoicePickerDialog({
    required this.options,
    required this.selectedName,
  });

  final List<SystemVoiceOption> options;
  final String selectedName;

  @override
  State<_SystemVoicePickerDialog> createState() =>
      _SystemVoicePickerDialogState();
}

class _SystemVoicePickerDialogState extends State<_SystemVoicePickerDialog> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = filterSystemVoices(widget.options, _searchController.text);
    final grouped = groupSystemVoicesByLanguage(filtered);

    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '选择系统音色',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: const Color(0xFF202124),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                key: const Key('system_voice_search'),
                controller: _searchController,
                placeholder: '搜索音色、语言或示例文本',
                prefix: const Padding(
                  padding: EdgeInsets.only(left: 10),
                  child: Icon(
                    CupertinoIcons.search,
                    size: 16,
                    color: Color(0xFF8E8E93),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: CupertinoColors.white,
                  border: Border.all(color: const Color(0xFFD1D1D6)),
                  borderRadius: BorderRadius.circular(7),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: grouped.isEmpty
                    ? Center(
                        child: Text(
                          '未找到匹配音色',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: const Color(0xFF5F6368)),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final entry in grouped.entries)
                            _SystemVoiceLanguageGroup(
                              languageCode: entry.key,
                              voices: entry.value,
                              selectedName: widget.selectedName,
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SystemVoiceLanguageGroup extends StatelessWidget {
  const _SystemVoiceLanguageGroup({
    required this.languageCode,
    required this.voices,
    required this.selectedName,
  });

  final String languageCode;
  final List<SystemVoiceOption> voices;
  final String selectedName;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
            child: Text(
              '$languageCode (${voices.length})',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: const Color(0xFF5F6368),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final voice in voices)
            _SystemVoicePickerRow(
              voice: voice,
              selected: voice.name == selectedName,
            ),
        ],
      ),
    );
  }
}

class _SystemVoicePickerRow extends StatelessWidget {
  const _SystemVoicePickerRow({required this.voice, required this.selected});

  final SystemVoiceOption voice;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: () => Navigator.of(context).pop(voice),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE8F0FE) : const Color(0xFFFFFFFF),
            border: Border.all(
              color: selected
                  ? const Color(0xFF1A73E8)
                  : const Color(0xFFE3E7EE),
            ),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      voice.name,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF202124),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (voice.sample.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        voice.sample,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF5F6368),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF1A73E8),
                  size: 18,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
