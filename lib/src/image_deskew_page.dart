part of '../main.dart';

class ImageDeskewPage extends StatefulWidget {
  const ImageDeskewPage({super.key});

  @override
  State<ImageDeskewPage> createState() => _ImageDeskewPageState();
}

class _ImageDeskewPageState extends State<ImageDeskewPage> {
  final _inputController = TextEditingController();
  final _outputController = TextEditingController(
    text: defaultImageDeskewOutputPath(),
  );
  final _service = ImageDeskewService();

  ImageDeskewMethod _method = ImageDeskewMethod.contour;
  ImageDeskewBackend _backend = ImageDeskewBackend.dart;
  bool _isRunning = false;
  ImageDeskewResult? _result;
  String? _error;

  @override
  void dispose() {
    _inputController.dispose();
    _outputController.dispose();
    super.dispose();
  }

  Future<void> _chooseInput() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        imageDeskewPickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final path = result.stdout.toString().trim();
      if (path.isEmpty || !mounted) return;
      setState(() {
        _inputController.text = path;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseOutput() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        imageDeskewOutputPickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final path = result.stdout.toString().trim();
      if (path.isEmpty || !mounted) return;
      setState(() {
        _outputController.text = path;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _deskew() async {
    if (_isRunning) return;
    setState(() {
      _isRunning = true;
      _result = null;
      _error = null;
    });

    try {
      final result = await _service.deskew(
        inputPath: _inputController.text,
        outputPath: _outputController.text,
        method: _method,
        backend: _backend,
      );
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('图片纠偏完成')));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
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
          [
            if (revealResult.stdout.toString().trim().isNotEmpty)
              revealResult.stdout.toString().trim(),
            if (revealResult.stderr.toString().trim().isNotEmpty)
              revealResult.stderr.toString().trim(),
          ].join('\n'),
          revealResult.exitCode,
        );
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('图片纠偏'),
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
                  _SectionCard(title: '图片', child: _buildPathSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '纠偏参数', child: _buildOptionsSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isRunning ? null : _deskew,
                        icon: _isRunning
                            ? Icons.hourglass_top_rounded
                            : Icons.crop_rotate_rounded,
                        label: _isRunning ? '处理中' : '开始纠偏',
                        filled: true,
                      ),
                      if (_result != null)
                        MacButton(
                          onPressed: _revealOutputFile,
                          icon: Icons.folder_rounded,
                          label: '在 Finder 中显示',
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '纠偏失败',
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
          label: '图片路径',
          icon: Icons.image_rounded,
          buttonLabel: '选择图片',
          enabled: !_isRunning,
          onPressed: _chooseInput,
        ),
        const SizedBox(height: 14),
        _PathRow(
          controller: _outputController,
          label: '输出路径',
          icon: Icons.save_alt_rounded,
          buttonLabel: '选择输出位置',
          enabled: !_isRunning,
          onPressed: _chooseOutput,
        ),
        MacFieldBlock(
          label: '处理后端',
          icon: Icons.memory_rounded,
          child: MacPopupField<ImageDeskewBackend>(
            value: _backend,
            enabled: !_isRunning,
            items: [
              for (final backend in ImageDeskewBackend.values)
                MacPopupItem(backend, imageDeskewBackendLabel(backend)),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _backend = value);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOptionsSection() {
    return _ResponsiveFields(
      children: [
        MacFieldBlock(
          label: '纠偏方式',
          icon: Icons.tune_rounded,
          child: MacPopupField<ImageDeskewMethod>(
            value: _method,
            enabled: !_isRunning,
            items: [
              for (final method in ImageDeskewMethod.values)
                MacPopupItem(method, imageDeskewMethodLabel(method)),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _method = value);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildResultSection(ImageDeskewResult result) {
    final outputFile = File(result.outputPath);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _SectionCard(
        title: '处理结果',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusPanel(
              icon: Icons.check_circle_rounded,
              color: const Color(0xFF188038),
              title: '纠偏完成',
              message: formatImageDeskewSummary(result),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                constraints: const BoxConstraints(maxHeight: 520),
                color: const Color(0xFFF1F3F4),
                alignment: Alignment.center,
                child: Image.file(
                  outputFile,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        '无法预览输出图片：$error',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF5F6368),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
