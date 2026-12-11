part of '../main.dart';

class IpaResignPage extends StatefulWidget {
  const IpaResignPage({
    IpaResignService? service,
    this.autoLoadMetadata = true,
    super.key,
  }) : _service = service;

  final IpaResignService? _service;
  final bool autoLoadMetadata;

  @override
  State<IpaResignPage> createState() => _IpaResignPageState();
}

class _IpaResignPageState extends State<IpaResignPage> {
  final _ipaController = TextEditingController();
  final _outputController = TextEditingController(
    text: defaultIpaResignOutputDirectory(),
  );
  final _certificateDirectoryController = TextEditingController(
    text: defaultResignCertificateDirectory,
  );
  final _p12PasswordController = TextEditingController();
  final _identityController = TextEditingController(
    text: defaultResignSigningIdentity,
  );
  final _profileController = TextEditingController(
    text: defaultResignProfilePath,
  );
  final _bundleIdController = TextEditingController(
    text: defaultResignBundleIdentifier,
  );
  final _appNameController = TextEditingController();
  final _logController = ScrollController();
  late final IpaResignService _service;

  bool _isRunning = false;
  bool _isLoadingIdentities = false;
  bool _isScanningTargets = false;
  bool _isLoadingCertificates = false;
  List<CodeSigningIdentity> _identities = const [];
  List<IpaResignTargetInfo> _targets = const [];
  IpaResignCertificateBundle? _certificateBundle;
  final Set<String> _excludedTargetIds = {};
  final List<String> _logLines = [];
  IpaResignResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget._service ?? IpaResignService();
    _bundleIdController.addListener(_handleBundleIdChanged);
    if (widget.autoLoadMetadata) {
      _loadIdentities();
      _loadCertificateBundle();
    }
  }

  @override
  void dispose() {
    _ipaController.dispose();
    _outputController.dispose();
    _certificateDirectoryController.dispose();
    _p12PasswordController.dispose();
    _identityController.dispose();
    _profileController.dispose();
    _bundleIdController.removeListener(_handleBundleIdChanged);
    _bundleIdController.dispose();
    _appNameController.dispose();
    _logController.dispose();
    super.dispose();
  }

  void _handleBundleIdChanged() {
    if (!mounted || _targets.isEmpty) return;
    setState(() {});
  }

  Future<void> _chooseIpa() async {
    try {
      final result = await Process.run('osascript', ['-e', ipaPickerScript()]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        _ipaController.text = selectedPath;
        _error = null;
      });
      await _scanTargets();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseCertificateDirectory() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        folderPickerScript('选择重签证书目录'),
      ]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        _certificateDirectoryController.text = selectedPath;
        _error = null;
      });
      await _loadCertificateBundle();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseProfile() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        profilePickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        _profileController.text = selectedPath;
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseOutputDirectory() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        folderPickerScript('选择重签输出目录'),
      ]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        _outputController.text = selectedPath;
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _loadIdentities() async {
    if (_isLoadingIdentities) return;
    setState(() {
      _isLoadingIdentities = true;
      _error = null;
    });
    try {
      final identities = await _service.loadSigningIdentities();
      if (!mounted) return;
      setState(() {
        _identities = identities;
        // 只有一个身份时自动回填;若用户已手动输入其它身份则不覆盖。
        if (identities.length == 1 &&
            (_identityController.text.trim().isEmpty ||
                _identityController.text.trim() ==
                    defaultResignSigningIdentity)) {
          _identityController.text = identities.first.sha1;
        }
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoadingIdentities = false);
    }
  }

  Future<void> _loadCertificateBundle() async {
    if (_isLoadingCertificates) return;
    setState(() {
      _isLoadingCertificates = true;
      _error = null;
    });
    try {
      final bundle = await _service.loadCertificateBundle(
        _certificateDirectoryController.text,
      );
      if (!mounted) return;
      setState(() {
        _certificateBundle = bundle;
        if (_p12PasswordController.text.trim().isEmpty &&
            bundle.p12Password.isNotEmpty) {
          _p12PasswordController.text = bundle.p12Password;
        }
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoadingCertificates = false);
    }
  }

  Future<void> _scanTargets() async {
    if (_isScanningTargets) return;
    final ipaPath = _ipaController.text.trim();
    if (ipaPath.isEmpty) {
      setState(() => _error = '请先选择 IPA 文件');
      return;
    }
    setState(() {
      _isScanningTargets = true;
      _error = null;
    });
    try {
      final targets = await _service.inspectTargets(ipaPath);
      if (!mounted) return;
      setState(() {
        _targets = targets;
        _excludedTargetIds
          ..clear()
          ..addAll(
            targets
                .where((target) => target.canRemove)
                .map((target) => target.id),
          );
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isScanningTargets = false);
    }
  }

  void _appendLog(String line) {
    if (!mounted) return;
    setState(() {
      _logLines.add(line.isEmpty ? ' ' : line);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logController.hasClients) {
        _logController.jumpTo(_logController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _startResign() async {
    if (_isRunning) return;
    setState(() {
      _isRunning = true;
      _result = null;
      _error = null;
      _logLines.clear();
    });
    try {
      var excludedTargetIds = _excludedTargetIds.toList()..sort();
      if (_targets.isEmpty && _ipaController.text.trim().isNotEmpty) {
        final targets = await _service.inspectTargets(_ipaController.text);
        excludedTargetIds =
            targets
                .where((target) => target.canRemove)
                .map((target) => target.id)
                .toList()
              ..sort();
        if (mounted) {
          setState(() {
            _targets = targets;
            _excludedTargetIds
              ..clear()
              ..addAll(excludedTargetIds);
          });
        }
      }
      final service = widget._service ?? IpaResignService(onLog: _appendLog);
      final result = await service.resign(
        IpaResignConfig(
          ipaPath: _ipaController.text,
          outputDirectory: _outputController.text,
          signingIdentity: _identityController.text,
          profilePath: _profileController.text,
          newBundleId: _bundleIdController.text,
          newAppName: _appNameController.text,
          certificateDirectory: _certificateDirectoryController.text,
          p12Password: _p12PasswordController.text,
          excludedTargetIds: excludedTargetIds,
        ),
      );
      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('重签完成')));
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _revealOutput() async {
    final outputIpaPath = _result?.outputIpaPath;
    if (outputIpaPath == null) return;
    try {
      final result = await Process.run('open', ['-R', outputIpaPath]);
      if (result.exitCode != 0) {
        throw ProcessException(
          'open',
          ['-R', outputIpaPath],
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
        title: const Text('IPA 重签名'),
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
                  _SectionCard(title: '源 IPA', child: _buildIpaSection()),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Target 列表',
                    child: _buildTargetSection(),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(title: '签名配置', child: _buildSigningSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '输出', child: _buildOutputSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isRunning ? null : _startResign,
                        icon: _isRunning
                            ? Icons.hourglass_top_rounded
                            : Icons.verified_user_rounded,
                        label: _isRunning ? '重签中…' : '开始重签',
                        filled: true,
                      ),
                      if (_result != null)
                        MacButton(
                          onPressed: _revealOutput,
                          icon: Icons.ios_share_rounded,
                          label: '在 Finder 中显示产物',
                        ),
                    ],
                  ),
                  if (_logLines.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _SectionCard(title: '重签日志', child: _buildLogConsole()),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '重签失败',
                      message: _error!,
                    ),
                  ],
                  if (_result != null) ...[
                    const SizedBox(height: 16),
                    _StatusPanel(
                      icon: Icons.check_circle_rounded,
                      color: const Color(0xFF188038),
                      title: '重签完成',
                      message: formatIpaResignSummary(_result!),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIpaSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PathRow(
          controller: _ipaController,
          label: 'IPA 文件',
          icon: Icons.archive_rounded,
          buttonLabel: '选择 IPA',
          enabled: !_isRunning,
          onPressed: _chooseIpa,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: MacButton(
            onPressed: _isRunning || _isScanningTargets ? null : _scanTargets,
            icon: Icons.manage_search_rounded,
            label: _isScanningTargets ? '扫描中' : '扫描 Target',
          ),
        ),
      ],
    );
  }

  Widget _buildTargetSection() {
    final bodySmall = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368));

    if (_targets.isEmpty) {
      return Text(
        '选择 IPA 后点击“扫描 Target”。主 App 不可剔除；Extension、Watch、App Clip 可按需保留，保留时会从证书目录自动匹配对应 profile。',
        style: bodySmall,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final target in _targets) ...[
          _TargetSelectionRow(
            target: target,
            removeSelected: _excludedTargetIds.contains(target.id),
            profile: _profileForTarget(target),
            enabled: !_isRunning && target.canRemove,
            onChanged: (value) {
              if (!target.canRemove) return;
              setState(() {
                if (value) {
                  _excludedTargetIds.add(target.id);
                } else {
                  _excludedTargetIds.remove(target.id);
                }
              });
            },
          ),
          if (target != _targets.last) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildSigningSection() {
    final bodySmall = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368));

    final identityStatus = _identityStatusText();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PathRow(
          controller: _certificateDirectoryController,
          label: '证书目录',
          icon: Icons.folder_special_rounded,
          buttonLabel: '选择目录',
          enabled: !_isRunning,
          onPressed: _chooseCertificateDirectory,
        ),
        const SizedBox(height: 12),
        MacFieldBlock(
          label: 'P12 密码',
          icon: Icons.password_rounded,
          helper: Text(_certificateStatusText(), style: bodySmall),
          child: Row(
            children: [
              Expanded(
                child: MacTextField(
                  controller: _p12PasswordController,
                  enabled: !_isRunning,
                  placeholder: '从说明.txt 自动读取，可手动覆盖',
                  obscureText: true,
                ),
              ),
              const SizedBox(width: 10),
              MacButton(
                onPressed: _isRunning || _isLoadingCertificates
                    ? null
                    : _loadCertificateBundle,
                icon: Icons.refresh_rounded,
                label: _isLoadingCertificates ? '读取中' : '读取证书',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        MacFieldBlock(
          label: '签名身份(证书)',
          icon: Icons.verified_user_rounded,
          helper: Text(identityStatus, style: bodySmall),
          child: Row(
            children: [
              Expanded(
                child: MacTextField(
                  controller: _identityController,
                  enabled: !_isRunning,
                  placeholder: 'SHA-1 或证书常用名',
                ),
              ),
              const SizedBox(width: 10),
              MacButton(
                onPressed: _isRunning || _isLoadingIdentities
                    ? null
                    : _loadIdentities,
                icon: Icons.fingerprint_rounded,
                label: _isLoadingIdentities ? '读取中' : '从钥匙串选择',
              ),
            ],
          ),
        ),
        if (_identities.length > 1) ...[
          const SizedBox(height: 12),
          MacFieldBlock(
            label: '已安装身份',
            icon: Icons.key_rounded,
            child: MacPopupField<CodeSigningIdentity>(
              enabled: !_isRunning,
              value: _selectedIdentity(),
              items: [
                for (final identity in _identities)
                  MacPopupItem(identity, identity.label),
              ],
              onChanged: (identity) {
                if (identity == null) return;
                setState(() {
                  _identityController.text = identity.sha1;
                  _error = null;
                });
              },
            ),
          ),
        ],
        const SizedBox(height: 14),
        _PathRow(
          controller: _profileController,
          label: '主 profile 兜底',
          icon: Icons.badge_rounded,
          buttonLabel: '选择 profile',
          enabled: !_isRunning,
          onPressed: _chooseProfile,
        ),
        const SizedBox(height: 14),
        MacFieldBlock(
          label: '新 bundle id',
          icon: Icons.tag_rounded,
          helper: Text(
            '留空 = 沿用源包 bundle id。默认 davinci_dev profile 只匹配 '
            'com.davinci.camapp,签其它 bundle id 需改这里或换 profile。',
            style: bodySmall,
          ),
          child: MacTextField(
            controller: _bundleIdController,
            enabled: !_isRunning,
            placeholder: 'com.davinci.camapp',
          ),
        ),
        const SizedBox(height: 14),
        MacFieldBlock(
          label: '新 App 名称',
          icon: Icons.drive_file_rename_outline_rounded,
          helper: Text('可选。留空 = 保留源包名称;填写后会更新主 App 的显示名称。', style: bodySmall),
          child: MacTextField(
            controller: _appNameController,
            enabled: !_isRunning,
            placeholder: '留空不修改',
          ),
        ),
        const SizedBox(height: 10),
        const _InlineInfo(
          icon: Icons.info_rounded,
          color: Color(0xFF5F6368),
          text:
              '源 IPA 需为已砸壳(decrypted)的 Release 产物;勾选的非主 target 会剔除,'
              '未剔除的 target 会用证书目录中匹配 bundle id 的 profile 重签。',
        ),
      ],
    );
  }

  Widget _buildOutputSection() {
    return _PathRow(
      controller: _outputController,
      label: '输出目录',
      icon: Icons.drive_folder_upload_rounded,
      buttonLabel: '选择输出目录',
      enabled: !_isRunning,
      onPressed: _chooseOutputDirectory,
    );
  }

  Widget _buildLogConsole() {
    return Container(
      height: 260,
      decoration: BoxDecoration(
        color: const Color(0xFF0F151C),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(10),
      child: Scrollbar(
        controller: _logController,
        thumbVisibility: true,
        child: ListView.builder(
          controller: _logController,
          itemCount: _logLines.length,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Text(
              _logLines[index],
              style: const TextStyle(
                color: Color(0xFFC7D1DB),
                fontFamily: 'Menlo',
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _identityStatusText() {
    if (_isLoadingIdentities) return '正在读取钥匙串…';
    if (_identities.isEmpty) {
      return '钥匙串未找到可用代码签名身份,请手动输入 SHA-1 或证书常用名。';
    }
    if (_identities.length == 1) {
      final identity = _identities.first;
      return '已安装:${identity.commonName}(${identity.sha1})';
    }
    return '已安装 ${_identities.length} 个身份,可在下方切换。';
  }

  String _certificateStatusText() {
    if (_isLoadingCertificates) return '正在读取证书目录…';
    final bundle = _certificateBundle;
    if (bundle == null) return '未读取证书目录。';
    final p12Status = bundle.p12Path.isEmpty ? '未找到 p12' : '已找到 p12';
    return '$p12Status，已识别 ${bundle.profiles.length} 个 profile。';
  }

  IpaProvisioningProfileInfo? _profileForTarget(IpaResignTargetInfo target) {
    final bundle = _certificateBundle;
    if (bundle == null) return null;
    if (target.isMain) {
      return bundle.profileForBundleId(_effectiveMainBundleId());
    }
    return bundle.profileForRetainedTarget(
      targetBundleId: target.bundleId,
      originalMainBundleId: _originalMainBundleId(),
      effectiveMainBundleId: _effectiveMainBundleId(),
    );
  }

  String _originalMainBundleId() {
    for (final target in _targets) {
      if (target.isMain) return target.bundleId;
    }
    return '';
  }

  String _effectiveMainBundleId() {
    final newBundleId = _bundleIdController.text.trim();
    return newBundleId.isEmpty ? _originalMainBundleId() : newBundleId;
  }

  CodeSigningIdentity _selectedIdentity() {
    final current = _identityController.text.trim();
    return _identities.firstWhere(
      (identity) => identity.sha1 == current,
      orElse: () => _identities.first,
    );
  }
}

class _TargetSelectionRow extends StatelessWidget {
  const _TargetSelectionRow({
    required this.target,
    required this.removeSelected,
    required this.profile,
    required this.enabled,
    required this.onChanged,
  });

  final IpaResignTargetInfo target;
  final bool removeSelected;
  final IpaProvisioningProfileInfo? profile;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final isKept = target.isMain || !removeSelected;
    final statusColor = target.isMain || profile != null
        ? const Color(0xFF188038)
        : const Color(0xFFD93025);
    final statusText = target.isMain
        ? '主 App'
        : isKept
        ? (profile == null ? '缺少匹配 profile' : '使用 ${profile!.fileName}')
        : '将剔除';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        border: Border.all(color: const Color(0xFFE1E6ED)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: target.isMain
                  ? const Color(0xFFEAF2FE)
                  : const Color(0xFFF1F3F4),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              target.isMain ? Icons.apps_rounded : Icons.extension_rounded,
              size: 18,
              color: target.isMain
                  ? const Color(0xFF1A73E8)
                  : const Color(0xFF5F6368),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  target.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: const Color(0xFF202124),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  target.summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF5F6368),
                  ),
                ),
                const SizedBox(height: 8),
                _MetaChip(
                  icon: profile == null && !target.isMain && isKept
                      ? Icons.warning_rounded
                      : Icons.verified_rounded,
                  label: statusText,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            children: [
              CupertinoSwitch(
                value: removeSelected,
                onChanged: enabled ? onChanged : null,
              ),
              const SizedBox(height: 4),
              Text(
                target.isMain ? '保留' : '剔除',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: enabled ? const Color(0xFF3C4043) : statusColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
