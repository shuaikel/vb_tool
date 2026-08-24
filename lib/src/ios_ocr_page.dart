part of '../main.dart';

class IosOcrPage extends StatefulWidget {
  const IosOcrPage({super.key});

  @override
  State<IosOcrPage> createState() => _IosOcrPageState();
}

class _IosOcrPageState extends State<IosOcrPage> {
  final _service = IosOcrService();
  final _imagePathController = TextEditingController();
  final _languagesController = TextEditingController(text: 'zh-Hans,en-US');

  IosOcrRecognitionLevel _level = IosOcrRecognitionLevel.accurate;
  bool _usesLanguageCorrection = true;
  bool _isRunning = false;
  bool _isExportingAnnotatedImage = false;
  IosOcrResult? _result;
  IosOcrAnnotatedImageResult? _annotatedImageResult;
  String? _error;

  @override
  void dispose() {
    _imagePathController.dispose();
    _languagesController.dispose();
    super.dispose();
  }

  Future<void> _chooseImage() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        ocrImagePickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final path = result.stdout.toString().trim();
      if (path.isEmpty) return;
      setState(() {
        _imagePathController.text = path;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _recognize() async {
    if (_isRunning) return;
    setState(() {
      _isRunning = true;
      _result = null;
      _annotatedImageResult = null;
      _error = null;
    });

    try {
      final result = await _service.recognize(
        imagePath: _imagePathController.text,
        level: _level,
        languages: _languagesController.text,
        usesLanguageCorrection: _usesLanguageCorrection,
      );
      if (!mounted) return;
      setState(() => _result = result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _exportAnnotatedImage() async {
    final result = _result;
    if (_isExportingAnnotatedImage || result == null) return;

    setState(() {
      _isExportingAnnotatedImage = true;
      _annotatedImageResult = null;
      _error = null;
    });

    try {
      final annotated = await _service.exportAnnotatedImage(
        imagePath: _imagePathController.text,
        result: result,
      );
      if (!mounted) return;
      setState(() => _annotatedImageResult = annotated);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('OCR 标注图片已输出')));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isExportingAnnotatedImage = false);
    }
  }

  Future<void> _revealAnnotatedImage() async {
    final result = _annotatedImageResult;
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

  Future<void> _copyText() async {
    final text = _result?.text.trim();
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('OCR 文本已复制')));
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('本地 OCR'),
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
                  _SectionCard(title: '图片', child: _buildImageSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '识别参数', child: _buildOptionsSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isRunning ? null : _recognize,
                        icon: _isRunning
                            ? Icons.hourglass_top_rounded
                            : Icons.document_scanner_rounded,
                        label: _isRunning ? '识别中' : '开始识别',
                        filled: true,
                      ),
                      if (_result?.text.trim().isNotEmpty == true)
                        MacButton(
                          onPressed: _copyText,
                          icon: Icons.copy_rounded,
                          label: '复制文本',
                        ),
                      if (_result?.boxes.isNotEmpty == true)
                        MacButton(
                          onPressed: _isExportingAnnotatedImage
                              ? null
                              : _exportAnnotatedImage,
                          icon: _isExportingAnnotatedImage
                              ? Icons.hourglass_top_rounded
                              : Icons.palette_rounded,
                          label: _isExportingAnnotatedImage ? '输出中' : '输出标注图片',
                        ),
                      if (_annotatedImageResult != null)
                        MacButton(
                          onPressed: _revealAnnotatedImage,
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
                      title: '识别失败',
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

  Widget _buildImageSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PathRow(
          controller: _imagePathController,
          label: '图片路径',
          icon: Icons.image_rounded,
          buttonLabel: '选择图片',
          enabled: !_isRunning,
          onPressed: _chooseImage,
        ),
        const SizedBox(height: 12),
        const _InlineInfo(
          icon: Icons.lock_rounded,
          color: Color(0xFF5F6368),
          text: '使用 macOS 本机 Apple Vision Framework 识别，不上传到云端或外部服务器。',
        ),
      ],
    );
  }

  Widget _buildOptionsSection() {
    return _ResponsiveFields(
      children: [
        MacFieldBlock(
          label: '识别等级',
          icon: Icons.speed_rounded,
          child: MacPopupField<IosOcrRecognitionLevel>(
            value: _level,
            enabled: !_isRunning,
            items: [
              for (final level in IosOcrRecognitionLevel.values)
                MacPopupItem(level, iosOcrRecognitionLevelLabel(level)),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _level = value);
            },
          ),
        ),
        MacFieldBlock(
          label: '语言提示',
          icon: Icons.language_rounded,
          child: MacTextField(
            controller: _languagesController,
            enabled: !_isRunning,
            placeholder: 'zh-Hans,en-US',
          ),
        ),
        MacFieldBlock(
          label: '语言纠错',
          icon: Icons.spellcheck_rounded,
          child: SizedBox(
            height: 38,
            child: Align(
              alignment: Alignment.centerLeft,
              child: CupertinoSwitch(
                value: _usesLanguageCorrection,
                onChanged: _isRunning
                    ? null
                    : (value) =>
                          setState(() => _usesLanguageCorrection = value),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultSection(IosOcrResult result) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatusPanel(
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF188038),
          title: '识别完成',
          message: formatIosOcrSummary(result),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          title: '识别文本',
          child: SelectableText(
            result.text.trim().isEmpty ? '未识别到文本' : result.text.trim(),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF202124),
              height: 1.55,
            ),
          ),
        ),
        if (result.boxes.isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionCard(
            title: '文本区域',
            child: Column(
              children: [
                for (final box in result.boxes.take(80)) _OcrBoxTile(box: box),
              ],
            ),
          ),
        ],
        if (_annotatedImageResult != null) ...[
          const SizedBox(height: 14),
          _buildAnnotatedImageSection(_annotatedImageResult!),
        ],
      ],
    );
  }

  Widget _buildAnnotatedImageSection(IosOcrAnnotatedImageResult result) {
    final outputFile = File(result.outputPath);
    return _SectionCard(
      title: '标注图片',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StatusPanel(
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF188038),
            title: '输出完成',
            message: formatIosOcrAnnotatedImageSummary(result),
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
                      '无法预览标注图片：$error',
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
    );
  }
}

class _OcrBoxTile extends StatelessWidget {
  const _OcrBoxTile({required this.box});

  final IosOcrBox box;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.crop_free_rounded,
            size: 18,
            color: Color(0xFF5F6368),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              '${box.text}  (${box.x.toStringAsFixed(0)}, ${box.y.toStringAsFixed(0)}, ${box.width.toStringAsFixed(0)}x${box.height.toStringAsFixed(0)})',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: const Color(0xFF3C4043)),
            ),
          ),
        ],
      ),
    );
  }
}
