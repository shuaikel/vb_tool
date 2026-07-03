part of '../main.dart';

class IpaInstallPage extends StatefulWidget {
  const IpaInstallPage({super.key});

  @override
  State<IpaInstallPage> createState() => _IpaInstallPageState();
}

class _IpaInstallPageState extends State<IpaInstallPage> {
  final _ipaPathController = TextEditingController();
  final _service = IpaInstallService();

  IpaInstallTarget _target = IpaInstallTarget.physicalDevice;
  List<IosDevice> _devices = const [];
  List<IosSimulator> _simulators = const [];
  String _selectedDeviceUdid = '';
  String _selectedSimulatorUdid = '';
  bool _isLoadingTargets = false;
  bool _isInstalling = false;
  IpaInstallResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTargets();
  }

  @override
  void dispose() {
    _ipaPathController.dispose();
    super.dispose();
  }

  Future<void> _chooseIpa() async {
    try {
      final result = await Process.run('osascript', ['-e', ipaPickerScript()]);
      if (result.exitCode != 0) return;

      final path = result.stdout.toString().trim();
      if (path.isNotEmpty) {
        setState(() {
          _ipaPathController.text = path;
          _error = null;
        });
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _loadTargets() async {
    if (_isLoadingTargets) return;

    setState(() {
      _isLoadingTargets = true;
      _error = null;
    });

    try {
      if (_target == IpaInstallTarget.physicalDevice) {
        final devices = await _service.loadConnectedDevices();
        if (!mounted) return;
        setState(() {
          _devices = devices;
          if (devices.isEmpty) {
            _selectedDeviceUdid = '';
          } else if (!devices.any(
            (device) => device.udid == _selectedDeviceUdid,
          )) {
            _selectedDeviceUdid = devices.first.udid;
          }
        });
        return;
      }

      final simulators = await _service.loadBootedSimulators();
      if (!mounted) return;
      setState(() {
        _simulators = simulators;
        if (simulators.isEmpty) {
          _selectedSimulatorUdid = '';
        } else if (!simulators.any(
          (simulator) => simulator.udid == _selectedSimulatorUdid,
        )) {
          _selectedSimulatorUdid = simulators.first.udid;
        }
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isLoadingTargets = false);
      }
    }
  }

  Future<void> _installIpa() async {
    if (_isInstalling) return;

    setState(() {
      _isInstalling = true;
      _result = null;
      _error = null;
    });

    try {
      final IpaInstallResult result;
      if (_target == IpaInstallTarget.physicalDevice) {
        if (_devices.isEmpty) {
          throw const FormatException('未检测到连接的 iPhone，请连接设备并信任此电脑');
        }

        result = await _service.install(
          ipaPath: _ipaPathController.text,
          deviceUdid: _selectedDeviceUdid,
        );
      } else {
        if (_simulators.isEmpty) {
          throw const FormatException(
            '未检测到已启动的 iOS 模拟器，请先打开 Simulator 并启动一个设备',
          );
        }

        result = await _service.installToSimulator(
          appPath: _ipaPathController.text,
          simulatorUdid: _selectedSimulatorUdid,
        );
      }

      if (!mounted) return;
      setState(() => _result = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('安装命令执行完成')));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isInstalling = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('IPA 安装'),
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
                  _SectionCard(
                    title: '安装包',
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 560;
                        final pathView = _SelectedTextFilePath(
                          path: _ipaPathController.text,
                        );
                        final action = MacButton(
                          onPressed: _isInstalling ? null : _chooseIpa,
                          icon: Icons.folder_open_rounded,
                          label: '选择安装包',
                        );

                        if (compact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              pathView,
                              const SizedBox(height: 10),
                              action,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(child: pathView),
                            const SizedBox(width: 12),
                            action,
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(title: '安装目标', child: _buildTargetSection()),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      MacButton(
                        onPressed: _isInstalling ? null : _installIpa,
                        icon: Icons.install_mobile_rounded,
                        label: _isInstalling ? '安装中' : '安装',
                        filled: true,
                      ),
                      const SizedBox(width: 12),
                      MacButton(
                        onPressed: _isLoadingTargets || _isInstalling
                            ? null
                            : _loadTargets,
                        icon: Icons.refresh_rounded,
                        label: _isLoadingTargets ? '刷新中' : '刷新目标',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_result != null)
                    _StatusPanel(
                      icon: Icons.check_circle_rounded,
                      color: const Color(0xFF188038),
                      title: '安装命令完成',
                      message:
                          '${_result!.ipaPath}\n\n${_result!.output.isEmpty ? '安装工具未返回额外输出' : _result!.output}',
                    ),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '安装失败',
                      message: _error!,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTargetSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 300,
            child: CupertinoSlidingSegmentedControl<IpaInstallTarget>(
              groupValue: _target,
              children: const {
                IpaInstallTarget.physicalDevice: Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('连接设备'),
                ),
                IpaInstallTarget.simulator: Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('模拟器'),
                ),
              },
              onValueChanged: (value) {
                if (_isInstalling || value == null || value == _target) return;
                setState(() {
                  _target = value;
                  _result = null;
                  _error = null;
                });
                _loadTargets();
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_target == IpaInstallTarget.physicalDevice)
          _buildDeviceSection()
        else
          _buildSimulatorSection(),
      ],
    );
  }

  Widget _buildDeviceSection() {
    if (_devices.isEmpty) {
      return _InlineInfo(
        icon: Icons.info_rounded,
        color: const Color(0xFF5F6368),
        text: '未检测到设备。请用 USB 连接 iPhone，并在手机上选择信任此电脑。',
      );
    }

    return MacFieldBlock(
      label: '目标设备',
      icon: Icons.phone_iphone_rounded,
      helper: Text(
        _selectedDeviceUdid,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
      ),
      child: MacPopupField<String>(
        enabled: !_isInstalling,
        value: _selectedDeviceUdid,
        items: [
          for (final device in _devices)
            MacPopupItem(device.udid, device.label),
        ],
        onChanged: (udid) {
          if (udid == null) return;
          setState(() => _selectedDeviceUdid = udid);
        },
      ),
    );
  }

  Widget _buildSimulatorSection() {
    if (_simulators.isEmpty) {
      return _InlineInfo(
        icon: Icons.info_rounded,
        color: const Color(0xFF5F6368),
        text: '未检测到已启动的 iOS 模拟器。请先打开 Simulator 并启动一个 iPhone 或 iPad 模拟器。',
      );
    }

    final selected = _simulators.firstWhere(
      (simulator) => simulator.udid == _selectedSimulatorUdid,
      orElse: () => _simulators.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MacFieldBlock(
          label: '目标模拟器',
          icon: Icons.phone_iphone_rounded,
          helper: Text(
            selected.udid,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
          ),
          child: MacPopupField<String>(
            enabled: !_isInstalling,
            value: _selectedSimulatorUdid,
            items: [
              for (final simulator in _simulators)
                MacPopupItem(simulator.udid, simulator.label),
            ],
            onChanged: (udid) {
              if (udid == null) return;
              setState(() => _selectedSimulatorUdid = udid);
            },
          ),
        ),
        const SizedBox(height: 12),
        const _InlineInfo(
          icon: Icons.info_rounded,
          color: Color(0xFF5F6368),
          text: '模拟器只能安装 simulator 构建产物 .app，不能安装真机 IPA 或 App Store 分发包。',
        ),
      ],
    );
  }
}
