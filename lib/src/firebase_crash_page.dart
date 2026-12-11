part of '../main.dart';

class FirebaseCrashPage extends StatefulWidget {
  FirebaseCrashPage({super.key, FirebaseCrashService? service})
    : service = service ?? FirebaseCrashService();

  final FirebaseCrashService service;

  @override
  State<FirebaseCrashPage> createState() => _FirebaseCrashPageState();
}

class _FirebaseCrashPageState extends State<FirebaseCrashPage> {
  late final FirebaseCrashService _service = widget.service;
  late final FirebaseCrashMcpBridge _bridge = FirebaseCrashMcpBridge(_service);

  final _projectIdController = TextEditingController();
  final _appIdController = TextEditingController();
  final _serviceAccountController = TextEditingController();
  final _reportNameController = TextEditingController();
  final _issueNameController = TextEditingController();
  final _issueIdController = TextEditingController();
  final _repositoryPathController = TextEditingController();
  final _pageSizeController = TextEditingController(text: '10');

  FirebaseServiceAccountCredential? _credential;
  FirebaseCrashMcpBridgeStatus? _bridgeStatus;
  List<FirebaseAppOption> _firebaseApps = const [];
  List<FirebaseCrashRecord> _crashRecords = const [];
  String _resultText = '';
  String? _error;
  bool _isBusy = false;
  bool _isLoadingApps = false;

  @override
  void initState() {
    super.initState();
    _loadCachedCredential();
  }

  @override
  void dispose() {
    _projectIdController.dispose();
    _appIdController.dispose();
    _serviceAccountController.dispose();
    _reportNameController.dispose();
    _issueNameController.dispose();
    _issueIdController.dispose();
    _repositoryPathController.dispose();
    _pageSizeController.dispose();
    unawaited(_bridge.stop());
    super.dispose();
  }

  Future<void> _loadCachedCredential() async {
    try {
      final credential = await _service.loadCachedCredential();
      if (!mounted || credential == null) return;
      setState(() {
        _credential = credential;
        _projectIdController.text = credential.projectId;
        _serviceAccountController.text = _cachedServiceAccountPath();
      });
      await _refreshIosApps(showResult: false);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseServiceAccount() async {
    if (_isBusy) return;
    try {
      final result = await Process.run('osascript', [
        '-e',
        firebaseServiceAccountPickerScript(),
      ]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty) return;
      await _runBusy(() async {
        final credential = await _service.importCredentialFile(selectedPath);
        setState(() {
          _credential = credential;
          _projectIdController.text = credential.projectId;
          _serviceAccountController.text = selectedPath;
          _resultText = 'SA JSON 已导入\n${credential.summary}';
          _crashRecords = const [];
        });
        await _refreshIosApps();
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _refreshIosApps({bool showResult = true}) async {
    if (_isLoadingApps) return;
    final projectId = _projectIdController.text.trim();
    if (projectId.isEmpty) return;

    setState(() {
      _isLoadingApps = true;
      _error = null;
    });
    try {
      final result = await _service.listIosApps(projectId: projectId);
      final selectedAppId = selectDefaultFirebaseAppId(
        result.items,
        currentAppId: _appIdController.text,
      );
      if (!mounted) return;
      setState(() {
        _firebaseApps = result.items;
        if (selectedAppId.isNotEmpty) {
          _appIdController.text = selectedAppId;
        }
        if (showResult) {
          _resultText = const JsonEncoder.withIndent('  ').convert({
            'iosApps': result.items.map((app) => app.raw).toList(),
            'selectedAppId': _appIdController.text.trim(),
          });
          _crashRecords = const [];
        }
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoadingApps = false);
    }
  }

  Future<void> _chooseRepository() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        folderPickerScript('选择代码仓库目录'),
      ]);
      if (result.exitCode != 0) return;
      final selectedPath = result.stdout.toString().trim();
      if (selectedPath.isEmpty || !mounted) return;
      setState(() {
        _repositoryPathController.text = selectedPath;
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _listReports() async {
    await _runBusy(() async {
      final result = await _service.listReports(
        projectId: _projectIdController.text,
        appId: _appIdController.text,
        pageSize: _pageSize,
      );
      setState(() {
        _resultText = const JsonEncoder.withIndent('  ').convert({
          'reports': result.items.map((report) => report.raw).toList(),
          'nextPageToken': result.nextPageToken,
        });
        _crashRecords = const [];
      });
    });
  }

  Future<void> _listCrashRecords() async {
    await _runBusy(() async {
      final result = await _service.listCrashRecords(
        projectId: _projectIdController.text,
        appId: _appIdController.text,
        pageSize: _pageSize,
        forceRefresh: true,
      );
      setState(() {
        _resultText = const JsonEncoder.withIndent('  ').convert({
          'crashRecords': result.items
              .map((record) => record.toJson())
              .toList(),
          if (result.items.isEmpty)
            'message':
                '没有从 topIssues report 里解析到 crash issue。请确认 App ID 对应的应用最近 90 天内有 Crashlytics 事件；raw.skippedReportNames 中的 topVariants 等报告需要指定 issue filter，自动扫描会跳过。',
          'raw': result.raw,
        });
        _crashRecords = result.items;
      });
    });
  }

  Future<void> _getIssue() async {
    await _runBusy(() async {
      final issue = await _service.getIssue(
        issueName: _issueNameController.text,
      );
      setState(() {
        if (_issueIdController.text.trim().isEmpty) {
          _issueIdController.text = issue.id;
        }
        _resultText = const JsonEncoder.withIndent('  ').convert(issue.raw);
        _crashRecords = const [];
      });
    });
  }

  Future<void> _getReport() async {
    await _runBusy(() async {
      final report = await _service.getReport(
        reportName: _reportNameController.text,
        pageSize: _pageSize,
      );
      setState(() {
        _resultText = const JsonEncoder.withIndent('  ').convert(report);
        _crashRecords = parseFirebaseCrashRecordsFromReport(report);
      });
    });
  }

  Future<void> _buildAgentContext() async {
    await _runBusy(() async {
      final contextText = await _service.buildBugfixContext(
        projectId: _projectIdController.text,
        appId: _appIdController.text,
        issueName: _issueNameController.text,
        issueId: _issueIdController.text,
        repositoryPath: _repositoryPathController.text,
        eventPageSize: _pageSize,
      );
      setState(() {
        _resultText = contextText;
        _crashRecords = const [];
      });
    });
  }

  Future<void> _startBridge() async {
    await _runBusy(() async {
      final status = await _bridge.start();
      setState(() {
        _bridgeStatus = status;
      });
    });
  }

  Future<void> _stopBridge() async {
    await _runBusy(() async {
      await _bridge.stop();
      setState(() {
        _bridgeStatus = null;
      });
    });
  }

  Future<void> _copyMcpConfig() async {
    final url = _bridgeStatus?.url;
    if (url == null) return;
    await Clipboard.setData(
      ClipboardData(text: formatFirebaseCrashMcpConfig(url)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('MCP 配置已复制')));
  }

  Future<void> _copyResult() async {
    if (_resultText.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _resultText));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('结果已复制')));
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  int get _pageSize {
    final value = int.tryParse(_pageSizeController.text.trim()) ?? 10;
    return value.clamp(1, 100);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final useSideOutput = MediaQuery.sizeOf(context).width >= 1180;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Firebase Crash'),
        backgroundColor: const Color(0xFFF8FAFD),
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Padding(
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
                    key: const Key('firebase_config_fixed_header'),
                    title: 'Firebase 配置',
                    icon: Icons.key_rounded,
                    child: _buildFirebaseConfig(),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _buildContentBody(useSideOutput: useSideOutput),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContentBody({required bool useSideOutput}) {
    final outputVisible = _resultText.isNotEmpty || _crashRecords.isNotEmpty;
    final leftColumn = SingleChildScrollView(
      key: const Key('firebase_crash_scroll_body'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionCard(
            title: 'Crash 查询',
            icon: Icons.bug_report_rounded,
            child: _buildCrashQuery(),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: 'Agent Bridge',
            icon: Icons.hub_rounded,
            child: _buildBridgeSection(),
          ),
          if (_error != null && !useSideOutput) ...[
            const SizedBox(height: 16),
            _buildErrorPanel(),
          ],
          if (outputVisible && !useSideOutput) ...[
            const SizedBox(height: 16),
            _buildOutputSection(),
          ],
        ],
      ),
    );

    if (!useSideOutput) return leftColumn;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 11, child: leftColumn),
        const SizedBox(width: 16),
        Expanded(
          flex: 13,
          child: SingleChildScrollView(
            key: const Key('firebase_crash_output_side_panel'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) _buildErrorPanel(),
                if (_error != null && outputVisible) const SizedBox(height: 16),
                if (outputVisible)
                  _buildOutputSection()
                else
                  _buildEmptyOutputSection(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorPanel() {
    return _StatusPanel(
      icon: Icons.error_rounded,
      color: const Color(0xFFD93025),
      title: '执行失败',
      message: _error!,
    );
  }

  Widget _buildEmptyOutputSection() {
    return _SectionCard(
      title: '输出',
      icon: Icons.article_rounded,
      child: Container(
        height: 180,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFD),
          border: Border.all(color: const Color(0xFFE1E6ED)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '拉取 Crash 记录后在这里查看摘要和原始 JSON',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF5F6368)),
        ),
      ),
    );
  }

  Widget _buildFirebaseConfig() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MacFieldBlock(
          label: 'Service Account JSON',
          icon: Icons.description_rounded,
          helper: Text(
            _credential?.summary ?? '未导入。需要 Firebase Crashlytics 读取权限。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final pathView = _SelectedTextFilePath(
                path: _serviceAccountController.text,
              );
              final action = MacButton(
                onPressed: _isBusy ? null : _chooseServiceAccount,
                icon: Icons.folder_open_rounded,
                label: '导入 SA JSON',
              );
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [pathView, const SizedBox(height: 10), action],
                );
              }
              return Row(
                children: [
                  Expanded(child: pathView),
                  const SizedBox(width: 10),
                  action,
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final fields = [
              MacFieldBlock(
                label: 'Project ID',
                icon: Icons.cloud_rounded,
                child: MacTextField(
                  controller: _projectIdController,
                  placeholder: 'firebase-project-id',
                  keyOverride: const Key('firebase_crash_project_id'),
                ),
              ),
              MacFieldBlock(
                label: 'App ID',
                icon: Icons.phone_iphone_rounded,
                child: _buildAppIdField(),
              ),
            ];
            if (constraints.maxWidth < 620) {
              return Column(
                children: [
                  fields.first,
                  const SizedBox(height: 12),
                  fields.last,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: fields.first),
                const SizedBox(width: 12),
                Expanded(child: fields.last),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildAppIdField() {
    if (_firebaseApps.isNotEmpty) {
      final selected =
          _firebaseApps.any((app) => app.appId == _appIdController.text.trim())
          ? _appIdController.text.trim()
          : _firebaseApps.first.appId;
      return Row(
        children: [
          Expanded(
            child: MacPopupField<String>(
              value: selected,
              items: _firebaseApps
                  .map((app) => MacPopupItem(app.appId, app.label))
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _appIdController.text = value);
              },
            ),
          ),
          const SizedBox(width: 10),
          MacButton(
            onPressed: _isBusy || _isLoadingApps
                ? null
                : () => _refreshIosApps(),
            icon: _isLoadingApps
                ? Icons.hourglass_top_rounded
                : Icons.refresh_rounded,
            label: _isLoadingApps ? '加载中' : '刷新',
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: MacTextField(
            controller: _appIdController,
            placeholder: '1:123456789:ios:abcdef',
            keyOverride: const Key('firebase_crash_app_id'),
          ),
        ),
        const SizedBox(width: 10),
        MacButton(
          onPressed: _isBusy || _isLoadingApps ? null : () => _refreshIosApps(),
          icon: _isLoadingApps
              ? Icons.hourglass_top_rounded
              : Icons.refresh_rounded,
          label: _isLoadingApps ? '加载中' : '补全',
        ),
      ],
    );
  }

  Widget _buildCrashQuery() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 620;
            final issueName = MacFieldBlock(
              label: 'Issue Name',
              icon: Icons.link_rounded,
              child: MacTextField(
                controller: _issueNameController,
                placeholder: 'projects/*/apps/*/issues/*',
              ),
            );
            final issueId = MacFieldBlock(
              label: 'Issue ID',
              icon: Icons.tag_rounded,
              child: MacTextField(
                controller: _issueIdController,
                placeholder: '可留空，拉取 Issue 后自动填充',
              ),
            );
            if (compact) {
              return Column(
                children: [issueName, const SizedBox(height: 12), issueId],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: issueName),
                const SizedBox(width: 12),
                Expanded(child: issueId),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        MacFieldBlock(
          label: 'Report Name',
          icon: Icons.summarize_rounded,
          child: MacTextField(
            controller: _reportNameController,
            placeholder: 'projects/*/apps/*/reports/*',
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final repo = MacFieldBlock(
              label: '代码仓库',
              icon: Icons.folder_rounded,
              child: Row(
                children: [
                  Expanded(
                    child: _SelectedTextFilePath(
                      path: _repositoryPathController.text,
                    ),
                  ),
                  const SizedBox(width: 10),
                  MacButton(
                    onPressed: _isBusy ? null : _chooseRepository,
                    icon: Icons.folder_open_rounded,
                    label: '选择',
                  ),
                ],
              ),
            );
            final pageSize = SizedBox(
              width: constraints.maxWidth < 620 ? double.infinity : 160,
              child: MacFieldBlock(
                label: '数量',
                icon: Icons.format_list_numbered_rounded,
                child: MacTextField(
                  controller: _pageSizeController,
                  placeholder: '10',
                  keyboardType: TextInputType.number,
                ),
              ),
            );
            if (constraints.maxWidth < 620) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [repo, const SizedBox(height: 12), pageSize],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: repo),
                const SizedBox(width: 12),
                pageSize,
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            MacButton(
              onPressed: _isBusy ? null : _listCrashRecords,
              icon: Icons.assignment_rounded,
              label: _isBusy ? '执行中' : '拉取 Crash 记录',
              filled: true,
            ),
            MacButton(
              onPressed: _isBusy ? null : _listReports,
              icon: Icons.view_list_rounded,
              label: '拉取报表列表',
            ),
            MacButton(
              onPressed: _isBusy ? null : _getIssue,
              icon: Icons.bug_report_rounded,
              label: '拉取 Issue',
            ),
            MacButton(
              onPressed: _isBusy ? null : _getReport,
              icon: Icons.summarize_rounded,
              label: '拉取 Report',
            ),
            MacButton(
              onPressed: _isBusy ? null : _buildAgentContext,
              icon: Icons.integration_instructions_rounded,
              label: '生成 Agent Context',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBridgeSection() {
    final url = _bridgeStatus?.url;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InlineInfo(
          icon: url == null
              ? Icons.power_settings_new_rounded
              : Icons.check_circle_rounded,
          color: url == null
              ? const Color(0xFF5F6368)
              : const Color(0xFF188038),
          text: url ?? 'Bridge 未启动，仅监听本机 127.0.0.1。',
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            MacButton(
              onPressed: _isBusy || url != null ? null : _startBridge,
              icon: Icons.play_arrow_rounded,
              label: '启动 MCP',
              filled: true,
            ),
            MacButton(
              onPressed: _isBusy || url == null ? null : _stopBridge,
              icon: Icons.stop_rounded,
              label: '停止 MCP',
            ),
            MacButton(
              onPressed: url == null ? null : _copyMcpConfig,
              icon: Icons.copy_rounded,
              label: '复制 MCP 配置',
            ),
          ],
        ),
        if (url != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFD),
              border: Border.all(color: const Color(0xFFE1E6ED)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              formatFirebaseCrashMcpConfig(url),
              style: const TextStyle(
                fontFamily: 'Menlo',
                fontSize: 12,
                height: 1.45,
                color: Color(0xFF202124),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOutputSection() {
    return _SectionCard(
      title: '输出',
      trailing: MacButton(
        onPressed: _copyResult,
        icon: Icons.copy_rounded,
        label: '复制',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_crashRecords.isNotEmpty) ...[
            FirebaseCrashRecordList(
              records: _crashRecords,
              onSelectIssue: (record) {
                setState(() {
                  _issueIdController.text = record.issueId;
                  if (record.issueName.isNotEmpty) {
                    _issueNameController.text = record.issueName;
                  }
                });
              },
              onOpenDetail: _openCrashDetail,
            ),
            if (_resultText.isNotEmpty) const SizedBox(height: 12),
          ],
          if (_resultText.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
              ),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                initiallyExpanded: _crashRecords.isEmpty,
                title: Text(
                  _crashRecords.isEmpty ? '原始输出' : '原始 JSON',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: const Color(0xFF202124),
                    fontWeight: FontWeight.w700,
                  ),
                ),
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
                      _resultText,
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

  void _openCrashDetail(FirebaseCrashRecord record) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FirebaseCrashDetailPage(
          record: record,
          service: _service,
          projectId: _projectIdController.text,
          appId: _appIdController.text,
          eventPageSize: _pageSize,
        ),
        settings: RouteSettings(
          name: 'Firebase Crash Detail ${record.issueId}',
        ),
      ),
    );
  }
}

class FirebaseCrashRecordList extends StatelessWidget {
  const FirebaseCrashRecordList({
    required this.records,
    required this.onSelectIssue,
    this.onOpenDetail,
    super.key,
  });

  final List<FirebaseCrashRecord> records;
  final ValueChanged<FirebaseCrashRecord> onSelectIssue;
  final ValueChanged<FirebaseCrashRecord>? onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final totalEvents = records.fold<int>(
      0,
      (sum, record) => sum + record.eventsCount,
    );
    final totalUsers = records.fold<int>(
      0,
      (sum, record) => sum + record.impactedUsersCount,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Crash 记录',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: const Color(0xFF202124),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                _MetaChip(
                  icon: Icons.bug_report_rounded,
                  label: '${records.length} 个 Issue',
                ),
                _MetaChip(
                  icon: Icons.flash_on_rounded,
                  label: '$totalEvents events',
                ),
                _MetaChip(
                  icon: Icons.person_rounded,
                  label: '$totalUsers users',
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final record in records) ...[
          FirebaseCrashRecordTile(
            record: record,
            onSelectIssue: () => onSelectIssue(record),
            onOpenDetail: () => _openDetail(context, record),
          ),
          if (record != records.last) const SizedBox(height: 10),
        ],
      ],
    );
  }

  void _openDetail(BuildContext context, FirebaseCrashRecord record) {
    final handler = onOpenDetail;
    if (handler != null) {
      handler(record);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FirebaseCrashDetailPage(record: record),
        settings: RouteSettings(
          name: 'Firebase Crash Detail ${record.issueId}',
        ),
      ),
    );
  }
}

class FirebaseCrashRecordTile extends StatelessWidget {
  const FirebaseCrashRecordTile({
    required this.record,
    required this.onSelectIssue,
    required this.onOpenDetail,
    super.key,
  });

  final FirebaseCrashRecord record;
  final VoidCallback onSelectIssue;
  final VoidCallback onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final accent = _recordAccent(record);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        border: Border.all(color: const Color(0xFFE1E6ED)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.report_problem_rounded,
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.title.isEmpty ? record.issueId : record.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: const Color(0xFF202124),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (record.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        record.subtitle,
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  MacButton(
                    onPressed: onOpenDetail,
                    icon: Icons.open_in_new_rounded,
                    label: '查看详情',
                  ),
                  MacButton(
                    onPressed: onSelectIssue,
                    icon: Icons.input_rounded,
                    label: '使用 Issue',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaChip(
                icon: Icons.flash_on_rounded,
                label: '${record.eventsCount} events',
              ),
              _MetaChip(
                icon: Icons.person_rounded,
                label: '${record.impactedUsersCount} users',
              ),
              _MetaChip(
                icon: Icons.query_stats_rounded,
                label: '${record.sessionsCount} sessions',
              ),
              if (record.errorType.isNotEmpty)
                _MetaChip(
                  icon: Icons.category_rounded,
                  label: record.errorType,
                ),
              if (record.state.isNotEmpty)
                _MetaChip(icon: Icons.flag_rounded, label: record.state),
              if (record.issueId.isNotEmpty)
                _MetaChip(icon: Icons.tag_rounded, label: record.issueId),
            ],
          ),
        ],
      ),
    );
  }

  Color _recordAccent(FirebaseCrashRecord record) {
    final errorType = record.errorType.toUpperCase();
    if (errorType.contains('FATAL')) return const Color(0xFFD93025);
    if (errorType.contains('ANR')) return const Color(0xFFF9AB00);
    return const Color(0xFF1A73E8);
  }
}

class FirebaseCrashDetailPage extends StatefulWidget {
  const FirebaseCrashDetailPage({
    required this.record,
    this.service,
    this.projectId = '',
    this.appId = '',
    this.eventPageSize = 10,
    super.key,
  });

  final FirebaseCrashRecord record;
  final FirebaseCrashDataSource? service;
  final String projectId;
  final String appId;
  final int eventPageSize;

  @override
  State<FirebaseCrashDetailPage> createState() =>
      _FirebaseCrashDetailPageState();
}

class _FirebaseCrashDetailPageState extends State<FirebaseCrashDetailPage> {
  List<FirebaseCrashEvent> _events = const [];
  String? _eventLoadError;
  bool _isLoadingEvents = false;

  FirebaseCrashRecord get record => widget.record;

  @override
  void initState() {
    super.initState();
    unawaited(_loadEvents());
  }

  Future<void> _loadEvents() async {
    final service = widget.service;
    if (service == null ||
        widget.projectId.trim().isEmpty ||
        widget.appId.trim().isEmpty ||
        record.issueId.trim().isEmpty) {
      return;
    }

    setState(() {
      _isLoadingEvents = true;
      _eventLoadError = null;
    });
    try {
      final result = await service.listEvents(
        projectId: widget.projectId,
        appId: widget.appId,
        issueId: record.issueId,
        pageSize: widget.eventPageSize,
      );
      if (!mounted) return;
      setState(() => _events = result.items);
    } on Object catch (error) {
      if (mounted) setState(() => _eventLoadError = error.toString());
    } finally {
      if (mounted) setState(() => _isLoadingEvents = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final frames = extractFirebaseCrashStackFrames(_stackRawValues);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crash 详情'),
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
                    title: '概览',
                    icon: Icons.bug_report_rounded,
                    child: _buildOverview(context),
                  ),
                  if (_isLoadingEvents) ...[
                    const SizedBox(height: 16),
                    const _InlineInfo(
                      icon: Icons.hourglass_top_rounded,
                      color: Color(0xFF1A73E8),
                      text: '加载事件堆栈中',
                    ),
                  ],
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '堆栈',
                    icon: Icons.account_tree_rounded,
                    child: frames.isEmpty
                        ? _buildEmptyStack(context)
                        : _CrashStackFrameList(frames: frames),
                  ),
                  if (_events.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _SectionCard(
                      title: '崩溃事件',
                      icon: Icons.history_rounded,
                      child: _CrashEventList(events: _events),
                    ),
                  ],
                  if (_eventLoadError != null) ...[
                    const SizedBox(height: 16),
                    _StatusPanel(
                      icon: Icons.warning_rounded,
                      color: const Color(0xFFF9AB00),
                      title: '事件堆栈加载失败',
                      message: _eventLoadError!,
                    ),
                  ],
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '原始 JSON',
                    icon: Icons.data_object_rounded,
                    child: _CrashRawJsonView(raw: _detailRaw),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverview(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          record.title.isEmpty ? record.issueId : record.title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: const Color(0xFF202124),
            fontWeight: FontWeight.w700,
          ),
        ),
        if (record.subtitle.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            record.subtitle,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF5F6368)),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MetaChip(
              icon: Icons.flash_on_rounded,
              label: '${record.eventsCount} events',
            ),
            _MetaChip(
              icon: Icons.person_rounded,
              label: '${record.impactedUsersCount} users',
            ),
            _MetaChip(
              icon: Icons.query_stats_rounded,
              label: '${record.sessionsCount} sessions',
            ),
            if (record.errorType.isNotEmpty)
              _MetaChip(icon: Icons.category_rounded, label: record.errorType),
            if (record.state.isNotEmpty)
              _MetaChip(icon: Icons.flag_rounded, label: record.state),
          ],
        ),
        if (record.issueName.isNotEmpty) ...[
          const SizedBox(height: 14),
          SelectableText(
            record.issueName,
            style: const TextStyle(
              fontFamily: 'Menlo',
              fontSize: 12,
              height: 1.45,
              color: Color(0xFF3C4043),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyStack(BuildContext context) {
    return _InlineInfo(
      icon: Icons.info_outline_rounded,
      color: const Color(0xFF1A73E8),
      text: widget.service == null
          ? '当前 Crash 列表记录没有结构化堆栈字段，可在下方原始 JSON 中查看完整数据。'
          : '当前 issue 的事件数据里没有解析到结构化堆栈，可在下方原始 JSON 中查看完整数据。',
    );
  }

  List<Object?> get _stackRawValues {
    return <Object?>[record.raw, for (final event in _events) event.raw];
  }

  Map<String, Object?> get _detailRaw {
    return {
      'record': record.raw,
      if (_events.isNotEmpty)
        'events': _events.map((event) => event.raw).toList(),
    };
  }
}

class _CrashEventList extends StatelessWidget {
  const _CrashEventList({required this.events});

  final List<FirebaseCrashEvent> events;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < events.length; index++) ...[
          _CrashEventTile(event: events[index]),
          if (index != events.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _CrashEventTile extends StatelessWidget {
  const _CrashEventTile({required this.event});

  final FirebaseCrashEvent event;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        border: Border.all(color: const Color(0xFFE1E6ED)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _MetaChip(
            icon: Icons.confirmation_number_rounded,
            label: event.eventId.isEmpty ? event.name : event.eventId,
          ),
          if (event.eventTime.isNotEmpty)
            _MetaChip(icon: Icons.schedule_rounded, label: event.eventTime),
          if (event.platform.isNotEmpty)
            _MetaChip(icon: Icons.devices_rounded, label: event.platform),
          if (event.appVersion.isNotEmpty)
            _MetaChip(
              icon: Icons.new_releases_rounded,
              label: event.appVersion,
            ),
        ],
      ),
    );
  }
}

class _CrashStackFrameList extends StatelessWidget {
  const _CrashStackFrameList({required this.frames});

  final List<FirebaseCrashStackFrame> frames;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < frames.length; index++) ...[
          _CrashStackFrameTile(index: index, frame: frames[index]),
          if (index != frames.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _CrashStackFrameTile extends StatelessWidget {
  const _CrashStackFrameTile({required this.index, required this.frame});

  final int index;
  final FirebaseCrashStackFrame frame;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: index == 0 ? const Color(0xFFFFF4F2) : const Color(0xFFF8FAFD),
        border: Border.all(
          color: index == 0 ? const Color(0xFFFFDAD4) : const Color(0xFFE1E6ED),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '#${index + 1}',
              style: const TextStyle(
                fontFamily: 'Menlo',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF5F6368),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SelectableText(
                  frame.symbol.isEmpty ? '(unknown)' : frame.symbol,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF202124),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (frame.location.isNotEmpty ||
                    frame.library.isNotEmpty ||
                    frame.address.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (frame.location.isNotEmpty)
                        _MetaChip(
                          icon: Icons.description_rounded,
                          label: frame.location,
                        ),
                      if (frame.library.isNotEmpty)
                        _MetaChip(
                          icon: Icons.view_module_rounded,
                          label: frame.library,
                        ),
                      if (frame.address.isNotEmpty)
                        _MetaChip(
                          icon: Icons.memory_rounded,
                          label: frame.address,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CrashRawJsonView extends StatelessWidget {
  const _CrashRawJsonView({required this.raw});

  final Map<String, Object?> raw;

  @override
  Widget build(BuildContext context) {
    final text = const JsonEncoder.withIndent('  ').convert(raw);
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

List<FirebaseCrashStackFrame> extractFirebaseCrashStackFrames(Object? raw) {
  final frames = <FirebaseCrashStackFrame>[];
  void visit(Object? value) {
    if (value is List) {
      for (final item in value) {
        visit(item);
      }
      return;
    }
    if (value is! Map) return;

    final frame = _firebaseStackFrameFromMap(value);
    if (frame != null) {
      frames.add(frame);
    }
    for (final entry in value.entries) {
      if (_looksLikeNestedStackKey(entry.key.toString())) {
        visit(entry.value);
      }
    }
  }

  visit(raw);
  return frames;
}

FirebaseCrashStackFrame? _firebaseStackFrameFromMap(Map<dynamic, dynamic> map) {
  final symbol = _firstFirebaseStackString(map, const [
    'symbol',
    'function',
    'functionName',
    'method',
    'methodName',
    'name',
  ]);
  final file = _firstFirebaseStackString(map, const [
    'file',
    'fileName',
    'sourceFile',
  ]);
  final line = _firstFirebaseStackString(map, const [
    'line',
    'lineNumber',
    'sourceLine',
  ]);
  final library = _firstFirebaseStackString(map, const [
    'library',
    'binary',
    'imageName',
    'module',
  ]);
  final address = _firstFirebaseStackString(map, const [
    'address',
    'instructionAddress',
    'symbolAddress',
  ]);

  final hasFrameShape =
      symbol.isNotEmpty &&
      (file.isNotEmpty ||
          line.isNotEmpty ||
          library.isNotEmpty ||
          address.isNotEmpty);
  if (!hasFrameShape) return null;
  return FirebaseCrashStackFrame(
    symbol: symbol,
    file: file,
    line: line,
    library: library,
    address: address,
  );
}

bool _looksLikeNestedStackKey(String key) {
  final normalized = key.toLowerCase();
  return normalized.contains('frame') ||
      normalized.contains('stack') ||
      normalized.contains('thread') ||
      normalized.contains('exception') ||
      normalized.contains('crash') ||
      normalized == 'issue';
}

String _firstFirebaseStackString(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value == null) continue;
    final text = value.toString().trim();
    if (text.isNotEmpty) return text;
  }
  return '';
}
