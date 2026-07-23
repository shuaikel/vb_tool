part of '../main.dart';

class WeeklyReportPage extends StatefulWidget {
  const WeeklyReportPage({super.key});

  @override
  State<WeeklyReportPage> createState() => _WeeklyReportPageState();
}

class _WeeklyReportPageState extends State<WeeklyReportPage> {
  final _service = WeeklyReportService();
  final _repositoryController = TextEditingController();
  final _scheduleController = TextEditingController();
  final _gitAuthorController = TextEditingController(text: 'shuaike');
  final _scheduleOwnerController = TextEditingController(text: '帅科');
  final _aiApiKeyController = TextEditingController();
  final _aiBaseUrlController = TextEditingController(
    text: 'https://api.openai.com/v1',
  );
  final _aiModelController = TextEditingController(text: 'gpt-5.2');

  WeeklyAiProvider _aiProvider = WeeklyAiProvider.openAiCompatible;
  bool _useAiSummary = true;
  bool _isGenerating = false;
  WeeklyReportResult? _result;
  String? _error;

  @override
  void dispose() {
    _repositoryController.dispose();
    _scheduleController.dispose();
    _gitAuthorController.dispose();
    _scheduleOwnerController.dispose();
    _aiApiKeyController.dispose();
    _aiBaseUrlController.dispose();
    _aiModelController.dispose();
    super.dispose();
  }

  Future<void> _chooseRepository() async {
    await _appendPickedPath(
      controller: _repositoryController,
      script: weeklyReportRepositoryPickerScript(),
    );
  }

  Future<void> _chooseScheduleFile() async {
    await _appendPickedPath(
      controller: _scheduleController,
      script: weeklyReportSchedulePickerScript(),
    );
  }

  Future<void> _appendPickedPath({
    required TextEditingController controller,
    required String script,
  }) async {
    try {
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode != 0) return;
      final path = result.stdout.toString().trim();
      if (path.isEmpty) return;
      final current = controller.text.trimRight();
      setState(() {
        controller.text = current.isEmpty ? path : '$current\n$path';
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _generate() async {
    if (_isGenerating) return;

    setState(() {
      _isGenerating = true;
      _result = null;
      _error = null;
    });

    try {
      final result = await _service.generate(
        repositoryInput: _repositoryController.text,
        scheduleFileInput: _scheduleController.text,
        gitAuthor: _gitAuthorController.text,
        scheduleOwner: _scheduleOwnerController.text,
        useAiSummary: _useAiSummary,
        aiProvider: _aiProvider,
        aiApiKey: _aiApiKeyController.text,
        aiBaseUrl: _aiBaseUrlController.text,
        aiModel: _aiModelController.text,
      );
      if (!mounted) return;
      setState(() => _result = result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  Future<void> _copyReport() async {
    final result = _result;
    if (result == null) return;
    await Clipboard.setData(ClipboardData(text: result.text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('周报已复制')));
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('周报生成'),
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
                  _SectionCard(title: '仓库与排期', child: _buildInputSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '匹配参数', child: _buildParamsSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: 'AI 总结', child: _buildAiSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isGenerating ? null : _generate,
                        icon: _isGenerating
                            ? Icons.hourglass_top_rounded
                            : Icons.summarize_rounded,
                        label: _isGenerating ? '生成中' : '生成周报',
                        filled: true,
                      ),
                      if (_result != null)
                        MacButton(
                          onPressed: _copyReport,
                          icon: Icons.copy_rounded,
                          label: '复制周报',
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '生成失败',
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

  Widget _buildInputSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MacFieldBlock(
          label: '仓库地址或本地路径',
          icon: Icons.source_rounded,
          child: MacTextField(
            controller: _repositoryController,
            enabled: !_isGenerating,
            minLines: 4,
            maxLines: 7,
            placeholder:
                '/Users/shuaike/Desktop/code/AIListen\nhttps://gitlab.example.com/app/ios.git',
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: MacButton(
            onPressed: _isGenerating ? null : _chooseRepository,
            icon: Icons.folder_open_rounded,
            label: '选择本地仓库',
          ),
        ),
        const SizedBox(height: 16),
        MacFieldBlock(
          label: '项目排期表',
          icon: Icons.table_chart_rounded,
          child: MacTextField(
            controller: _scheduleController,
            enabled: !_isGenerating,
            minLines: 3,
            maxLines: 6,
            placeholder:
                '/Users/shuaike/Desktop/plan.xlsx\n/Users/shuaike/Desktop/plan.csv',
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: MacButton(
            onPressed: _isGenerating ? null : _chooseScheduleFile,
            icon: Icons.attach_file_rounded,
            label: '选择排期表',
          ),
        ),
      ],
    );
  }

  Widget _buildParamsSection() {
    return _ResponsiveFields(
      children: [
        MacFieldBlock(
          label: 'Git 作者',
          icon: Icons.person_search_rounded,
          child: MacTextField(
            controller: _gitAuthorController,
            enabled: !_isGenerating,
            placeholder: 'shuaike',
          ),
        ),
        MacFieldBlock(
          label: '排期负责人',
          icon: Icons.assignment_ind_rounded,
          child: MacTextField(
            controller: _scheduleOwnerController,
            enabled: !_isGenerating,
            placeholder: '帅科',
          ),
        ),
      ],
    );
  }

  Widget _buildAiSection() {
    final needsApiKey = _aiProvider != WeeklyAiProvider.opencodeCli;
    final baseUrlLabel = _aiProvider == WeeklyAiProvider.opencodeCli
        ? 'CLI 命令'
        : 'Base URL';
    final baseUrlPlaceholder = _aiProvider == WeeklyAiProvider.opencodeCli
        ? 'opencode'
        : weeklyAiProviderDefaultBaseUrl(_aiProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CupertinoSwitch(
              value: _useAiSummary,
              onChanged: _isGenerating
                  ? null
                  : (value) => setState(() => _useAiSummary = value),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '启用后会把结构化 git 日志和排期记录发送给模型生成最终周报；API Key 为空时自动使用本地摘要。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF5F6368),
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: 'Provider',
              icon: Icons.hub_rounded,
              child: MacPopupField<WeeklyAiProvider>(
                value: _aiProvider,
                enabled: !_isGenerating && _useAiSummary,
                items: [
                  for (final provider in WeeklyAiProvider.values)
                    MacPopupItem(provider, weeklyAiProviderLabel(provider)),
                ],
                onChanged: (provider) {
                  if (provider == null) return;
                  setState(() {
                    _aiProvider = provider;
                    _aiModelController.text = weeklyAiProviderDefaultModel(
                      provider,
                    );
                    _aiBaseUrlController.text = weeklyAiProviderDefaultBaseUrl(
                      provider,
                    );
                  });
                },
              ),
            ),
            MacFieldBlock(
              label: needsApiKey ? 'API Key' : 'API Key',
              icon: Icons.key_rounded,
              child: MacTextField(
                controller: _aiApiKeyController,
                enabled: !_isGenerating && _useAiSummary && needsApiKey,
                placeholder: needsApiKey
                    ? 'sk-... / anthropic key'
                    : '本机 CLI 不需要填写',
                obscureText: true,
              ),
            ),
            MacFieldBlock(
              label: 'Model',
              icon: Icons.psychology_rounded,
              child: MacTextField(
                controller: _aiModelController,
                enabled: !_isGenerating && _useAiSummary,
                placeholder: 'gpt-5.2',
              ),
            ),
            MacFieldBlock(
              label: baseUrlLabel,
              icon: Icons.cloud_rounded,
              child: MacTextField(
                controller: _aiBaseUrlController,
                enabled: !_isGenerating && _useAiSummary,
                placeholder: baseUrlPlaceholder,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildResultSection(WeeklyReportResult result) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatusPanel(
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF188038),
          title: '生成完成',
          message:
              '${formatWeeklyReportDateRange(result.range)} · ${result.projects.length} 个项目',
        ),
        const SizedBox(height: 14),
        _SectionCard(
          title: '周报',
          child: SelectableText(
            result.text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF202124),
              height: 1.55,
            ),
          ),
        ),
        if (result.rawLog.trim().isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionCard(
            title: '原始依据',
            child: SelectableText(
              result.rawLog,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF3C4043),
                height: 1.45,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
