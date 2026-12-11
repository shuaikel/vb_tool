part of '../main.dart';

class GeminiImagePage extends StatefulWidget {
  const GeminiImagePage({super.key});

  @override
  State<GeminiImagePage> createState() => _GeminiImagePageState();
}

class _GeminiImagePageState extends State<GeminiImagePage> {
  final _promptController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _outputDirController = TextEditingController(
    text: _defaultDesktopPath(),
  );
  final _service = GeminiImageService();
  final List<String> _referenceImagePaths = [];

  GeminiImageMode _mode = GeminiImageMode.generate;
  String _aspectRatio = '1:1';
  bool _isGenerating = false;
  GeminiImageResult? _result;
  String? _error;

  @override
  void dispose() {
    _promptController.dispose();
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _outputDirController.dispose();
    super.dispose();
  }

  Future<void> _chooseReferenceImage() async {
    if (_isGenerating || _referenceImagePaths.length >= 14) return;
    try {
      final result = await Process.run('osascript', [
        '-e',
        geminiImagePickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        if (!_referenceImagePaths.contains(selectedPath)) {
          _referenceImagePaths.add(selectedPath);
        }
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  void _removeReferenceImage(String imagePath) {
    if (_isGenerating) return;
    setState(() => _referenceImagePaths.remove(imagePath));
  }

  Future<void> _generate({bool continuePreviousInteraction = false}) async {
    if (_isGenerating) return;
    if (_mode == GeminiImageMode.edit &&
        !continuePreviousInteraction &&
        _referenceImagePaths.isEmpty) {
      setState(() => _error = '原图编辑模式至少需要导入一张参考图片');
      return;
    }
    final previousInteractionId = continuePreviousInteraction
        ? _result?.interactionId.trim()
        : null;
    if (continuePreviousInteraction &&
        (previousInteractionId == null || previousInteractionId.isEmpty)) {
      setState(() => _error = '当前结果不包含 interaction ID，无法继续编辑');
      return;
    }

    setState(() {
      _isGenerating = true;
      _error = null;
    });
    try {
      final result = await _service.generate(
        prompt: _promptController.text,
        imagePaths: continuePreviousInteraction
            ? const []
            : _referenceImagePaths,
        apiKey: _apiKeyController.text,
        baseUrl: _baseUrlController.text,
        aspectRatio: _aspectRatio,
        outputDir: _outputDirController.text,
        previousInteractionId: previousInteractionId,
      );
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Gemini 图片已生成')));
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _revealInFinder() async {
    final file = _result?.file;
    if (file == null) return;
    try {
      final result = await Process.run('open', ['-R', file.path]);
      if (result.exitCode != 0) {
        throw ProcessException(
          'open',
          ['-R', file.path],
          result.stderr,
          result.exitCode,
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
        title: const Text('Gemini 图片生成'),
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
                  _SectionCard(title: '创作内容', child: _buildPromptSection()),
                  if (_mode == GeminiImageMode.edit) ...[
                    const SizedBox(height: 16),
                    _SectionCard(
                      title: '参考图片',
                      child: _buildReferenceSection(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Gemini 配置',
                    child: _buildConfigSection(),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(title: '输出参数', child: _buildOutputSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isGenerating ? null : _generate,
                        icon: _isGenerating
                            ? Icons.hourglass_top_rounded
                            : Icons.auto_awesome_rounded,
                        label: _isGenerating ? '生成中' : '生成图片',
                        filled: true,
                      ),
                      if (_result != null && _result!.interactionId.isNotEmpty)
                        MacButton(
                          onPressed: _isGenerating
                              ? null
                              : () => _generate(
                                  continuePreviousInteraction: true,
                                ),
                          icon: Icons.edit_rounded,
                          label: '继续编辑',
                        ),
                      if (_result != null)
                        MacButton(
                          onPressed: _revealInFinder,
                          icon: Icons.folder_rounded,
                          label: '在 Finder 中显示',
                        ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '生成失败',
                      message: _error!,
                    ),
                  ],
                  if (_result != null) ...[
                    const SizedBox(height: 16),
                    _buildResultSection(_result!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPromptSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 230,
          child: CupertinoSlidingSegmentedControl<GeminiImageMode>(
            groupValue: _mode,
            thumbColor: Colors.white,
            backgroundColor: const Color(0xFFE9EDF3),
            children: const {
              GeminiImageMode.generate: Padding(
                padding: EdgeInsets.symmetric(vertical: 7),
                child: Text('文生图'),
              ),
              GeminiImageMode.edit: Padding(
                padding: EdgeInsets.symmetric(vertical: 7),
                child: Text('原图编辑'),
              ),
            },
            onValueChanged: (value) {
              if (_isGenerating || value == null) return;
              setState(() {
                _mode = value;
                _error = null;
              });
            },
          ),
        ),
        const SizedBox(height: 16),
        MacFieldBlock(
          label: '提示词',
          icon: Icons.edit_note_rounded,
          helper: Text(
            _mode == GeminiImageMode.generate
                ? '描述需要生成的画面、构图、风格和文字内容。'
                : '描述需要添加、删除、替换或调整的内容；未说明部分尽量保持不变。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
          ),
          child: MacTextField(
            controller: _promptController,
            enabled: !_isGenerating,
            minLines: 6,
            maxLines: 10,
            placeholder: _mode == GeminiImageMode.generate
                ? '例如：生成一张极简风格的咖啡品牌海报，暖白背景，产品位于中央'
                : '例如：将背景替换为纯白色，保留主体轮廓和光影不变',
          ),
        ),
      ],
    );
  }

  Widget _buildReferenceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '已选择 ${_referenceImagePaths.length} / 14 张',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF3C4043),
                ),
              ),
            ),
            MacButton(
              onPressed: _isGenerating || _referenceImagePaths.length >= 14
                  ? null
                  : _chooseReferenceImage,
              icon: Icons.add_photo_alternate_rounded,
              label: '导入图片',
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_referenceImagePaths.isEmpty)
          const _InlineInfo(
            icon: Icons.image_outlined,
            color: Color(0xFF5F6368),
            text: '导入原图后可通过提示词进行添加、删除、替换和风格调整。',
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final imagePath in _referenceImagePaths)
                _GeminiReferenceImageTile(
                  path: imagePath,
                  enabled: !_isGenerating,
                  onRemove: () => _removeReferenceImage(imagePath),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildConfigSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final apiKeyField = MacFieldBlock(
          label: 'Gemini API Key',
          icon: Icons.key_rounded,
          child: MacTextField(
            controller: _apiKeyController,
            enabled: !_isGenerating,
            obscureText: true,
            placeholder: '留空则读取 GEMINI_API_KEY',
          ),
        );
        final baseUrlField = MacFieldBlock(
          label: 'Base URL',
          icon: Icons.public_rounded,
          child: MacTextField(
            controller: _baseUrlController,
            enabled: !_isGenerating,
            placeholder: '留空则使用 Google 官方 API；中转地址填根路径',
          ),
        );
        if (constraints.maxWidth < 680) {
          return Column(
            children: [apiKeyField, const SizedBox(height: 14), baseUrlField],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: apiKeyField),
            const SizedBox(width: 14),
            Expanded(child: baseUrlField),
          ],
        );
      },
    );
  }

  Widget _buildOutputSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final aspectRatioField = MacFieldBlock(
          label: '宽高比',
          icon: Icons.aspect_ratio_rounded,
          child: MacPopupField<String>(
            enabled: !_isGenerating,
            value: _aspectRatio,
            items: [
              for (final ratio in geminiImageAspectRatios)
                MacPopupItem(ratio, ratio),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _aspectRatio = value);
            },
          ),
        );
        final formatField = MacFieldBlock(
          label: '输出格式',
          icon: Icons.photo_rounded,
          helper: Text(
            '此模型仅支持 JPEG，固定输出 1K (1024px)',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
          ),
          child: const _InlineInfo(
            icon: Icons.image_rounded,
            color: Color(0xFF5F6368),
            text: 'JPEG',
          ),
        );
        final outputDirField = MacFieldBlock(
          label: '输出目录',
          icon: Icons.save_alt_rounded,
          child: MacTextField(
            controller: _outputDirController,
            enabled: !_isGenerating,
            placeholder: '~/Desktop',
          ),
        );
        if (constraints.maxWidth < 680) {
          return Column(
            children: [
              aspectRatioField,
              const SizedBox(height: 14),
              formatField,
              const SizedBox(height: 14),
              outputDirField,
            ],
          );
        }
        return Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: aspectRatioField),
                const SizedBox(width: 14),
                Expanded(child: formatField),
              ],
            ),
            const SizedBox(height: 14),
            outputDirField,
          ],
        );
      },
    );
  }

  Widget _buildResultSection(GeminiImageResult result) {
    return _SectionCard(
      title: '生成结果',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StatusPanel(
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF188038),
            title: '图片已保存',
            message: [
              '输出: ${result.file.path}',
              '大小: ${formatBytes(result.bytes)}',
              '格式: ${result.mimeType}',
              '耗时: ${result.processingTime.inMilliseconds} ms',
              if (result.interactionId.isNotEmpty)
                'Interaction ID: ${result.interactionId}',
              '',
              '请求参数:',
              result.requestParameters,
            ].join('\n'),
          ),
          const SizedBox(height: 14),
          _GeminiGeneratedImagePreview(file: result.file),
        ],
      ),
    );
  }
}

class _GeminiReferenceImageTile extends StatelessWidget {
  const _GeminiReferenceImageTile({
    required this.path,
    required this.enabled,
    required this.onRemove,
  });

  final String path;
  final bool enabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Container(
                color: const Color(0xFFF1F3F4),
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.broken_image_rounded,
                    color: Color(0xFF5F6368),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  path.split('/').last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Tooltip(
                message: '移除图片',
                child: IconButton(
                  onPressed: enabled ? onRemove : null,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GeminiGeneratedImagePreview extends StatelessWidget {
  const _GeminiGeneratedImagePreview({required this.file});

  final File file;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 620),
        color: const Color(0xFFF1F3F4),
        alignment: Alignment.center,
        child: Image.file(
          file,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text('无法预览生成图片：$error'),
          ),
        ),
      ),
    );
  }
}
