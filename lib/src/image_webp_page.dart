part of '../main.dart';

class ImageWebpPage extends StatefulWidget {
  const ImageWebpPage({super.key});

  @override
  State<ImageWebpPage> createState() => _ImageWebpPageState();
}

class _ImageWebpPageState extends State<ImageWebpPage> {
  final _inputController = TextEditingController();
  final _outputController = TextEditingController(
    text: defaultImageWebpOutputDirectory(),
  );
  final _service = ImageWebpConverterService();

  double _quality = 85;
  bool _recursive = true;
  bool _overwrite = false;
  bool _skipWhenLarger = false;
  bool _isRunning = false;
  String _progress = '';
  ImageWebpBatchResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_handleInputChanged);
  }

  void _handleInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _inputController
      ..removeListener(_handleInputChanged)
      ..dispose();
    _outputController.dispose();
    super.dispose();
  }

  List<String> get _inputPaths => _inputController.text
      .split(RegExp(r'[\r\n]+'))
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  Future<void> _chooseInputFolder() => _choosePath(
    script: folderPickerScript('选择包含图片的目录'),
    controller: _inputController,
  );

  Future<void> _chooseInputImages() => _choosePath(
    script: webpImagesPickerScript(),
    controller: _inputController,
  );

  Future<void> _chooseOutput() => _choosePath(
    script: folderPickerScript('选择 WebP 输出目录'),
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
        inputPaths: _inputPaths,
        outputDirectory: _outputController.text,
        quality: _quality.round(),
        recursive: _recursive,
        overwrite: _overwrite,
        skipWhenLarger: _skipWhenLarger,
        onProgress: (message) {
          if (mounted) setState(() => _progress = message);
        },
      );
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已转换 ${result.convertedCount} 张图片')),
      );
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error is ImageWebpConversionException
              ? error.message
              : error.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _revealOutputDirectory() async {
    final result = _result;
    if (result == null) return;
    try {
      final revealResult = await Process.run('open', [result.outputDirectory]);
      if (revealResult.exitCode != 0) {
        throw ProcessException(
          'open',
          [result.outputDirectory],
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
        title: const Text('图片转 WebP'),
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
                            : Icons.image_rounded,
                        label: _isRunning ? '转换中' : '开始转换',
                        filled: true,
                      ),
                      MacButton(
                        onPressed: _isRunning ? null : _chooseInputFolder,
                        icon: Icons.folder_open_rounded,
                        label: '选择目录',
                      ),
                      MacButton(
                        onPressed: _isRunning ? null : _chooseInputImages,
                        icon: Icons.add_photo_alternate_rounded,
                        label: '选择图片（可多选）',
                      ),
                      if (_result != null)
                        MacButton(
                          onPressed: _revealOutputDirectory,
                          icon: Icons.folder_rounded,
                          label: '打开输出目录',
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_isRunning) _buildProgressPanel(),
                  if (_isRunning) const SizedBox(height: 16),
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
    final inputCount = _inputPaths.length;
    final helperStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368));
    return Column(
      children: [
        MacFieldBlock(
          label: '图片文件或目录（可多选）',
          icon: Icons.image_rounded,
          helper: Text(
            inputCount > 1
                ? '已选择 $inputCount 个路径；目录会自动展开其中的图片。'
                : '可选择多张图片，或选择目录后转换其下所有支持的图片。',
            style: helperStyle,
          ),
          child: Column(
            children: [
              MacTextField(
                controller: _inputController,
                placeholder: '选择图片或目录，也可手动输入多个路径（每行一个）',
                enabled: !_isRunning,
                minLines: 1,
                maxLines: 4,
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    MacButton(
                      onPressed: _isRunning ? null : _chooseInputImages,
                      icon: Icons.add_photo_alternate_rounded,
                      label: '选择图片（可多选）',
                    ),
                    MacButton(
                      onPressed: _isRunning ? null : _chooseInputFolder,
                      icon: Icons.folder_open_rounded,
                      label: '选择目录',
                    ),
                    if (inputCount > 0)
                      MacButton(
                        onPressed: _isRunning
                            ? null
                            : () => setState(_inputController.clear),
                        icon: Icons.clear_rounded,
                        label: '清空',
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _PathRow(
          controller: _outputController,
          label: '输出目录',
          icon: Icons.save_alt_rounded,
          buttonLabel: '选择输出目录',
          enabled: !_isRunning,
          onPressed: _chooseOutput,
        ),
        const SizedBox(height: 10),
        const _InlineInfo(
          icon: Icons.info_outline_rounded,
          color: Color(0xFF5F6368),
          text:
              '支持 PNG、JPEG、BMP、TIFF、HEIC；路径为目录时会展开其中所有支持的图片，'
              'WebP、GIF 等不会重复转换。输出文件名为原文件名 + .webp。',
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
        MacFieldBlock(
          label: 'WebP 质量 ${_quality.round()}',
          icon: Icons.tune_rounded,
          helper: Text('质量越低体积越小，75~85 通常兼顾观感与体积；保留透明通道。', style: bodySmall),
          child: Slider(
            value: _quality,
            min: 40,
            max: 100,
            divisions: 12,
            label: '${_quality.round()}',
            onChanged: _isRunning
                ? null
                : (value) => setState(() => _quality = value),
          ),
        ),
        const SizedBox(height: 8),
        _buildSwitchRow(
          icon: Icons.account_tree_rounded,
          title: '包含子目录',
          description: '输入为目录时递归查找子目录中的图片。',
          value: _recursive,
          onChanged: (value) => setState(() => _recursive = value),
        ),
        _buildSwitchRow(
          icon: Icons.auto_delete_rounded,
          title: '覆盖已存在的 WebP',
          description: '关闭时，输出文件已存在会跳过并保留原文件。',
          value: _overwrite,
          onChanged: (value) => setState(() => _overwrite = value),
        ),
        _buildSwitchRow(
          icon: Icons.compress_rounded,
          title: '体积更大时跳过',
          description: '编码结果比原图大时不下发文件，避免小图变大。',
          value: _skipWhenLarger,
          onChanged: (value) => setState(() => _skipWhenLarger = value),
        ),
      ],
    );
  }

  Widget _buildSwitchRow({
    required IconData icon,
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final bodySmall = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: const Color(0xFF5F6368)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(description, style: bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            height: 30,
            child: CupertinoSwitch(
              value: value,
              onChanged: _isRunning ? null : onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressPanel() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FE),
        border: Border.all(
          color: const Color(0xFF1A73E8).withValues(alpha: 0.2),
        ),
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

  Widget _buildResultSection(ImageWebpBatchResult result) {
    final hasFailure = result.failedCount > 0;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _SectionCard(
        title: '转换结果',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusPanel(
              icon: hasFailure
                  ? Icons.warning_amber_rounded
                  : Icons.check_circle_rounded,
              color: hasFailure
                  ? const Color(0xFFF9AB00)
                  : const Color(0xFF188038),
              title: hasFailure ? '部分图片转换失败' : '转换完成',
              message: formatImageWebpSummary(result),
            ),
            if (result.files.isNotEmpty) ...[
              const SizedBox(height: 16),
              for (final file in result.files.take(50))
                _WebpFileRow(file: file),
              if (result.files.length > 50)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '仅显示前 50 条，共 ${result.files.length} 条。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF5F6368),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WebpFileRow extends StatelessWidget {
  const _WebpFileRow({required this.file});

  final ImageWebpFileResult file;

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusColor) = switch (file.status) {
      ImageWebpFileStatus.converted => ('已转换', const Color(0xFF188038)),
      ImageWebpFileStatus.skippedLarger => ('已跳过', const Color(0xFFF9AB00)),
      ImageWebpFileStatus.skippedExisting => ('已存在', const Color(0xFF5F6368)),
      ImageWebpFileStatus.failed => ('失败', const Color(0xFFD93025)),
    };
    final detail = file.converted
        ? '${formatBytes(file.originalBytes)} → ${formatBytes(file.outputBytes)}'
              ' · 节省 ${_savedPercent(file)}'
        : (file.message ?? '');

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFF1F3F4))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  path.basename(file.inputPath),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF5F6368),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                color: statusColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _savedPercent(ImageWebpFileResult file) {
    if (file.originalBytes <= 0) return '0.0%';
    final ratio = file.savedBytes / file.originalBytes * 100;
    return '${ratio.toStringAsFixed(1)}%';
  }
}
