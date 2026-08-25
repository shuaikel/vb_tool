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

  bool _isRunning = false;
  ImageDeskewResult? _result;
  String? _error;

  @override
  void dispose() {
    _inputController.dispose();
    _outputController.dispose();
    super.dispose();
  }

  Future<void> _chooseInput() => _choosePath(
    script: imageDeskewPickerScript(),
    controller: _inputController,
  );

  Future<void> _chooseOutput() => _choosePath(
    script: imageDeskewOutputPickerScript(),
    controller: _outputController,
  );

  Future<void> _choosePath({
    required String script,
    required TextEditingController controller,
  }) async {
    try {
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        controller.text = selectedPath;
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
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
      );
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.wasDocumentDetected ? '文档透视校正完成' : '未检测到文档边缘，已完成图像增强',
          ),
        ),
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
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
                  _SectionCard(title: '文档透视校正', child: _buildPipelineSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isRunning ? null : _deskew,
                        icon: _isRunning
                            ? Icons.hourglass_top_rounded
                            : Icons.document_scanner_rounded,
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
      ],
    );
  }

  Widget _buildPipelineSection() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PipelineStep(icon: Icons.crop_free_rounded, label: 'Vision 矩形检测'),
        _PipelineStep(icon: Icons.crop_rounded, label: '四点透视校正'),
        _PipelineStep(icon: Icons.auto_fix_high_rounded, label: '灰度、边缘与图像增强'),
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
              icon: result.wasDocumentDetected
                  ? Icons.check_circle_rounded
                  : Icons.info_outline_rounded,
              color: result.wasDocumentDetected
                  ? const Color(0xFF188038)
                  : const Color(0xFFF9AB00),
              title: result.wasDocumentDetected ? '透视校正完成' : '已完成增强',
              message: formatImageDeskewSummary(result),
            ),
            const SizedBox(height: 14),
            _DeskewImagePreview(file: outputFile),
            if (result.stages.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                '处理阶段',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final stage in result.stages)
                    _DeskewStagePreview(stage: stage),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PipelineStep extends StatelessWidget {
  const _PipelineStep({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF1A73E8)),
          const SizedBox(width: 10),
          Text(label),
        ],
      ),
    );
  }
}

class _DeskewImagePreview extends StatelessWidget {
  const _DeskewImagePreview({required this.file});

  final File file;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 520),
        color: const Color(0xFFF1F3F4),
        alignment: Alignment.center,
        child: Image.file(
          file,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text('无法预览输出图片：$error'),
          ),
        ),
      ),
    );
  }
}

class _DeskewStagePreview extends StatelessWidget {
  const _DeskewStagePreview({required this.stage});

  final ImageDeskewStage stage;

  @override
  Widget build(BuildContext context) {
    final file = File(stage.path);
    return SizedBox(
      width: 210,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _deskewStageLabel(stage.label),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          AspectRatio(
            aspectRatio: 4 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                color: const Color(0xFFF1F3F4),
                child: Image.file(
                  file,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.broken_image_rounded),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _deskewStageLabel(String value) {
  return switch (value) {
    'original' => '原图',
    'grayscale' => '灰度',
    'blurred' => '模糊',
    'edges' => '边缘',
    'contour' => '文档轮廓',
    'corrected' => '透视校正',
    'enhanced' => '增强输出',
    _ => value,
  };
}
