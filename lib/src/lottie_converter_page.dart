part of '../main.dart';

class LottieConverterPage extends StatefulWidget {
  const LottieConverterPage({super.key});

  @override
  State<LottieConverterPage> createState() => _LottieConverterPageState();
}

class _LottieConverterPageState extends State<LottieConverterPage> {
  final _inputController = TextEditingController();
  final _outputController = TextEditingController();
  final _service = LottieConverterService();

  bool _convertToWebp = true;
  double _webpQuality = 85;
  bool _isRunning = false;
  String _progress = '';
  LottieConversionResult? _result;
  String? _error;

  @override
  void dispose() {
    _inputController.dispose();
    _outputController.dispose();
    super.dispose();
  }

  Future<void> _chooseInputFolder() async {
    await _choosePath(
      script: folderPickerScript('选择包含 Lottie JSON 的目录'),
      controller: _inputController,
      syncOutputPath: true,
    );
  }

  Future<void> _chooseInputJson() async {
    await _choosePath(
      script: lottieJsonPickerScript(),
      controller: _inputController,
      syncOutputPath: true,
    );
  }

  Future<void> _chooseOutput() async {
    final defaultName = _defaultOutputName();
    await _choosePath(
      script: lottieOutputPickerScript(defaultName),
      controller: _outputController,
    );
  }

  Future<void> _choosePath({
    required String script,
    required TextEditingController controller,
    bool syncOutputPath = false,
  }) async {
    try {
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        controller.text = selectedPath;
        _error = null;
        if (syncOutputPath) {
          _outputController.text = _defaultOutputPathFor(selectedPath);
        }
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  String _defaultOutputName() {
    final input = _inputController.text.trim();
    if (input.isEmpty) return 'output.lottie';
    return '${_inputBaseName(input)}.lottie';
  }

  String _defaultOutputPathFor(String inputPath) {
    final resolved = _expandHome(inputPath.trim());
    if (resolved.isEmpty) return '';
    final isJsonFile = resolved.toLowerCase().endsWith('.json');
    final directory = isJsonFile
        ? File(resolved).parent
        : Directory(resolved);
    return '${directory.path}${Platform.pathSeparator}'
        '${_inputBaseName(resolved)}.lottie';
  }

  String _inputBaseName(String inputPath) {
    final resolved = _expandHome(inputPath.trim());
    if (resolved.isEmpty) return 'output';
    if (resolved.toLowerCase().endsWith('.json')) {
      return path.basenameWithoutExtension(resolved);
    }
    return path.basename(resolved);
  }

  Future<void> _convert() async {
    if (_isRunning) return;
    setState(() {
      _isRunning = true;
      _result = null;
      _error = null;
      _progress = '准备中';
    });

    try {
      final result = await _service.convert(
        inputPath: _inputController.text,
        outputPath: _outputController.text,
        convertImagesToWebp: _convertToWebp,
        webpQuality: _webpQuality.round(),
        onProgress: (message) {
          if (mounted) setState(() => _progress = message);
        },
      );
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已生成 ${path.basename(result.outputPath)}')),
      );
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error is LottieConversionException
              ? error.message
              : error.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _revealOutputFile() async {
    final result = _result;
    if (result == null) return;
    try {
      final revealResult = await Process.run('open', ['-R', result.outputPath]);
      if (revealResult.exitCode != 0) {
        throw ProcessException(
          'open',
          ['-R', result.outputPath],
          revealResult.stderr,
          revealResult.exitCode,
        );
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lottie 转换'),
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
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionCard(title: '资源', child: _buildPathSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '转换选项', child: _buildOptionsSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isRunning ? null : _convert,
                        icon: _isRunning
                            ? Icons.hourglass_top_rounded
                            : Icons.animation_rounded,
                        label: _isRunning ? '转换中' : '开始转换',
                        filled: true,
                      ),
                      MacButton(
                        onPressed: _isRunning ? null : _chooseInputFolder,
                        icon: Icons.folder_open_rounded,
                        label: '选择目录',
                      ),
                      MacButton(
                        onPressed: _isRunning ? null : _chooseInputJson,
                        icon: Icons.data_object_rounded,
                        label: '选择 JSON',
                      ),
                      if (_result != null)
                        MacButton(
                          onPressed: _revealOutputFile,
                          icon: Icons.folder_rounded,
                          label: '在 Finder 中显示',
                        ),
                    ],
                  ),
                  if (_isRunning) ...[
                    const SizedBox(height: 16),
                    _buildProgressPanel(),
                  ],
                  const SizedBox(height: 16),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '转换失败',
                      message: _error!,
                    ),
                  if (_result != null) _buildResultSection(_result!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPathSection() {
    return Column(
      children: [
        _PathRow(
          controller: _inputController,
          label: 'Lottie 目录或 JSON 文件',
          icon: Icons.animation_rounded,
          buttonLabel: '选择目录',
          enabled: !_isRunning,
          onPressed: _chooseInputFolder,
        ),
        const SizedBox(height: 14),
        _PathRow(
          controller: _outputController,
          label: '输出 .lottie 路径',
          icon: Icons.save_alt_rounded,
          buttonLabel: '选择输出位置',
          enabled: !_isRunning,
          onPressed: _chooseOutput,
        ),
        const SizedBox(height: 10),
        const _InlineInfo(
          icon: Icons.info_outline_rounded,
          color: Color(0xFF5F6368),
          text: '支持选择包含 data.json 和 images/ 的目录，也可以直接选择 Lottie JSON 文件；'
              '目录内存在 data.json 时优先使用它。',
        ),
      ],
    );
  }

  Widget _buildOptionsSection() {
    final bodySmall = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.photo_library_rounded,
              size: 18,
              color: Color(0xFF5F6368),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '将图片转换为 WebP',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            SizedBox(
              height: 30,
              child: CupertinoSwitch(
                value: _convertToWebp,
                onChanged: _isRunning
                    ? null
                    : (value) => setState(() => _convertToWebp = value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '开启后逐张转为有损 WebP（保留透明通道）；转换后体积反而变大时会保留原图。'
          'WebP 在 Safari 14+ 与主流 Android WebView 均支持。',
          style: bodySmall,
        ),
        if (_convertToWebp) ...[
          const SizedBox(height: 18),
          MacFieldBlock(
            label: 'WebP 质量 ${_webpQuality.round()}',
            icon: Icons.tune_rounded,
            helper: Text(
              '质量越低体积越小，75~85 通常兼顾观感与体积。',
              style: bodySmall,
            ),
            child: Slider(
              value: _webpQuality,
              min: 50,
              max: 95,
              divisions: 9,
              label: '${_webpQuality.round()}',
              onChanged: _isRunning
                  ? null
                  : (value) => setState(() => _webpQuality = value),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildProgressPanel() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FE),
        border: Border.all(color: const Color(0xFF1A73E8).withValues(alpha: 0.2)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _progress.isEmpty ? '转换中' : _progress,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF174EA6)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultSection(LottieConversionResult result) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _SectionCard(
        title: '转换结果',
        child: _StatusPanel(
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF188038),
          title: '已生成 dotLottie',
          message: formatLottieConversionSummary(result),
        ),
      ),
    );
  }
}
