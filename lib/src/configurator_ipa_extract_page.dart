part of '../main.dart';

class ConfiguratorIpaExtractPage extends StatefulWidget {
  const ConfiguratorIpaExtractPage({super.key});

  @override
  State<ConfiguratorIpaExtractPage> createState() =>
      _ConfiguratorIpaExtractPageState();
}

class _ConfiguratorIpaExtractPageState
    extends State<ConfiguratorIpaExtractPage> {
  final _cacheController = TextEditingController(
    text: defaultConfiguratorIpaCacheDirectory(),
  );
  final _outputController = TextEditingController(
    text: defaultConfiguratorIpaOutputDirectory(),
  );
  final _service = ConfiguratorIpaExtractService();
  final _seenSourcePaths = <String>{};

  Timer? _watchTimer;
  bool _isScanning = false;
  bool _isWatching = false;
  String? _message;
  String? _error;
  List<ConfiguratorIpaExtraction> _items = const [];

  @override
  void dispose() {
    _watchTimer?.cancel();
    _cacheController.dispose();
    _outputController.dispose();
    super.dispose();
  }

  Future<void> _chooseDirectory({
    required TextEditingController controller,
    required String prompt,
  }) async {
    try {
      final result = await Process.run('osascript', [
        '-e',
        folderPickerScript(prompt),
      ]);
      if (result.exitCode != 0) return;
      final path = result.stdout.toString().trim();
      if (path.isEmpty || !mounted) return;
      setState(() {
        controller.text = path;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _openConfigurator() async {
    try {
      await _service.openAppleConfigurator();
      if (!mounted) return;
      setState(() {
        _message = '已打开 Apple Configurator。请在其中登录账号并下载目标 App。';
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _scanOnce({bool silent = false}) async {
    if (_isScanning) return;
    setState(() {
      _isScanning = true;
      _error = null;
      if (!silent) _message = null;
    });

    try {
      final copied = await _service.scanAndCopy(
        cacheDirectory: _cacheController.text,
        outputDirectory: _outputController.text,
        seenSourcePaths: _seenSourcePaths,
      );
      if (!mounted) return;
      setState(() {
        _seenSourcePaths.addAll(copied.map((item) => item.sourcePath));
        _items = [...copied.reversed, ..._items];
        _message = copied.isEmpty
            ? '未发现新的 IPA。先在 Apple Configurator 中下载 App，下载过程中保持监听。'
            : '已提取 ${copied.length} 个 IPA 到输出目录。';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  void _toggleWatch() {
    if (_isWatching) {
      _watchTimer?.cancel();
      _watchTimer = null;
      setState(() {
        _isWatching = false;
        _message = '已停止监听。';
      });
      return;
    }

    setState(() {
      _isWatching = true;
      _message = '正在监听 Apple Configurator 缓存目录。';
      _error = null;
    });
    unawaited(_scanOnce(silent: true));
    _watchTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_isScanning) {
        unawaited(_scanOnce(silent: true));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Apple Configurator IPA 提取'),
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
                  _SectionCard(title: '路径配置', child: _buildPathSection()),
                  const SizedBox(height: 16),
                  _SectionCard(title: '操作步骤', child: _buildGuideSection()),
                  const SizedBox(height: 18),
                  _buildActions(),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _StatusPanel(
                      icon: Icons.error_outline_rounded,
                      color: const Color(0xFFB3261E),
                      title: '执行失败',
                      message: _error!,
                    ),
                  ] else if (_message != null) ...[
                    const SizedBox(height: 16),
                    _StatusPanel(
                      icon: _isWatching
                          ? Icons.sync_rounded
                          : Icons.info_outline_rounded,
                      color: const Color(0xFF1A73E8),
                      title: _isWatching ? '监听中' : '状态',
                      message: _message!,
                    ),
                  ],
                  const SizedBox(height: 16),
                  _SectionCard(title: '提取结果', child: _buildResultList()),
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
          controller: _cacheController,
          label: '缓存目录',
          icon: Icons.folder_special_rounded,
          buttonLabel: '选择缓存目录',
          enabled: !_isScanning,
          onPressed: () => _chooseDirectory(
            controller: _cacheController,
            prompt: '选择 Apple Configurator MobileApps 缓存目录',
          ),
        ),
        const SizedBox(height: 14),
        _PathRow(
          controller: _outputController,
          label: '输出目录',
          icon: Icons.drive_folder_upload_rounded,
          buttonLabel: '选择输出目录',
          enabled: !_isScanning,
          onPressed: () => _chooseDirectory(
            controller: _outputController,
            prompt: '选择 IPA 输出目录',
          ),
        ),
      ],
    );
  }

  Widget _buildGuideSection() {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: const Color(0xFF3C4043),
      height: 1.45,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('1. 点击打开 Configurator，并用可下载目标 App 的 Apple ID 登录。', style: style),
        const SizedBox(height: 6),
        Text('2. 点击开始监听，再在 Configurator 内执行添加或下载 App。', style: style),
        const SizedBox(height: 6),
        Text('3. 工具发现缓存里的 .ipa 后会复制到输出目录，并按应用名与版本命名。', style: style),
      ],
    );
  }

  Widget _buildActions() {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        MacButton(
          onPressed: _isScanning ? null : _openConfigurator,
          icon: Icons.open_in_new_rounded,
          label: '打开 Configurator',
        ),
        MacButton(
          onPressed: _isScanning ? null : () => _scanOnce(),
          icon: Icons.search_rounded,
          label: _isScanning ? '扫描中' : '扫描一次',
          filled: true,
        ),
        MacButton(
          onPressed: _isScanning && !_isWatching ? null : _toggleWatch,
          icon: _isWatching ? Icons.stop_rounded : Icons.play_arrow_rounded,
          label: _isWatching ? '停止监听' : '开始监听',
        ),
      ],
    );
  }

  Widget _buildResultList() {
    if (_items.isEmpty) {
      return Text(
        '暂无提取结果',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF5F6368)),
      );
    }

    return Column(
      children: [
        for (var index = 0; index < _items.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          _ConfiguratorIpaResultTile(item: _items[index]),
        ],
      ],
    );
  }
}

class _ConfiguratorIpaResultTile extends StatelessWidget {
  const _ConfiguratorIpaResultTile({required this.item});

  final ConfiguratorIpaExtraction item;

  @override
  Widget build(BuildContext context) {
    final title = item.metadata.displayName.isEmpty
        ? item.outputPath.split(Platform.pathSeparator).last
        : item.metadata.displayName;
    final subtitle = [
      if (item.metadata.bundleId.isNotEmpty) item.metadata.bundleId,
      if (item.metadata.version.isNotEmpty)
        'v${item.metadata.version}'
            '${item.metadata.build.isEmpty ? '' : ' (${item.metadata.build})'}',
      formatBytes(item.bytes),
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        border: Border.all(color: const Color(0xFFE8EAED)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.inventory_2_rounded, color: Color(0xFF0B8043)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF202124),
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF5F6368),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                SelectableText(
                  formatConfiguratorIpaExtractionSummary(item),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF3C4043),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
