part of '../main.dart';

class VideoBlurOverlayPage extends StatefulWidget {
  const VideoBlurOverlayPage({super.key});

  @override
  State<VideoBlurOverlayPage> createState() => _VideoBlurOverlayPageState();
}

class _VideoBlurOverlayPageState extends State<VideoBlurOverlayPage> {
  final _service = VideoBlurOverlayService();
  final _inputPathController = TextEditingController();
  final _outputPathController = TextEditingController(
    text: defaultVideoOutputPath(),
  );
  final _blurSigmaController = TextEditingController(text: '5.0');
  final _overlayColorController = TextEditingController(text: 'red@0.3');
  final _overlayPositionController = TextEditingController(text: 'center');
  final _overlaySizeController = TextEditingController(text: 'iw/2:ih/2');
  final _blendModeController = TextEditingController(text: 'overlay');
  final _blendOpacityController = TextEditingController();
  final _vcodecController = TextEditingController(text: 'libx264');
  final _crfController = TextEditingController(text: '18');
  final _presetController = TextEditingController(text: 'medium');
  final _bitrateController = TextEditingController();
  final _pixFmtController = TextEditingController(text: 'yuv420p');
  final _audioBitrateController = TextEditingController(text: '192k');

  VideoEffectMode _mode = VideoEffectMode.blur;
  VideoOverlayMethod _overlayMethod = VideoOverlayMethod.overlay;
  VideoAudioCodec _audioCodec = VideoAudioCodec.copy;
  bool _faststart = false;
  bool _isProcessing = false;
  VideoProcessResult? _result;
  String? _error;

  @override
  void dispose() {
    _inputPathController.dispose();
    _outputPathController.dispose();
    _blurSigmaController.dispose();
    _overlayColorController.dispose();
    _overlayPositionController.dispose();
    _overlaySizeController.dispose();
    _blendModeController.dispose();
    _blendOpacityController.dispose();
    _vcodecController.dispose();
    _crfController.dispose();
    _presetController.dispose();
    _bitrateController.dispose();
    _pixFmtController.dispose();
    _audioBitrateController.dispose();
    super.dispose();
  }

  Future<void> _chooseInputVideo() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        videoFilePickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final path = result.stdout.toString().trim();
      if (path.isEmpty) return;
      setState(() {
        _inputPathController.text = path;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseOutputVideo() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        videoOutputPickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final path = result.stdout.toString().trim();
      if (path.isEmpty) return;
      setState(() {
        _outputPathController.text = path;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _processVideo() async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
      _result = null;
      _error = null;
    });

    try {
      final result = await _service.process(_buildConfig());
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('视频处理完成')));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  VideoProcessConfig _buildConfig() {
    final blurSigma = double.tryParse(_blurSigmaController.text.trim());
    if (blurSigma == null || blurSigma < 0) {
      throw const FormatException('模糊强度必须是大于等于 0 的数字');
    }

    final crf = int.tryParse(_crfController.text.trim());
    if (crf == null || crf < 0 || crf > 51) {
      throw const FormatException('CRF 必须是 0 到 51 之间的整数');
    }

    final blendOpacityText = _blendOpacityController.text.trim();
    final blendOpacity = blendOpacityText.isEmpty
        ? null
        : double.tryParse(blendOpacityText);
    if (blendOpacityText.isNotEmpty &&
        (blendOpacity == null || blendOpacity < 0 || blendOpacity > 1)) {
      throw const FormatException('混合不透明度必须是 0 到 1 之间的数字');
    }

    return VideoProcessConfig(
      inputPath: _inputPathController.text,
      outputPath: _outputPathController.text,
      mode: _mode,
      blurSigma: blurSigma,
      overlayColor: _overlayColorController.text,
      overlayPosition: _overlayPositionController.text,
      overlaySize: _overlaySizeController.text,
      overlayMethod: _overlayMethod,
      blendMode: _blendModeController.text.trim().isEmpty
          ? 'overlay'
          : _blendModeController.text.trim(),
      blendOpacity: blendOpacity,
      vcodec: _vcodecController.text.trim().isEmpty
          ? 'libx264'
          : _vcodecController.text.trim(),
      crf: crf,
      preset: _presetController.text,
      pixFmt: _pixFmtController.text,
      bitrate: _bitrateController.text,
      faststart: _faststart,
      acodec: _audioCodec,
      audioBitrate: _audioBitrateController.text,
    );
  }

  Future<void> _revealOutputFile() async {
    final result = _result;
    if (result == null) return;
    await Process.run('open', ['-R', result.outputPath]);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('视频模糊叠加'),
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
                  _SectionCard(title: '视频文件', child: _buildFileSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '效果参数', child: _buildEffectSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '编码参数', child: _buildEncodingSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      MacButton(
                        onPressed: _isProcessing ? null : _processVideo,
                        icon: _isProcessing
                            ? Icons.hourglass_top_rounded
                            : Icons.play_arrow_rounded,
                        label: _isProcessing ? '处理中' : '开始处理',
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
                      title: '处理失败',
                      message: _error!,
                    ),
                  if (_result != null)
                    _StatusPanel(
                      icon: Icons.check_circle_rounded,
                      color: const Color(0xFF188038),
                      title: '处理完成',
                      message:
                          '${_result!.outputPath}\n\n${_result!.command.join(' ')}',
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFileSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PathRow(
          controller: _inputPathController,
          label: '输入视频',
          icon: Icons.movie_creation_rounded,
          buttonLabel: '选择视频',
          enabled: !_isProcessing,
          onPressed: _chooseInputVideo,
        ),
        const SizedBox(height: 14),
        _PathRow(
          controller: _outputPathController,
          label: '输出路径',
          icon: Icons.save_alt_rounded,
          buttonLabel: '选择输出',
          enabled: !_isProcessing,
          onPressed: _chooseOutputVideo,
        ),
      ],
    );
  }

  Widget _buildEffectSection() {
    final includeOverlay = _mode != VideoEffectMode.blur;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: CupertinoSlidingSegmentedControl<VideoEffectMode>(
              groupValue: _mode,
              children: {
                for (final mode in VideoEffectMode.values)
                  mode: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(videoEffectModeLabel(mode)),
                  ),
              },
              onValueChanged: (value) {
                if (_isProcessing || value == null) return;
                setState(() {
                  _mode = value;
                  _result = null;
                  _error = null;
                });
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: '模糊强度 sigma',
              icon: Icons.blur_on_rounded,
              child: MacTextField(
                controller: _blurSigmaController,
                enabled: !_isProcessing && _mode != VideoEffectMode.overlay,
                placeholder: '5.0',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ),
            if (includeOverlay)
              MacFieldBlock(
                label: '叠加方式',
                icon: Icons.layers_rounded,
                child: MacPopupField<VideoOverlayMethod>(
                  enabled: !_isProcessing,
                  value: _overlayMethod,
                  items: [
                    for (final method in VideoOverlayMethod.values)
                      MacPopupItem(method, videoOverlayMethodLabel(method)),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _overlayMethod = value);
                  },
                ),
              ),
            if (includeOverlay)
              MacFieldBlock(
                label: '颜色',
                icon: Icons.palette_rounded,
                child: MacTextField(
                  controller: _overlayColorController,
                  enabled: !_isProcessing,
                  placeholder: 'red@0.3 / #80FF0000 / #FF0000',
                ),
              ),
          ],
        ),
        if (includeOverlay) ...[
          const SizedBox(height: 14),
          _ResponsiveFields(
            children: [
              MacFieldBlock(
                label: '位置',
                icon: Icons.control_camera_rounded,
                child: MacTextField(
                  controller: _overlayPositionController,
                  enabled:
                      !_isProcessing &&
                      _overlayMethod == VideoOverlayMethod.overlay,
                  placeholder: 'center / top / x:y',
                ),
              ),
              MacFieldBlock(
                label: '尺寸',
                icon: Icons.aspect_ratio_rounded,
                child: MacTextField(
                  controller: _overlaySizeController,
                  enabled:
                      !_isProcessing &&
                      _overlayMethod == VideoOverlayMethod.overlay,
                  placeholder: 'iw/2:ih/2',
                ),
              ),
              MacFieldBlock(
                label: 'blend mode',
                icon: Icons.opacity_rounded,
                child: MacTextField(
                  controller: _blendModeController,
                  enabled:
                      !_isProcessing &&
                      _overlayMethod == VideoOverlayMethod.blend,
                  placeholder: 'overlay / multiply / screen',
                ),
              ),
              MacFieldBlock(
                label: 'blend opacity',
                icon: Icons.tune_rounded,
                child: MacTextField(
                  controller: _blendOpacityController,
                  enabled:
                      !_isProcessing &&
                      _overlayMethod == VideoOverlayMethod.blend,
                  placeholder: '留空使用颜色 alpha',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildEncodingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: '视频编码器',
              icon: Icons.memory_rounded,
              child: MacTextField(
                controller: _vcodecController,
                enabled: !_isProcessing,
                placeholder: 'libx264',
              ),
            ),
            MacFieldBlock(
              label: 'CRF',
              icon: Icons.high_quality_rounded,
              child: MacTextField(
                controller: _crfController,
                enabled:
                    !_isProcessing && _bitrateController.text.trim().isEmpty,
                placeholder: '18',
                keyboardType: TextInputType.number,
              ),
            ),
            MacFieldBlock(
              label: 'preset',
              icon: Icons.speed_rounded,
              child: MacTextField(
                controller: _presetController,
                enabled:
                    !_isProcessing && _bitrateController.text.trim().isEmpty,
                placeholder: 'medium',
              ),
            ),
            MacFieldBlock(
              label: '视频码率',
              icon: Icons.bar_chart_rounded,
              child: MacTextField(
                controller: _bitrateController,
                enabled: !_isProcessing,
                placeholder: '留空使用 CRF，例如 2500k',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: '像素格式',
              icon: Icons.grid_on_rounded,
              child: MacTextField(
                controller: _pixFmtController,
                enabled: !_isProcessing,
                placeholder: 'yuv420p',
              ),
            ),
            MacFieldBlock(
              label: '音频编码',
              icon: Icons.audiotrack_rounded,
              child: MacPopupField<VideoAudioCodec>(
                enabled: !_isProcessing,
                value: _audioCodec,
                items: [
                  for (final codec in VideoAudioCodec.values)
                    MacPopupItem(codec, videoAudioCodecValue(codec)),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _audioCodec = value);
                },
              ),
            ),
            MacFieldBlock(
              label: '音频码率',
              icon: Icons.graphic_eq_rounded,
              child: MacTextField(
                controller: _audioBitrateController,
                enabled: !_isProcessing && _audioCodec != VideoAudioCodec.copy,
                placeholder: '192k',
              ),
            ),
            MacFieldBlock(
              label: 'MP4 faststart',
              icon: Icons.rocket_launch_rounded,
              child: SizedBox(
                height: 38,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: CupertinoSwitch(
                    value: _faststart,
                    onChanged: _isProcessing
                        ? null
                        : (value) => setState(() => _faststart = value),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow({
    required this.controller,
    required this.label,
    required this.icon,
    required this.buttonLabel,
    required this.enabled,
    required this.onPressed,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String buttonLabel;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final field = TextField(
          controller: controller,
          enabled: enabled,
          decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        );
        final button = MacButton(
          onPressed: enabled ? onPressed : null,
          icon: Icons.folder_open_rounded,
          label: buttonLabel,
        );

        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [field, const SizedBox(height: 10), button],
          );
        }

        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 12),
            button,
          ],
        );
      },
    );
  }
}

class _ResponsiveFields extends StatelessWidget {
  const _ResponsiveFields({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 820 ? 2 : 1;
        final itemWidth = (constraints.maxWidth - (columns - 1) * 14) / columns;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}
