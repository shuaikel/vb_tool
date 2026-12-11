part of '../main.dart';

class FirebaseDsymUploadPage extends StatefulWidget {
  const FirebaseDsymUploadPage({super.key, FirebaseDsymUploadService? service})
    : service = service ?? const FirebaseDsymUploadService();

  final FirebaseDsymUploadService service;

  @override
  State<FirebaseDsymUploadPage> createState() => _FirebaseDsymUploadPageState();
}

class _FirebaseDsymUploadPageState extends State<FirebaseDsymUploadPage> {
  late final FirebaseDsymUploadService _service = widget.service;
  final _uploadSymbolsController = TextEditingController();
  final _googleServiceInfoController = TextEditingController();
  final _appIdController = TextEditingController();
  final _dsymController = TextEditingController();

  FirebaseDsymPlatform _platform = FirebaseDsymPlatform.ios;
  bool _debug = false;
  bool _isUploading = false;
  FirebaseDsymUploadResult? _result;
  String? _error;
  FirebaseDsymUploadStage? _uploadStage;
  DateTime? _uploadStartedAt;
  Duration _uploadElapsed = Duration.zero;
  Timer? _uploadTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoDetectUploadSymbols(silent: true);
    });
  }

  @override
  void dispose() {
    _uploadTimer?.cancel();
    _uploadSymbolsController.dispose();
    _googleServiceInfoController.dispose();
    _appIdController.dispose();
    _dsymController.dispose();
    super.dispose();
  }

  Future<void> _chooseUploadSymbols() async {
    await _choosePath(
      script: firebaseUploadSymbolsPickerScript(),
      controller: _uploadSymbolsController,
    );
  }

  Future<void> _chooseGoogleServiceInfo() async {
    final selectedPath = await _choosePath(
      script: googleServiceInfoPickerScript(),
      controller: _googleServiceInfoController,
    );
    if (selectedPath != null) {
      await _autoDetectUploadSymbols(silent: true);
    }
  }

  Future<void> _chooseDsymFolder() async {
    await _choosePath(
      script: folderPickerScript('选择 .dSYM 符号表目录'),
      controller: _dsymController,
    );
  }

  Future<void> _chooseDsymZip() async {
    await _choosePath(
      script: firebaseDsymZipPickerScript(),
      controller: _dsymController,
    );
  }

  Future<String?> _choosePath({
    required String script,
    required TextEditingController controller,
  }) async {
    if (_isUploading) return null;
    try {
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode != 0) return null;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return null;
      setState(() {
        controller.text = selectedPath;
        _error = null;
      });
      return selectedPath;
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
      return null;
    }
  }

  Future<void> _autoDetectUploadSymbols({bool silent = false}) async {
    if (_isUploading) return;
    try {
      final resolvedPath = await _service.resolveUploadSymbolsPath(
        _buildConfig(),
      );
      if (!mounted || resolvedPath == _uploadSymbolsController.text.trim()) {
        return;
      }
      setState(() {
        _uploadSymbolsController.text = resolvedPath;
        _error = null;
      });
      if (!silent) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已自动找到 upload-symbols')));
      }
    } on Object catch (error) {
      if (!silent && mounted) {
        setState(() => _error = error.toString());
      }
    }
  }

  FirebaseDsymUploadConfig _buildConfig() {
    return FirebaseDsymUploadConfig(
      uploadSymbolsPath: _uploadSymbolsController.text,
      googleServiceInfoPath: _googleServiceInfoController.text,
      appId: _appIdController.text,
      platform: _platform,
      dsymPath: _dsymController.text,
      debug: _debug,
    );
  }

  Future<void> _upload() async {
    if (_isUploading) return;
    setState(() {
      _isUploading = true;
      _result = null;
      _error = null;
      _uploadStage = FirebaseDsymUploadStage.preparing;
      _uploadStartedAt = DateTime.now();
      _uploadElapsed = Duration.zero;
    });
    _uploadTimer?.cancel();
    _uploadTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _uploadStartedAt == null) return;
      setState(
        () => _uploadElapsed = DateTime.now().difference(_uploadStartedAt!),
      );
    });

    try {
      final result = await _service.upload(
        _buildConfig(),
        onProgress: (stage) {
          if (mounted) setState(() => _uploadStage = stage);
        },
      );
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Firebase dSYM 上传完成')));
    } on FirebaseDsymUploadException catch (error) {
      if (!mounted) return;
      setState(() {
        _result = error.result;
        _error = error.message;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      _uploadTimer?.cancel();
      _uploadTimer = null;
      if (mounted) {
        setState(() {
          if (_uploadStartedAt != null) {
            _uploadElapsed = DateTime.now().difference(_uploadStartedAt!);
          }
          _isUploading = false;
        });
      }
    }
  }

  Future<void> _copyRequestParameters() async {
    await Clipboard.setData(
      ClipboardData(
        text: formatFirebaseDsymUploadRequestParameters(_buildConfig()),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('请求参数已复制')));
  }

  Future<void> _copyResult() async {
    final result = _result;
    if (result == null) return;
    await Clipboard.setData(
      ClipboardData(text: formatFirebaseDsymUploadSummary(result)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('上传日志已复制')));
  }

  Future<void> _revealDsym() async {
    final pathText = _dsymController.text.trim();
    if (pathText.isEmpty) return;
    try {
      final result = await Process.run('open', ['-R', _expandHome(pathText)]);
      if (result.exitCode != 0) {
        throw ProcessException(
          'open',
          ['-R', pathText],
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
        title: const Text('Firebase dSYM 上传'),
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
                  _SectionCard(
                    title: 'Firebase 配置',
                    icon: Icons.local_fire_department_rounded,
                    child: _buildFirebaseConfig(),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '符号表',
                    icon: Icons.folder_zip_rounded,
                    child: _buildDsymSection(),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '请求参数',
                    icon: Icons.terminal_rounded,
                    trailing: MacButton(
                      onPressed: _copyRequestParameters,
                      icon: Icons.copy_rounded,
                      label: '复制',
                    ),
                    child: _RequestPreview(config: _buildConfig()),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isUploading ? null : _upload,
                        icon: _isUploading
                            ? Icons.hourglass_top_rounded
                            : Icons.cloud_upload_rounded,
                        label: _isUploading ? '上传中' : '上传 dSYM',
                        filled: true,
                      ),
                      if (_dsymController.text.trim().isNotEmpty)
                        MacButton(
                          onPressed: _revealDsym,
                          icon: Icons.folder_rounded,
                          label: '在 Finder 中显示',
                        ),
                      if (_result != null)
                        MacButton(
                          onPressed: _copyResult,
                          icon: Icons.copy_all_rounded,
                          label: '复制日志',
                        ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    if (_result == null)
                      _StatusPanel(
                        icon: Icons.error_rounded,
                        color: const Color(0xFFD93025),
                        title: '上传失败',
                        message: _error!,
                      ),
                  ],
                  if (_isUploading) ...[
                    const SizedBox(height: 16),
                    _buildProgressSection(),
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

  Widget _buildFirebaseConfig() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MultiActionPathField(
          controller: _uploadSymbolsController,
          label: 'upload-symbols',
          icon: Icons.integration_instructions_rounded,
          placeholder: '/path/to/Pods/FirebaseCrashlytics/upload-symbols',
          enabled: !_isUploading,
          actions: [
            MacButton(
              onPressed: _isUploading ? null : _chooseUploadSymbols,
              icon: Icons.folder_open_rounded,
              label: '选择脚本',
            ),
            MacButton(
              onPressed: _isUploading ? null : () => _autoDetectUploadSymbols(),
              icon: Icons.search_rounded,
              label: '自动查找',
            ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final fields = [
              _MultiActionPathField(
                controller: _googleServiceInfoController,
                label: 'GoogleService-Info.plist',
                icon: Icons.description_rounded,
                placeholder: '/path/to/GoogleService-Info.plist',
                enabled: !_isUploading,
                actions: [
                  MacButton(
                    onPressed: _isUploading ? null : _chooseGoogleServiceInfo,
                    icon: Icons.folder_open_rounded,
                    label: '选择 plist',
                  ),
                ],
              ),
              MacFieldBlock(
                label: 'Firebase App ID',
                icon: Icons.tag_rounded,
                helper: Text(
                  '填写后优先使用 -ai；可从 Firebase 控制台或 firebase_options.dart 的 appId 获取。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF5F6368),
                  ),
                ),
                child: MacTextField(
                  controller: _appIdController,
                  enabled: !_isUploading,
                  placeholder: '1:1234567890:ios:321abc456def7890',
                  keyOverride: const Key('firebase_dsym_app_id'),
                ),
              ),
            ];
            if (constraints.maxWidth < 720) {
              return Column(
                children: [
                  fields.first,
                  const SizedBox(height: 14),
                  fields.last,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: fields.first),
                const SizedBox(width: 14),
                Expanded(child: fields.last),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final fields = [
              MacFieldBlock(
                label: '平台',
                icon: Icons.devices_rounded,
                child: MacPopupField<FirebaseDsymPlatform>(
                  enabled: !_isUploading,
                  value: _platform,
                  items: const [
                    MacPopupItem(FirebaseDsymPlatform.ios, 'iOS'),
                    MacPopupItem(
                      FirebaseDsymPlatform.macos,
                      'macOS / Catalyst',
                    ),
                    MacPopupItem(FirebaseDsymPlatform.tvos, 'tvOS'),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _platform = value);
                  },
                ),
              ),
              MacFieldBlock(
                label: '日志',
                icon: Icons.bug_report_rounded,
                child: CupertinoSwitch(
                  value: _debug,
                  onChanged: _isUploading
                      ? null
                      : (value) => setState(() => _debug = value),
                ),
              ),
            ];
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  fields.first,
                  const SizedBox(height: 14),
                  fields.last,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: fields.first),
                const SizedBox(width: 14),
                Expanded(child: fields.last),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildDsymSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MultiActionPathField(
          controller: _dsymController,
          label: 'dSYM 路径',
          icon: Icons.archive_rounded,
          placeholder: '/path/to/App.framework.dSYM 或 /path/to/dSYMs.zip',
          enabled: !_isUploading,
          actions: [
            MacButton(
              onPressed: _isUploading ? null : _chooseDsymFolder,
              icon: Icons.folder_open_rounded,
              label: '选择 .dSYM',
            ),
            MacButton(
              onPressed: _isUploading ? null : _chooseDsymZip,
              icon: Icons.folder_zip_rounded,
              label: '选择 zip',
            ),
          ],
        ),
        const SizedBox(height: 12),
        const _InlineInfo(
          icon: Icons.info_outline_rounded,
          color: Color(0xFF1A73E8),
          text: '支持 Xcode Organizer 导出的 dSYMs 目录或已压缩的 dSYM zip。',
        ),
      ],
    );
  }

  Widget _buildResultSection(FirebaseDsymUploadResult result) {
    final color = result.succeeded
        ? const Color(0xFF188038)
        : const Color(0xFFD93025);
    final detail = _resultDetail(result);
    return _SectionCard(
      title: result.succeeded ? '上传成功' : '上传失败',
      icon: result.succeeded ? Icons.check_circle_rounded : Icons.error_rounded,
      trailing: MacButton(
        onPressed: _copyResult,
        icon: Icons.copy_rounded,
        label: '复制',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ResultBadge(
                icon: result.succeeded
                    ? Icons.check_rounded
                    : Icons.close_rounded,
                label: result.succeeded ? '上传成功' : '上传失败',
                color: color,
              ),
              _ResultBadge(
                icon: Icons.terminal_rounded,
                label: '退出码 ${result.exitCode}',
                color: const Color(0xFF5F6368),
              ),
              Text(
                _formatFirebaseDsymCompletedAt(result.completedAt),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
              ),
            ],
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 12),
            SelectableText(
              detail,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: result.succeeded ? const Color(0xFF3C4043) : color,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: !result.succeeded,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              title: const Text('详细日志'),
              leading: const Icon(Icons.article_outlined, size: 20),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFD),
                    border: Border.all(color: const Color(0xFFE1E6ED)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    formatFirebaseDsymUploadSummary(result),
                    style: const TextStyle(
                      fontFamily: 'Menlo',
                      fontSize: 12,
                      height: 1.45,
                      color: Color(0xFF202124),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressSection() {
    final stage = _uploadStage ?? FirebaseDsymUploadStage.preparing;
    final (title, message) = switch (stage) {
      FirebaseDsymUploadStage.preparing => (
        '正在准备上传工具',
        '正在查找或准备 upload-symbols',
      ),
      FirebaseDsymUploadStage.validating => (
        '正在校验配置',
        '正在检查 Firebase 配置和 dSYM 文件',
      ),
      FirebaseDsymUploadStage.uploading => (
        '正在上传符号表',
        '已提交给 Firebase Crashlytics',
      ),
    };
    return _SectionCard(
      title: title,
      icon: Icons.cloud_upload_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LinearProgressIndicator(minHeight: 4),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF3C4043),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '已耗时 ${_formatFirebaseDsymElapsed(_uploadElapsed)}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _resultDetail(FirebaseDsymUploadResult result) {
    if (result.succeeded) return '符号表已成功提交到 Firebase Crashlytics。';
    final stderr = result.stderr
        .split('\n')
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    return stderr.isNotEmpty ? stderr : (_error ?? 'Firebase dSYM 上传失败。');
  }
}

class _ResultBadge extends StatelessWidget {
  const _ResultBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatFirebaseDsymElapsed(Duration elapsed) {
  final minutes = elapsed.inMinutes;
  final seconds = elapsed.inSeconds.remainder(60);
  return minutes == 0
      ? '${seconds.toString().padLeft(2, '0')} 秒'
      : '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}

String _formatFirebaseDsymCompletedAt(DateTime value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '完成于 ${twoDigits(value.hour)}:${twoDigits(value.minute)}:${twoDigits(value.second)}';
}

class _RequestPreview extends StatelessWidget {
  const _RequestPreview({required this.config});

  final FirebaseDsymUploadConfig config;

  @override
  Widget build(BuildContext context) {
    String text;
    try {
      text = formatFirebaseDsymUploadRequestParameters(config);
    } on Object catch (error) {
      text = '参数待补全: $error';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        border: Border.all(color: const Color(0xFFE1E6ED)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'Menlo',
          fontSize: 12,
          height: 1.45,
          color: Color(0xFF202124),
        ),
      ),
    );
  }
}

class _MultiActionPathField extends StatelessWidget {
  const _MultiActionPathField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.placeholder,
    required this.enabled,
    required this.actions,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String placeholder;
  final bool enabled;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return MacFieldBlock(
      label: label,
      icon: icon,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final field = MacTextField(
            controller: controller,
            enabled: enabled,
            placeholder: placeholder,
          );
          if (constraints.maxWidth < 620) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                const SizedBox(height: 10),
                Wrap(spacing: 10, runSpacing: 10, children: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 10),
              ...actions.expand((action) => [action, const SizedBox(width: 8)]),
            ]..removeLast(),
          );
        },
      ),
    );
  }
}
