part of '../main.dart';

enum _FlutterIpaVersionMode { automatic, manual }

class FlutterIpaAnalysisPage extends StatefulWidget {
  const FlutterIpaAnalysisPage({super.key});

  @override
  State<FlutterIpaAnalysisPage> createState() => _FlutterIpaAnalysisPageState();
}

class _FlutterIpaAnalysisPageState extends State<FlutterIpaAnalysisPage> {
  final _ipaController = TextEditingController();
  final _outputController = TextEditingController(
    text: defaultFlutterIpaAnalysisOutputDirectory(),
  );
  final _manualVersionController = TextEditingController();
  final _reFlutterExecutableController = TextEditingController(
    text: defaultReFlutterExecutable(),
  );
  final _reFlutterLogController = ScrollController();
  final _service = FlutterIpaAnalysisService();

  _FlutterIpaVersionMode _versionMode = _FlutterIpaVersionMode.automatic;
  bool _useReFlutter = false;
  bool _isAnalyzing = false;
  final List<String> _reFlutterLogLines = [];
  FlutterIpaAnalysisResult? _result;
  String? _error;

  @override
  void dispose() {
    _ipaController.dispose();
    _outputController.dispose();
    _manualVersionController.dispose();
    _reFlutterExecutableController.dispose();
    _reFlutterLogController.dispose();
    super.dispose();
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
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseOutputDirectory() async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        folderPickerScript('选择 Flutter IPA 分析输出目录'),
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

  void _appendReFlutterLog(String line) {
    if (!mounted) return;
    setState(() {
      _reFlutterLogLines.add(line.isEmpty ? ' ' : line);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_reFlutterLogController.hasClients) {
        _reFlutterLogController.jumpTo(
          _reFlutterLogController.position.maxScrollExtent,
        );
      }
    });
  }

  Future<void> _analyze() async {
    if (_isAnalyzing) return;
    setState(() {
      _isAnalyzing = true;
      _result = null;
      _error = null;
      _reFlutterLogLines.clear();
    });
    try {
      final result = await _service.analyzeAndArchive(
        ipaPath: _ipaController.text,
        outputDirectory: _outputController.text,
        manuallySelectedVersion: _versionMode == _FlutterIpaVersionMode.manual
            ? _manualVersionController.text
            : '',
        reFlutterOptions: _useReFlutter
            ? FlutterIpaReFlutterOptions(
                executable: _reFlutterExecutableController.text,
                ipaPath: _ipaController.text,
              )
            : null,
        onReFlutterLog: _useReFlutter ? _appendReFlutterLog : null,
      );
      if (!mounted) return;
      setState(() => _result = result);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  Future<void> _revealArchive() async {
    final archiveDirectory = _result?.archiveDirectory;
    if (archiveDirectory == null) return;
    try {
      final result = await Process.run('open', [archiveDirectory]);
      if (result.exitCode != 0) {
        throw ProcessException(
          'open',
          [archiveDirectory],
          result.stderr,
          result.exitCode,
        );
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _revealPatchIpa() async {
    final patchIpa = _result?.reFlutterPatchIpaPath;
    if (patchIpa == null) return;
    try {
      final result = await Process.run('open', ['-R', patchIpa]);
      if (result.exitCode != 0) {
        throw ProcessException(
          'open',
          ['-R', patchIpa],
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
        title: const Text('Flutter IPA 分析'),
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
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionCard(title: 'IPA', child: _buildIpaSection()),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Flutter 版本',
                    child: _buildVersionSection(),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(title: '归档输出', child: _buildOutputSection()),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'reFlutter 引擎替换',
                    child: _buildReFlutterSection(),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isAnalyzing ? null : _analyze,
                        icon: _isAnalyzing
                            ? Icons.hourglass_top_rounded
                            : Icons.analytics_rounded,
                        label: _isAnalyzing
                            ? (_useReFlutter ? '处理中' : '分析中')
                            : (_useReFlutter ? '分析 + reFlutter 打包' : '分析并归档'),
                        filled: true,
                      ),
                      if (_result != null && _result!.reFlutterPatchIpaPath != null)
                        MacButton(
                          onPressed: _revealPatchIpa,
                          icon: Icons.ios_share_rounded,
                          label: '在 Finder 中显示 Patch IPA',
                        ),
                      if (_result != null)
                        MacButton(
                          onPressed: _revealArchive,
                          icon: Icons.folder_rounded,
                          label: '在 Finder 中显示归档',
                        ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '分析失败',
                      message: _error!,
                    ),
                  ],
                  if (_result != null) ...[
                    const SizedBox(height: 16),
                    _SectionCard(
                      title: '归档结果',
                      child: _StatusPanel(
                        icon: Icons.check_circle_rounded,
                        color: const Color(0xFF188038),
                        title: '分析与归档完成',
                        message: formatFlutterIpaAnalysisSummary(_result!),
                      ),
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
    return _PathRow(
      controller: _ipaController,
      label: 'IPA 文件',
      icon: Icons.archive_rounded,
      buttonLabel: '选择 IPA',
      enabled: !_isAnalyzing,
      onPressed: _chooseIpa,
    );
  }

  Widget _buildVersionSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 260,
          child: CupertinoSlidingSegmentedControl<_FlutterIpaVersionMode>(
            groupValue: _versionMode,
            thumbColor: Colors.white,
            backgroundColor: const Color(0xFFE9EDF3),
            children: const {
              _FlutterIpaVersionMode.automatic: Padding(
                padding: EdgeInsets.symmetric(vertical: 7),
                child: Text('自动识别'),
              ),
              _FlutterIpaVersionMode.manual: Padding(
                padding: EdgeInsets.symmetric(vertical: 7),
                child: Text('手动指定'),
              ),
            },
            onValueChanged: (value) {
              if (_isAnalyzing || value == null) return;
              setState(() => _versionMode = value);
            },
          ),
        ),
        const SizedBox(height: 16),
        MacFieldBlock(
          label: 'Flutter 版本',
          icon: Icons.memory_rounded,
          helper: Text(
            _versionMode == _FlutterIpaVersionMode.automatic
                ? '从 App.framework 二进制字符串识别候选版本。'
                : '手动版本会覆盖自动识别结果并写入分析报告。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
          ),
          child: MacTextField(
            controller: _manualVersionController,
            enabled:
                !_isAnalyzing && _versionMode == _FlutterIpaVersionMode.manual,
            placeholder: '例如 3.24.5',
          ),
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
      enabled: !_isAnalyzing,
      onPressed: _chooseOutputDirectory,
    );
  }

  Widget _buildReFlutterSection() {
    final bodySmall = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.ios_share_rounded,
              size: 18,
              color: Color(0xFF5F6368),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '替换引擎并生成可重签 patch ipa',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            SizedBox(
              height: 30,
              child: CupertinoSwitch(
                value: _useReFlutter,
                onChanged: _isAnalyzing
                    ? null
                    : (value) => setState(() => _useReFlutter = value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '开启后分析时调用外部 reFlutter(-p -n)按 App 的 Dart snapshot hash 下载并替换匹配引擎,'
          '产出可拿去重签安装、运行时 dump 类/函数表的 ipa。需联网下载引擎,产物在归档目录。',
          style: bodySmall,
        ),
        if (_useReFlutter) ...[
          const SizedBox(height: 14),
          MacFieldBlock(
            label: 'reFlutter 可执行文件',
            icon: Icons.terminal_rounded,
            helper: Text(
              'Impact-I reFlutter 的 python CLI。缺失时将回落 PATH 查找 reflutter。',
              style: bodySmall,
            ),
            child: MacTextField(
              controller: _reFlutterExecutableController,
              enabled: !_isAnalyzing,
              placeholder: 'reflutter',
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '提示: 源 IPA 需为砸壳的 Release 产物;产物仍需用开发证书重签后才能安装到真机。',
            style: bodySmall,
          ),
        ],
        if (_reFlutterLogLines.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('reFlutter 输出', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Container(
            height: 220,
            decoration: BoxDecoration(
              color: const Color(0xFF0F151C),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(10),
            child: Scrollbar(
              controller: _reFlutterLogController,
              thumbVisibility: true,
              child: ListView.builder(
                controller: _reFlutterLogController,
                itemCount: _reFlutterLogLines.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  child: Text(
                    _reFlutterLogLines[index],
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
          ),
        ],
      ],
    );
  }
}
