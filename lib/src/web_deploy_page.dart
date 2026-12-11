part of '../main.dart';

enum _DeployTab { staticSite, bridge, full, subscription, files }

enum _PublishSource { latest, zip, auto, folder }

class WebDeployPage extends StatefulWidget {
  const WebDeployPage({
    super.key,
    this.service,
    this.releaseService = const CppetReleaseService(),
    this.initialProject = '',
    this.directoryPreferences = const ReleaseDirectoryPreferences(),
  });
  final CppetReleaseService releaseService;
  final String initialProject;
  final ReleaseDirectoryPreferences directoryPreferences;
  final WebDeployService? service;

  @override
  State<WebDeployPage> createState() => _WebDeployPageState();
}

class _WebDeployPageState extends State<WebDeployPage> {
  final _controllers = <String, TextEditingController>{};
  final _profileJson = TextEditingController();
  final _local = TextEditingController();
  final _remote = TextEditingController();
  final _expected = TextEditingController();
  final _snapshot = TextEditingController();
  final _password = TextEditingController();
  final _sudoPassword = TextEditingController();
  String _authMode = 'key';
  List<WebDeploymentProfile> _profiles = [];
  int _profileIndex = 0;
  _DeployTab _tab = _DeployTab.staticSite;
  _DeskTab _desk = _DeskTab.build;
  CppetTarget _target = CppetTarget.test;
  String _planEnvironment = 'test';
  _PublishSource _source = _PublishSource.latest;
  bool _history = false;
  String _pinnedZip = '', _pinnedSha = '';
  String? _focusBackup;
  final _project = TextEditingController(),
      _defaultArtifacts = TextEditingController();
  ReleaseDirectories _appliedDirectories = ReleaseDirectoryPreferences.empty;
  bool _busy = false;
  final _lastBuild = _CppetTaskOutput();
  bool _awaitingAction = false;
  bool _executingNative = false;
  bool _rootLogin = true;
  bool _verifyHost = false;
  String _status = '未连接';
  String? _error;
  Map<String, dynamic>? _result;
  List<Map<String, dynamic>>? _backups;
  String? _backupTarget;
  bool _verifyPublic = true;
  WebDeployProgress? _progress;
  final _steps = <String>[];
  String? _candidate;
  String? _candidateProfile;
  String? _runTarget;

  WebDeployService get _service => widget.service ?? WebDeployService();
  TextEditingController _field(String name) =>
      _controllers.putIfAbsent(name, TextEditingController.new);

  @override
  void initState() {
    super.initState();
    try {
      _appliedDirectories = widget.initialProject.isEmpty
          ? widget.directoryPreferences.read()
          : (project: widget.initialProject, artifacts: '');
    } on Object catch (e) {
      _error = '读取本机目录设置失败：$e';
    }
    _project.text = _appliedDirectories.project;
    _defaultArtifacts.text = _appliedDirectories.artifacts;
    for (final controller in [
      _profileJson,
      for (final name in [
        'host',
        'user',
        'port',
        'baseUrl',
        'identityFile',
        'knownHostsFile',
      ])
        _field(name),
    ]) {
      controller.addListener(_checkBackupTarget);
    }
    _local.addListener(() {
      if (_candidate != null || _snapshot.text.isNotEmpty) {
        setState(() {
          _candidate = null;
          _candidateProfile = null;
          _snapshot.clear();
        });
      }
    });
    for (final name in ['host', 'user', 'port']) {
      _field(name).addListener(_password.clear);
      _field(name).addListener(_sudoPassword.clear);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _project,
      _defaultArtifacts,
      ..._controllers.values,
      _profileJson,
      _local,
      _remote,
      _expected,
      _snapshot,
      _password,
      _sudoPassword,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _select(int index) {
    _profileIndex = index;
    final env = _profiles[index].environment;
    if (env == 'production') {
      _target = CppetTarget.production;
    } else if (_target == CppetTarget.production) {
      _target = CppetTarget.test;
    }
    _normalizeToolsTab();
    _clearSelection();
    final p = _profiles[index].values;
    final ssh = p['ssh'] as Map;
    _password.clear();
    _sudoPassword.clear();
    _authMode = ssh['authMode'] as String? ?? 'key';
    for (final name in [
      'host',
      'user',
      'port',
      'identityFile',
      'knownHostsFile',
    ]) {
      _field(name).text = '${ssh[name] ?? (name == 'port' ? 22 : '')}';
    }
    _field('baseUrl').text = p['baseUrl'] as String? ?? '';
    _verifyPublic = true;
    _rootLogin = ssh['rootLogin'] != false;
    _verifyHost = ssh['verifyHostKey'] == true;
    _profileJson.text = const JsonEncoder.withIndent('  ').convert(p);
    _invalidate();
  }

  void _checkBackupTarget() {
    if (_backupTarget == null) return;
    try {
      if (jsonEncode(_current().values) == _backupTarget) return;
    } on Object {
      // A profile can be temporarily incomplete while the user edits the JSON.
    }
    setState(_clearBackups);
  }

  void _clearBackups() {
    _backups = null;
    _backupTarget = null;
  }

  void _invalidate() {
    _clearBackups();
    _progress = null;
    _steps.clear();
    _candidate = null;
    _candidateProfile = null;
    _expected.clear();
    _snapshot.clear();
    _result = null;
    _status = '未连接';
  }

  WebDeploymentProfile _current() {
    if (!_matchesProfile) throw const FormatException('请先在环境设置中选择对应环境的服务器配置');
    final p = jsonDecode(_profileJson.text) as Map<String, dynamic>;
    p['ssh'] = {
      ...p['ssh'] as Map,
      for (final name in ['host', 'user', 'identityFile', 'knownHostsFile'])
        name: _field(name).text.trim(),
      'port': int.parse(_field('port').text),
      'authMode': _authMode,
      'rootLogin': _rootLogin,
      'verifyHostKey': _verifyHost,
    };
    p['projectRoot'] = _appliedDirectories.project;
    p['baseUrl'] = _field('baseUrl').text.trim();
    if (p['preset'] == 'cppetProduction' &&
        (_target != CppetTarget.production ||
            p['environment'] != 'production' ||
            _field('host').text.trim() != '129.226.55.28' ||
            !{'https://pet365.net', 'https://www.pet365.net'}.contains(
              p['baseUrl'].toString().replaceFirst(RegExp(r'/$'), ''),
            ))) {
      throw const FormatException(
        'CPPetClient 正式服配置需要正式服务器 129.226.55.28 和正式站 HTTPS 域名',
      );
    }
    if (p['environment'] != _serverEnvironment) {
      throw const FormatException('服务器配置的环境与当前目标不同，请重新选择');
    }
    return WebDeploymentProfile(p);
  }

  Future<String?> _pick(String prompt, {bool folder = false}) async {
    final result = await Process.run('osascript', [
      '-e',
      folder
          ? folderPickerScript(prompt)
          : 'POSIX path of (choose file with prompt ${jsonEncode(prompt)})',
    ]);
    if (result.exitCode != 0) return null;
    return result.stdout.toString().trim();
  }

  Future<void> _import() async {
    try {
      final file = await _pick('选择 Web 部署 JSON 配置');
      if (file == null) return;
      final profiles = WebDeploymentProfile.parse(
        await File(file).readAsString(),
      );
      if (!mounted) return;
      setState(() {
        _profiles = profiles;
        _select(0);
        _error = null;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _retainProfileEdits() {
    final edited = _current().values;
    edited['projectRoot'] =
        _profiles[_profileIndex].values['projectRoot'] ?? '';
    _profiles[_profileIndex] = WebDeploymentProfile(edited);
  }

  Future<void> _export() async {
    try {
      _retainProfileEdits();
      final selected = await Process.run('osascript', [
        '-e',
        'POSIX path of (choose file name with prompt "保存部署配置" default name "web-deploy.json")',
      ]);
      if (selected.exitCode != 0) return;
      await File(selected.stdout.toString().trim()).writeAsString(
        const JsonEncoder.withIndent(
          '  ',
        ).convert({'profiles': _profiles.map((p) => p.forSharing()).toList()}),
      );
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _chooseLocal() async {
    try {
      final value = await _pick(
        _tab == _DeployTab.staticSite
            ? '选择构建后的 release 或 web 目录'
            : _tab == _DeployTab.full
            ? '选择 CPPetClient 整站发布 ZIP'
            : '选择程序或订阅 JSON',
        folder: _tab == _DeployTab.staticSite,
      );
      if (value != null && mounted) {
        setState(() {
          _local.text = value;
          _candidate = null;
          _snapshot.clear();
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<bool> _confirm(String title, WebDeploymentProfile profile) async {
    final ssh = profile.values['ssh'] as Map;
    final hosting = profile.values['hostingSsh'] as Map? ?? ssh;
    final fixedFile = profile.environment == 'production'
        ? 'pet365_subscribe_prod.json'
        : 'pet365_subscribe.json';
    final resolved = _result?['deploymentPaths'] as Map? ?? profile.values;
    return await showCupertinoDialog<bool>(
          context: context,
          builder: (context) => CupertinoAlertDialog(
            title: Text(title),
            content: Text(
              '${profile.name} · ${profile.environment}\n'
              '${ssh['user']}@${ssh['host']}:${ssh['port']}\n'
              '${switch (_tab) {
                _DeployTab.staticSite => '静态目录：${resolved["staticRoot"]}\n候选：${_local.text.trim()}',
                _DeployTab.full => '整站 ZIP：${_local.text.trim()}\nWeb：${resolved["staticRoot"]}\nBridge：${resolved["bridgeFile"]}\n将创建整站恢复点、更新两个组件并重启 Bridge。',
                _DeployTab.bridge => 'Bridge：${resolved["bridgeFile"]}\n${_local.text.trim()}\n将重启服务并检查健康状态。${_expected.text.isEmpty ? '' : '\n现场 SHA-256：${_expected.text}'}',
                _DeployTab.subscription => '套餐文件：${_local.text.trim()}\n托管：${hosting["user"]}@${hosting["host"]}\n${profile.isCppetPlans ? '固定入口：https://pet365.net/$fixedFile' : profile.values["hostingRoot"]}\n${title == '仅上传候选' ? '仅保存候选版本' : '将启用${profile.name}的套餐并重启该 Bridge。'}',
                _DeployTab.files => _remote.text.trim(),
              }}'
              '${_result?['bridgeReview'] is String && (_tab == _DeployTab.full || _tab == _DeployTab.bridge) ? '\n${_result!['bridgeReview']}' : ''}',
            ),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              CupertinoDialogAction(
                isDestructiveAction: true,
                onPressed: () => Navigator.pop(context, true),
                child: const Text('确认执行'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _execute(
    String action,
    String label, {
    bool writes = false,
  }) async {
    if (_awaitingAction || _busy) return;
    _awaitingAction = true;
    setState(() => _busy = true);
    try {
      final editor = _current();
      final subscription =
          _tab == _DeployTab.subscription && _desk == _DeskTab.tools;
      final profile = subscription
          ? editor.subscriptionTarget(_planEnvironment, _profiles)
          : editor;
      final split =
          subscription && editor.isCppetPlans && profile.environment == 'test';
      if (subscription &&
          action != 'dropinHash' &&
          _local.text.trim().isEmpty) {
        throw const FormatException('请选择套餐 JSON 文件');
      }
      final full = action == 'previewFull' || action == 'publishFull';
      final publishing = action == 'publishStatic' || action == 'publishFull';
      if (publishing && _candidateProfile != jsonEncode(profile.values)) {
        throw const FormatException('目标配置已修改，请重新预览上传差异');
      }
      final arguments = <String, dynamic>{
        'includeBackupInventory': false,
        if (publishing) 'verifyPublicResources': _verifyPublic,
        if (full) ...{
          'artifactsDir': _appliedDirectories.artifacts.isNotEmpty
              ? _appliedDirectories.artifacts
              : cppetProjectDirectory(
                  _appliedDirectories.project,
                )?.uri.resolve('build/releases/').toFilePath(),
          if (_pinnedSha.isNotEmpty && _local.text.trim() == _pinnedZip)
            'packageSHA256': _pinnedSha,
        },
        if (full ||
            ((action == 'previewStatic' ||
                    action == 'updateBridge' ||
                    publishing) &&
                _projectScriptAllowed))
          'releaseTarget': switch (_target) {
            CppetTarget.pre => 'pre',
            CppetTarget.production => 'production',
            CppetTarget.test => 'development',
          },
        if (action == 'updateBridge' &&
            _local.text.trim() == _pinnedZip &&
            _pinnedSha.isNotEmpty)
          'packageSHA256': _pinnedSha,
        'localPath': _local.text.trim(),
        'path': _remote.text.trim(),
        'expected': publishing ? _candidate : _expected.text.trim(),
        if (action == 'activateSubscription' &&
            _snapshot.text.trim().isNotEmpty)
          'snapshot': _snapshot.text.trim(),
      };
      if (action == 'updateBridge') {
        if (_local.text.trim().isEmpty) {
          throw const FormatException('请选择要更新的 Bridge Python 程序');
        }
        if (!await _authenticate() || !mounted) return;
        final official = profile.values['preset'] == 'cppetProduction';
        if (official || _expected.text.trim().isEmpty) {
          final baseline = await _service.execute(
            profile: profile,
            action: official ? 'previewProductionBridge' : 'bridgeHash',
            arguments: {
              'localPath': _local.text.trim(),
              if (_local.text.trim() == _pinnedZip && _pinnedSha.isNotEmpty)
                'packageSHA256': _pinnedSha,
            },
            sessionPasswords: _primaryPasswords(),
          );
          final hash = baseline['sha256'];
          if (hash is! String || hash.isEmpty) {
            throw const FormatException('无法读取 Bridge 现场哈希');
          }
          if (!mounted) return;
          if (official) {
            arguments['bridgePreview'] = baseline;
            setState(() => _result = baseline);
          }
          _expected.text = hash;
          arguments['expected'] = hash;
        }
      }
      if (!mounted) return;
      if (writes && !await _confirm(label, profile)) return;
      if (!mounted) return;
      final hosting = profile.values['hostingSsh'] as Map?;
      final passwords = <String, String>{};
      if (split ||
          (action != 'build' &&
              !(action == 'uploadSubscription' && hosting != null))) {
        if (!await _authenticate()) return;
        for (final entry in _primaryPasswords().entries) {
          final slot = split
              ? (entry.key == 'ssh' ? 'hostingSsh' : 'hostingSshSudo')
              : entry.key;
          passwords[slot] = entry.value;
        }
      }
      if (!mounted) return;
      final secondary = split ? profile.values['ssh'] as Map : hosting;
      final slot = split ? 'ssh' : 'hostingSsh';
      if (secondary != null &&
          (secondary['authMode'] == 'password' ||
              secondary['rootLogin'] != false) &&
          (action == 'activateSubscription' ||
              action == 'publishSubscription' ||
              (!split && action == 'uploadSubscription'))) {
        final passwordAuth = secondary['authMode'] == 'password';
        String value = '';
        String sudoValue = '';
        final accepted = await showCupertinoDialog<bool>(
          context: context,
          builder: (context) => CupertinoAlertDialog(
            title: Text(split ? '测试 Bridge 认证' : '托管服务器认证'),
            content: Column(
              children: [
                Text("${secondary['user']}@${secondary['host']}"),
                if (passwordAuth)
                  CupertinoTextField(
                    placeholder: 'SSH 登录密码',
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (v) => value = v,
                  ),
                if (secondary['rootLogin'] != false)
                  CupertinoTextField(
                    placeholder: passwordAuth
                        ? 'sudo 密码（默认同 SSH）'
                        : 'sudo 密码（免密可留空）',
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (v) => sudoValue = v,
                  ),
              ],
            ),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('继续'),
              ),
            ],
          ),
        );
        if (!mounted || accepted != true) return;
        if (passwordAuth) {
          if (value.isEmpty) throw const FormatException('请输入 SSH 登录密码');
          passwords[slot] = value;
        }
        if (sudoValue.isNotEmpty) passwords['${slot}Sudo'] = sudoValue;
      }
      setState(() {
        _executingNative = true;
        _steps.clear();
        _progress = null;
        if (writes) _clearBackups();
        if (publishing || action == 'previewFull') {
          _candidate = null;
          _candidateProfile = null;
          _expected.clear();
        }
        _error = null;
        _result = null;
        _status = '$label…';
        _runTarget =
            '${profile.name} · ${(profile.values['ssh'] as Map)['host']}';
      });
      final result = await _service.execute(
        profile: profile,
        action: action,
        arguments: arguments,
        sessionPasswords: passwords,
        onProgress: (event) {
          if (!mounted) return;
          setState(() {
            if (_steps.isEmpty || _steps.last != event.label) {
              _steps.add(event.label);
            }
            _progress = event;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        if (result['backups'] case final List entries) {
          _backups = entries.cast<Map<String, dynamic>>();
          _backupTarget = jsonEncode(profile.values);
        }

        _status = result['status'] == 'needs-attention'
            ? '操作已执行，存在待处理项'
            : '$label完成';
        if (action == 'previewFull') {
          _local.text = result['archive'] as String;
          _pinnedZip = _local.text;
          _pinnedSha = result['sha256'] as String;
        }
        if (action == 'previewStatic' || action == 'previewFull') {
          _candidate = result['candidate'] as String?;
          _candidateProfile = jsonEncode(profile.values);
        }
        if (action == 'build') {
          _local.text = result['releaseDirectory'] as String? ?? _local.text;
        }
        if (action == 'bridgeHash' || action == 'dropinHash') {
          _expected.text = result['sha256'] as String? ?? '';
        }
        if (action == 'uploadSubscription' || action == 'publishSubscription') {
          _snapshot.text = result['snapshot'] as String? ?? '';
        }
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _status = action == 'build' ? '本地打包失败' : '未完成；请核实远端状态及备份后再重试';
        });
      }
    } finally {
      _awaitingAction = false;
      _executingNative = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  void _useCppetProduction() {
    if (_busy || _target != CppetTarget.production) return;
    setState(() {
      if (_matchesProfile) _retainProfileEdits();
      final package = _pinnedZip, sha = _pinnedSha, local = _local.text;
      final existing = _profiles.indexWhere(
        (p) => p.values['preset'] == 'cppetProduction',
      );
      if (existing >= 0) {
        _select(existing);
      } else {
        _profiles = [..._profiles, WebDeploymentProfile.cppetProduction()];
        _select(_profiles.length - 1);
      }
      if (_desk == _DeskTab.publish) {
        _pinnedZip = package;
        _pinnedSha = sha;
        _local.text = local;
      }
    });
  }

  Future<void> _template() async {
    final source = await rootBundle.loadString(
      'assets/web_deploy/profiles.example.json',
    );
    if (!mounted) return;
    setState(() {
      if (_matchesProfile) _retainProfileEdits();
      final entries = WebDeploymentProfile.parse(source);
      final template = entries.first.values;
      final name = _target == CppetTarget.production
          ? '自定义正式服'
          : entries.first.name;
      var unique = name;
      for (var n = 2; _profiles.any((p) => p.name == unique); n++) {
        unique = '$name $n';
      }
      _profiles = [
        ..._profiles,
        WebDeploymentProfile({
          ...template,
          'name': unique,
          'environment': _serverEnvironment,
        }),
      ];
      _select(_profiles.length - 1);
    });
  }

  Widget _input(
    String label,
    TextEditingController c, {
    String hint = '',
    bool pick = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: MacFieldBlock(
      label: label,
      child: Row(
        children: [
          Expanded(
            child: MacTextField(
              controller: c,
              keyOverride: label == 'SSH 主机' ? const Key('server-host') : null,
              placeholder: hint,
              enabled: !_busy,
            ),
          ),
          if (pick) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: '选择文件或目录',
              onPressed: _busy ? null : _chooseLocal,
              icon: const Icon(CupertinoIcons.folder),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _button(
    String label,
    String action,
    IconData icon, {
    bool writes = false,
    bool enabled = true,
    bool primary = false,
  }) => MacButton(
    filled: primary,
    label: label,
    icon: icon,
    onPressed: _busy || !enabled || !_matchesProfile
        ? null
        : () => _execute(action, label, writes: writes),
  );

  Widget _connection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          MacButton(
            label: '导入配置',
            icon: CupertinoIcons.doc,
            onPressed: _busy ? null : _import,
          ),
          MacButton(
            label: '新建配置',
            icon: CupertinoIcons.add,
            onPressed: _busy ? null : _template,
          ),
          if (_target == CppetTarget.production &&
              (!_matchesProfile ||
                  _profiles[_profileIndex].values['preset'] !=
                      'cppetProduction'))
            MacButton(
              label: '使用 CPPetClient 正式服',
              icon: CupertinoIcons.globe,
              onPressed: _busy ? null : _useCppetProduction,
            ),
          if (_matchesProfile)
            MacButton(
              label: '导出配置',
              icon: CupertinoIcons.square_arrow_up,
              onPressed: _busy ? null : _export,
            ),
        ],
      ),
      if (_profiles.isNotEmpty) ...[
        const SizedBox(height: 16),
        MacPopupField<int>(
          value: _profileIndex,
          enabled: !_busy,
          items: [
            for (var i = 0; i < _profiles.length; i++)
              MacPopupItem(
                i,
                '${_profiles[i].name} · ${_profiles[i].environment}',
              ),
          ],
          onChanged: (i) {
            if (i == null) return;
            try {
              if (_matchesProfile) _retainProfileEdits();
              setState(() {
                _select(i);
                _local.clear();
              });
            } on Object catch (e) {
              setState(() => _error = '$e');
            }
          },
        ),
      ],
      if (_matchesProfile) ...[
        const SizedBox(height: 16),
        _input('SSH 主机', _field('host')),
        Row(
          children: [
            Expanded(child: _input('用户', _field('user'))),
            const SizedBox(width: 12),
            SizedBox(width: 90, child: _input('端口', _field('port'))),
          ],
        ),
        MacFieldBlock(
          label: 'SSH 认证方式',
          child: CupertinoSlidingSegmentedControl<String>(
            groupValue: _authMode,
            children: const {'key': Text('密钥 / Agent'), 'password': Text('密码')},
            onValueChanged: (mode) {
              if (_busy || mode == null || mode == _authMode) return;
              setState(() {
                _authMode = mode;
                _password.clear();
                _sudoPassword.clear();
                _invalidate();
              });
            },
          ),
        ),
        const SizedBox(height: 12),
        if (_authMode == 'key')
          _input('SSH 私钥路径', _field('identityFile'), hint: '留空使用 SSH Agent')
        else
          MacFieldBlock(
            label: 'SSH 登录密码',
            child: MacTextField(
              keyOverride: const Key('deploy-ssh-password'),
              controller: _password,
              placeholder: '仅本次会话使用',
              obscureText: true,
              enabled: !_busy,
            ),
          ),
        Row(
          children: [
            const Expanded(child: Text('登录后 sudo su - root')),
            CupertinoSwitch(
              value: _rootLogin,
              onChanged: _busy
                  ? null
                  : (v) => setState(() {
                      _clearBackups();
                      _rootLogin = v;
                      if (!v) _sudoPassword.clear();
                      _candidate = null;
                    }),
            ),
          ],
        ),
        if (_rootLogin)
          MacFieldBlock(
            label: 'sudo 密码（可选）',
            child: MacTextField(
              keyOverride: const Key('deploy-sudo-password'),
              controller: _sudoPassword,
              placeholder: _authMode == 'password'
                  ? '留空使用 SSH 登录密码'
                  : '免密 sudo 可留空',
              obscureText: true,
              enabled: !_busy,
            ),
          ),
        Row(
          children: [
            const Expanded(child: Text('校验主机指纹')),
            CupertinoSwitch(
              value: _verifyHost,
              onChanged: _busy
                  ? null
                  : (v) => setState(() {
                      _verifyHost = v;
                      _clearBackups();
                    }),
            ),
          ],
        ),
        if (_verifyHost) _input('known_hosts 路径', _field('knownHostsFile')),
        if (!_verifyHost)
          const Text('未校验服务器身份', style: TextStyle(color: Color(0xFFD97706))),
        const SizedBox(height: 12),
        _input('站点 HTTPS 地址', _field('baseUrl')),
        if (_profiles[_profileIndex].values['preset'] == 'cppetProduction')
          _button(
            '读取正式部署路径',
            'readProductionPaths',
            Icons.folder_open_outlined,
          ),

        ExpansionTile(
          title: const Text('部署路径与服务配置'),
          tilePadding: EdgeInsets.zero,
          children: [
            MacTextField(
              controller: _profileJson,
              placeholder: 'JSON',
              enabled: !_busy,
              minLines: 8,
              maxLines: 16,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _button('测试连接', 'connect', CupertinoIcons.link),
      ],
    ],
  );

  Future<bool> _authenticate() async {
    if (_authMode != 'password' || _password.text.isNotEmpty) return true;
    final accepted = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('服务器认证'),
        content: Column(
          children: [
            Text('${_field("user").text}@${_field("host").text}'),
            CupertinoTextField(
              controller: _password,
              placeholder: 'SSH 登录密码',
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('继续'),
          ),
        ],
      ),
    );
    if (accepted != true) {
      _password.clear();
      return false;
    }
    return mounted;
  }

  Map<String, String> _primaryPasswords() {
    final passwords = <String, String>{};
    if (_authMode == 'password') {
      if (_password.text.isEmpty) throw const FormatException('请输入 SSH 登录密码');
      passwords['ssh'] = _password.text;
    }
    if (_rootLogin && _sudoPassword.text.isNotEmpty) {
      passwords['sshSudo'] = _sudoPassword.text;
    }
    return passwords;
  }

  Widget _operation() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_tab == _DeployTab.subscription &&
          _profiles[_profileIndex].isCppetPlans) ...[
        const Text('套餐生效环境'),
        _choices(_planEnvironment, {'test': '测试套餐', 'production': '正式套餐'}, (
          env,
        ) {
          if (env == _planEnvironment) return;
          setState(() {
            _planEnvironment = env;
            _local.clear();
            _error = null;
            _invalidate();
            _status = '';
          });
        }),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: SelectableText(
            '正式服托管 · https://pet365.net/${_planEnvironment == 'test' ? 'pet365_subscribe.json' : 'pet365_subscribe_prod.json'}',
          ),
        ),
      ],
      if (_tab != _DeployTab.files &&
          !(_desk == _DeskTab.tools && _tab == _DeployTab.bridge))
        _input(
          switch (_tab) {
            _DeployTab.staticSite => '候选 release 目录',
            _DeployTab.bridge => 'Bridge 程序（.py 或发布 ZIP）',
            _DeployTab.full => '整站发布 ZIP',
            _ => '套餐 JSON 文件',
          },
          _local,
          hint: _tab == _DeployTab.full ? '选择 ZIP，或留空使用当前环境最新整站包' : '',
          pick: true,
        ),
      if (_tab == _DeployTab.staticSite || _tab == _DeployTab.full)
        _PublicResourceSwitch(
          value: _verifyPublic,
          onChanged: _busy ? null : (v) => setState(() => _verifyPublic = v),
        ),
      if (_tab == _DeployTab.files) _input('服务器文件或目录', _remote),
      if (_tab == _DeployTab.subscription &&
          !_profiles[_profileIndex].isCppetPlans)
        _input('当前远端文件 SHA-256', _expected),
      if (_tab == _DeployTab.subscription &&
          !_profiles[_profileIndex].isCppetPlans)
        _input('已发布快照文件名', _snapshot),
      Wrap(
        spacing: 8,
        runSpacing: 10,
        children: switch (_tab) {
          _DeployTab.staticSite => [
            _button('预览上传差异', 'previewStatic', CupertinoIcons.list_bullet),
            _button(
              '上传更新',
              'publishStatic',
              CupertinoIcons.cloud_upload,
              writes: true,
              enabled: _candidate != null,
              primary: true,
            ),
          ],
          _DeployTab.full => [
            _button('预览整站发布', 'previewFull', CupertinoIcons.list_bullet),
            _button(
              '发布整站',
              'publishFull',
              CupertinoIcons.cloud_upload,
              writes: true,
              enabled: _candidate != null,
              primary: true,
            ),
          ],
          _DeployTab.bridge => [
            if (_desk != _DeskTab.tools)
              _button(
                '更新并重启',
                'updateBridge',
                CupertinoIcons.cloud_upload,
                primary: true,
                writes: true,
              ),
            if (_desk == _DeskTab.tools)
              _button(
                '仅重启',
                'restartBridge',
                CupertinoIcons.restart,
                writes: true,
              ),
          ],
          _DeployTab.subscription => [
            if (_profiles[_profileIndex].isCppetPlans) ...[
              _button(
                '更新并启用套餐',
                'publishSubscription',
                CupertinoIcons.checkmark_alt,
                writes: true,
                primary: true,
              ),
              _button(
                '仅上传候选',
                'uploadSubscription',
                CupertinoIcons.cloud_upload,
                writes: true,
              ),
              if (_snapshot.text.isNotEmpty)
                _button(
                  '启用已上传候选',
                  'activateSubscription',
                  CupertinoIcons.checkmark_alt,
                  writes: true,
                ),
            ] else ...[
              _button(
                '上传候选',
                'uploadSubscription',
                CupertinoIcons.cloud_upload,
                writes: true,
              ),
              _button('读取覆盖层哈希', 'dropinHash', CupertinoIcons.doc_text_search),
              _button(
                '启用并同步固定入口',
                'activateSubscription',
                CupertinoIcons.checkmark_alt,
                writes: true,
              ),
            ],
          ],
          _DeployTab.files => [
            _button('查看', 'inspect', CupertinoIcons.doc_text_search),
          ],
        },
      ),
    ],
  );

  Widget _activity() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_executingNative) ...[
        LinearProgressIndicator(value: _progress?.fraction),
        const SizedBox(height: 8),
      ],
      Text(
        _busy && _progress != null ? _progress!.description : _status,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      if (_runTarget != null) Text(_runTarget!),
      if (_steps.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _steps.join(' → '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (_result?['files'] case final int count)
        Text(
          [
            '$count 个文件',
            if (_result?['changed'] case final List changed)
              '${changed.length} 项差异',
            if (_result?['deletions'] case final int removed) '$removed 项删除',
          ].join('  ·  '),
        ),
      if (_result?['bridgeChanged'] case final bool changed)
        Text(changed ? 'Bridge 程序将更新并重启' : 'Bridge 程序与源站一致，发布时会重启'),
      if (_result?['deploymentPaths'] case final Map paths)
        SelectableText(
          '正式 Web · ${paths['staticRoot']}\n正式 Bridge · ${paths['bridgeFile']}',
        ),
      if (_result?['bridgeReview'] case final String review)
        SelectableText(review),
      if (_result?['sourceVersion'] case final Map live)
        Text('正式站当前版本  ${live['version']}+${live['build_number']}'),
      if (_result?['reason'] case final String reason) Text(reason),
      if (_result?['health'] case final String health)
        Text('Bridge 健康检查 · $health'),
      if (_result?['buildInfo'] case final Map info)
        Text('候选版本  ${info['webAppVersion']}+${info['webBuildNumber']}'),
      if (_result?['publicVerification'] == 'skipped')
        const Text('已跳过公网静态资源校验'),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SelectableText(
            _error!,
            style: const TextStyle(color: Color(0xffaf321e)),
          ),
        ),
      if (_result != null &&
          _result!.keys.any((k) => k != 'backups' && k != 'backupsError')) ...[
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            tooltip: '复制结果',
            onPressed: () => Clipboard.setData(
              ClipboardData(
                text: const JsonEncoder.withIndent('  ').convert(_result),
              ),
            ),
            icon: const Icon(CupertinoIcons.doc_on_doc),
          ),
        ),
        if (_result!['entries'] is List) ...[
          for (final entry in _result!['entries'] as List)
            ListTile(
              leading: Icon(
                entry['directory'] == true
                    ? CupertinoIcons.folder
                    : CupertinoIcons.doc,
              ),
              title: Text(entry['name'] as String),
              trailing: entry['symlink'] == true
                  ? const Icon(CupertinoIcons.link, size: 16)
                  : null,
              onTap: _busy
                  ? null
                  : () {
                      _remote.text = path.posix.join(
                        _remote.text,
                        entry['name'] as String,
                      );
                      _execute('inspect', '查看');
                    },
            ),
        ] else
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('执行详情'),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  _result!['text'] as String? ??
                      const JsonEncoder.withIndent('  ').convert({
                        for (final e in _result!.entries)
                          if (e.key != 'backups' && e.key != 'backupsError')
                            e.key: e.value,
                      }),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
          ),
      ],
    ],
  );

  bool _isCppet(String root) {
    final project = cppetProjectDirectory(root);
    return project != null &&
        File(
          path.join(project.path, 'script', 'web_release_commands.py'),
        ).existsSync();
  }

  String get _serverEnvironment =>
      _target == CppetTarget.production ? 'production' : 'test';
  bool get _matchesProfile =>
      _profiles.isNotEmpty &&
      _profiles[_profileIndex].environment == _serverEnvironment;
  bool get _projectScriptAllowed {
    if (!_matchesProfile) return true;
    final domain = Uri.tryParse(
      _field('baseUrl').text.trim(),
    )?.host.toLowerCase();
    return _target == CppetTarget.production
        ? {'pet365.net', 'www.pet365.net'}.contains(domain)
        : domain == 'testxps2jq.pet365.net';
  }

  void _clearSelection() {
    _pinnedZip = '';
    _pinnedSha = '';
    _focusBackup = null;
    _error = null;
    _runTarget = null;
    _local.clear();
    _remote.clear();
  }

  void _selectEnvironment(CppetTarget target) {
    if (target == _target || _busy) return;
    try {
      if (_matchesProfile) _retainProfileEdits();
      setState(() {
        _target = target;
        _normalizeToolsTab();
        final i = _profiles.indexWhere(
          (p) => p.environment == _serverEnvironment,
        );
        if (i >= 0) {
          _select(_matchesProfile ? _profileIndex : i);
        } else {
          _password.clear();
          _sudoPassword.clear();
          _clearSelection();
          _invalidate();
        }
        _source = _projectScriptAllowed
            ? _PublishSource.latest
            : _PublishSource.folder;
        _history = false;
      });
    } on Object catch (e) {
      setState(() => _error = '$e');
    }
  }

  void _navigate(_DeskTab dest, {String? recovery}) {
    if (_busy) return;
    if (_desk == _DeskTab.settings && dest != _desk && !_applyDirectories()) {
      return;
    }
    setState(() {
      _desk = dest;
      _error = null;
      _result = null;
      _status = '';
      _steps.clear();
      _progress = null;
      _runTarget = null;
      _candidate = null;
      _candidateProfile = null;
      _expected.clear();
      _snapshot.clear();
      _local.clear();
      _tab = dest == _DeskTab.tools
          ? (_target == CppetTarget.production
                ? _DeployTab.subscription
                : _DeployTab.files)
          : _DeployTab.staticSite;
      _source = _projectScriptAllowed
          ? _PublishSource.latest
          : _PublishSource.folder;
      _pinnedZip = '';
      _pinnedSha = '';
      _history = false;
      _focusBackup = recovery;
    });
  }

  void _normalizeToolsTab() {
    if (_desk == _DeskTab.tools &&
        _target != CppetTarget.production &&
        _tab == _DeployTab.subscription) {
      _tab = _DeployTab.files;
    }
  }

  void _changeTab(_DeployTab tab) {
    if (_tab == tab || _busy) return;
    setState(() {
      _tab = tab;
      _pinnedZip = '';
      _pinnedSha = '';
      _local.clear();
      _error = null;
      _invalidate();
      _status = '';
    });
  }

  void _setBusy(bool value) {
    if (mounted) setState(() => _busy = value);
  }

  String _localDirectory(String value) {
    final expanded = _expandHome(value.trim());
    if (expanded.isEmpty) return '';
    if (!path.isAbsolute(expanded)) {
      throw const FormatException('请选择绝对路径，也可使用 ~/ 开头的路径');
    }
    return path.normalize(expanded);
  }

  bool _applyDirectories({String? chosenProject, String? chosenArtifacts}) {
    try {
      final project = _localDirectory(chosenProject ?? _project.text);
      var artifacts = _localDirectory(
        chosenArtifacts ?? _defaultArtifacts.text,
      );
      if (project != _appliedDirectories.project &&
          artifacts == _appliedDirectories.artifacts) {
        artifacts = '';
      }
      final dirs = (project: project, artifacts: artifacts);
      if (dirs == _appliedDirectories) return true;
      if (project.isNotEmpty && cppetProjectDirectory(project) == null) {
        throw const FormatException(
          '找不到 script/build_web_release.py，请选择仓库根目录或其中的 Flutter 工程目录。',
        );
      }
      if (artifacts.isNotEmpty && File(artifacts).existsSync()) {
        throw const FormatException('产物路径需要是目录。');
      }
      widget.directoryPreferences.write(dirs);
      setState(() {
        _appliedDirectories = dirs;
        _project.text = project;
        _defaultArtifacts.text = artifacts;
        _pinnedZip = '';
        _pinnedSha = '';
        _candidate = null;
        _candidateProfile = null;
        _error = null;
      });
      return true;
    } on Object catch (e) {
      if (mounted) {
        setState(
          () => _error = e is FormatException ? e.message : '保存本机目录失败：$e',
        );
      }
      return false;
    }
  }

  Future<void> _pickSetting(
    TextEditingController controller,
    String label,
  ) async {
    try {
      final p = await _pick(label, folder: true);
      if (!mounted || p == null) return;
      if (identical(controller, _project)) {
        _applyDirectories(chosenProject: p);
      } else {
        _applyDirectories(chosenArtifacts: p);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Widget _settingPath(String label, TextEditingController controller) =>
      MacFieldBlock(
        label: label,
        child: Row(
          children: [
            Expanded(
              child: MacTextField(
                controller: controller,
                placeholder: label,
                enabled: !_busy,
              ),
            ),
            IconButton(
              tooltip: '选择$label',
              icon: const Icon(Icons.folder_open_outlined),
              onPressed: _busy ? null : () => _pickSetting(controller, label),
            ),
          ],
        ),
      );
  Widget _needProfile() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('请为${_target.label}选择服务器连接配置。'),
      if (_target == CppetTarget.production)
        TextButton.icon(
          onPressed: _useCppetProduction,
          icon: const Icon(CupertinoIcons.globe),
          label: const Text('使用 CPPetClient 正式服'),
        ),
      TextButton.icon(
        onPressed: () => _navigate(_DeskTab.settings),
        icon: const Icon(Icons.tune),
        label: const Text('打开环境设置'),
      ),
    ],
  );
  Future<String> _comparePackage(CppetPackagePreview preview) async {
    final profile = _current();
    // Remote comparison is optional. Don't collect an SSH password here
    // just to ask the operator for it again in the deployment terminal.
    if (_authMode == 'password' && _password.text.isEmpty) {
      return '本地 ZIP 已验包。未登录，跳过服务器差异预览；确认后在终端输入一次 SSH 密码。';
    }
    final result = await _service.execute(
      profile: profile,
      action: 'previewFileHashes',
      arguments: {'files': preview.hashes},
      sessionPasswords: _primaryPasswords(),
    );
    final changed = (result['changed'] as List).cast<String>();
    final resolved = result['deploymentPaths'] as Map? ?? profile.values;
    return '配置源站 ${_field("host").text} · ${resolved["staticRoot"]}\n'
        '${result["files"]} 个文件，${changed.length} 项差异，保留服务器独有文件。'
        '${changed.isEmpty ? '' : '\n${changed.take(4).join("、")}${changed.length > 4 ? '…' : ''}'}';
  }

  Widget _script(CppetAction action) => _CppetTask(
    key: ValueKey([action, _target, _appliedDirectories, _pinnedZip].join('/')),
    service: widget.releaseService,
    retainedOutput: action == CppetAction.build ? _lastBuild : null,
    target: _target,
    project: _appliedDirectories.project,
    artifacts: _appliedDirectories.artifacts,
    action: action,
    zip: _pinnedZip,
    digest: _pinnedSha.isEmpty ? null : _pinnedSha,
    compare:
        _matchesProfile &&
            _projectScriptAllowed &&
            _field('host').text.trim().isNotEmpty
        ? _comparePackage
        : null,
    onBusy: _setBusy,
    onChooseProject: () => _pickSetting(_project, '选择本地项目目录'),
    allowStaticPublish: _projectScriptAllowed,
    onPublish: (file, sha, scope) {
      _navigate(_DeskTab.publish);
      setState(() {
        _source = _PublishSource.zip;
        if (scope != CppetBuildScope.staticWeb) {
          _tab = scope == CppetBuildScope.full
              ? _DeployTab.full
              : _DeployTab.bridge;
          _local.text = file;
        }
        _pinnedZip = file;
        _pinnedSha = sha;
      });
    },
    onBackup: (path) => _navigate(_DeskTab.backup, recovery: path),
  );
  Widget _choices<T>(T value, Map<T, String> options, ValueChanged<T> change) =>
      Align(
        alignment: Alignment.centerLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _deskSidebar,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Wrap(
              spacing: 2,
              runSpacing: 2,
              children: [
                for (final entry in options.entries)
                  Semantics(
                    selected: value == entry.key,
                    child: TextButton(
                      onPressed: _busy ? null : () => change(entry.key),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        foregroundColor: value == entry.key
                            ? _deskInk
                            : _deskSecondary,
                        backgroundColor: value == entry.key
                            ? Colors.white
                            : Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: Text(entry.value),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
  Widget _backupBody() {
    if (!_matchesProfile) return _needProfile();
    try {
      final profile = _current(), target = jsonEncode(profile.values);
      return _WebRollbackPage(
        key: ValueKey((_target, target)),
        profile: profile,
        service: _service,
        passwords: () async {
          if (!await _authenticate() || !mounted) return null;
          return _primaryPasswords();
        },
        initialBackups: _backupTarget == target ? _backups : null,
        initialVerifyPublic: _verifyPublic,
        focusPath: _focusBackup,
        onBusy: _setBusy,
        onInventory: (list) {
          _backups = list;
          _backupTarget = list == null ? null : target;
        },
        onRestore: () {
          _candidate = null;
          _candidateProfile = null;
          _expected.clear();
        },
      );
    } on Object catch (e) {
      return Text('$e');
    }
  }

  Widget _pageContent() {
    switch (_desk) {
      case _DeskTab.build:
        if (_matchesProfile &&
            !_projectScriptAllowed &&
            cppetProjectDirectory(_appliedDirectories.project) != null &&
            !_isCppet(_appliedDirectories.project)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('按服务器配置的本地项目构建静态 Web。'),
              _button(
                '本地打包',
                'build',
                Icons.inventory_2_outlined,
                writes: true,
                primary: true,
              ),
            ],
          );
        }
        return _script(CppetAction.build);
      case _DeskTab.publish:
        final native =
            _tab == _DeployTab.bridge ||
            _tab == _DeployTab.full ||
            _source == _PublishSource.folder ||
            !_projectScriptAllowed;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _choices(_tab, {
              _DeployTab.staticSite: '静态 Web',
              _DeployTab.bridge: 'Bridge 程序',
              _DeployTab.full: '整站（Web + Bridge）',
            }, _changeTab),
            const SizedBox(height: 16),
            if (_tab == _DeployTab.staticSite && _projectScriptAllowed) ...[
              MacFieldBlock(
                label: '产物来源',
                child: MacPopupField<_PublishSource>(
                  value: _source,
                  enabled: !_busy,
                  items: const [
                    MacPopupItem(_PublishSource.latest, '当前环境最新包'),
                    MacPopupItem(_PublishSource.zip, '指定本地 ZIP'),
                    MacPopupItem(_PublishSource.auto, '先打包再发布'),
                    MacPopupItem(_PublishSource.folder, '已有构建目录'),
                  ],
                  onChanged: (v) {
                    if (v != null && v != _source) {
                      setState(() {
                        _source = v;
                        _pinnedZip = '';
                        _pinnedSha = '';
                        _error = null;
                        _local.clear();
                        _invalidate();
                        _status = '';
                      });
                    }
                  },
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (native) ...[
              if (_matchesProfile) _operation() else _needProfile(),
            ] else
              _script(switch (_source) {
                _PublishSource.latest => CppetAction.latest,
                _PublishSource.zip => CppetAction.zip,
                _ => CppetAction.auto,
              }),
          ],
        );
      case _DeskTab.backup:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _choices(
              _history,
              {false: '服务器备份', if (_projectScriptAllowed) true: '本地历史版本'},
              (v) {
                if (v != _history) {
                  setState(() {
                    _history = v;
                    _error = null;
                  });
                }
              },
            ),
            const SizedBox(height: 18),
            if (_history && _projectScriptAllowed)
              _script(CppetAction.rollback)
            else
              _backupBody(),
          ],
        );
      case _DeskTab.settings:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _settingPath('打包项目目录', _project),
            const SizedBox(height: 10),
            _settingPath('默认产物目录（留空使用项目默认）', _defaultArtifacts),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.save_outlined),
                onPressed: _busy
                    ? null
                    : () {
                        if (_applyDirectories() && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('本机目录已保存')),
                          );
                        }
                      },
                label: const Text('保存本机目录'),
              ),
            ),
            if ((_matchesProfile
                    ? _profiles[_profileIndex].values['projectRoot']
                    : null)
                case final String legacy
                when _appliedDirectories.project.isEmpty &&
                    path.isAbsolute(legacy) &&
                    cppetProjectDirectory(legacy) != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _applyDirectories(chosenProject: legacy),
                  child: Text('使用原配置中的本机目录 · $legacy'),
                ),
              ),
            const Divider(height: 32),
            const Text(
              '服务器连接',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            _connection(),
          ],
        );
      case _DeskTab.tools:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _choices(_tab, {
              if (_target == CppetTarget.production)
                _DeployTab.subscription: '订阅配置',
              _DeployTab.files: '远程文件',
              _DeployTab.bridge: '重启 Bridge',
            }, _changeTab),
            const SizedBox(height: 16),
            if (_matchesProfile) _operation() else _needProfile(),
          ],
        );
    }
  }

  Widget _menuButton(_DeskTab tab, {bool compact = false}) => Semantics(
    selected: tab == _desk,
    child: TextButton.icon(
      key: ValueKey('desk-${tab.name}'),
      onPressed: _busy ? null : () => _navigate(tab),
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        minimumSize: Size(compact ? 0 : 148, 36),
        backgroundColor: tab == _desk
            ? const Color(0xffdcdde1)
            : Colors.transparent,
        foregroundColor: tab == _desk ? _deskInk : _deskSecondary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: Icon(
        tab.icon,
        size: 18,
        color: tab == _desk && !_busy ? _deskBlue : null,
      ),
      label: Text(
        tab.label,
        style: TextStyle(
          fontWeight: tab == _desk ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    ),
  );
  Future<void> _guide() async {
    final doc = await rootBundle.loadString('assets/web_deploy/README.md');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('工作台使用说明'),
        content: SizedBox(
          width: 680,
          child: SingleChildScrollView(child: SelectableText(doc)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final projectName = _matchesProfile
        ? _profiles[_profileIndex].name
        : (_appliedDirectories.project.isEmpty
              ? '未选择项目'
              : path.basename(_appliedDirectories.project));
    final content = SingleChildScrollView(
      key: ValueKey(_desk),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _desk.label,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  color: _deskInk,
                ),
              ),
              if (_target != CppetTarget.production &&
                  _projectScriptAllowed &&
                  (_desk == _DeskTab.publish || _desk == _DeskTab.backup))
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    '测试与预发布共用站点，切换网页会同时影响普通入口和 /?pre=1。',
                    style: TextStyle(color: Color(0xff83521a)),
                  ),
                ),
              const SizedBox(height: 18),
              _DeskSurface(child: _pageContent()),
              if (_error != null ||
                  _result != null ||
                  _progress != null ||
                  _runTarget != null) ...[
                const SizedBox(height: 14),
                _DeskSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _activity(),
                      if (_result?['backup'] case final String ref)
                        TextButton.icon(
                          icon: const Icon(Icons.restore),
                          label: Text('本次恢复点 · $ref'),
                          onPressed: _busy
                              ? null
                              : () => _navigate(_DeskTab.backup, recovery: ref),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: _deskCanvas,
        appBar: AppBar(
          toolbarHeight: 56,
          centerTitle: false,
          backgroundColor: const Color(0xfffafafa),
          surfaceTintColor: Colors.transparent,
          foregroundColor: _deskInk,
          elevation: 0,
          scrolledUnderElevation: 0,
          shape: const Border(bottom: BorderSide(color: _deskLine)),
          titleSpacing: 12,
          title: Row(
            children: [
              const Flexible(
                child: Text(
                  '发布工作台',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 760) ...[
                const SizedBox(width: 14),
                const SizedBox(
                  height: 18,
                  child: VerticalDivider(color: _deskLine),
                ),
                const SizedBox(width: 12),
                const Icon(
                  CupertinoIcons.folder,
                  size: 16,
                  color: _deskSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Tooltip(
                    message: projectName,
                    child: Text(
                      projectName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: _deskSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            SizedBox(
              width: 134,
              child: Center(
                child: MacPopupField<CppetTarget>(
                  value: _target,
                  enabled: !_busy,
                  items: [
                    for (final t in CppetTarget.values)
                      MacPopupItem(t, t.label),
                  ],
                  onChanged: (v) {
                    if (v != null) _selectEnvironment(v);
                  },
                ),
              ),
            ),
            IconButton(
              tooltip: '工作台使用说明',
              onPressed: _guide,
              icon: const Icon(CupertinoIcons.question_circle, size: 19),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, c) {
            final compact = c.maxWidth < 680;
            if (compact) {
              return Column(
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final t in _DeskTab.values)
                          _menuButton(t, compact: true),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: _deskLine),
                  Expanded(child: content),
                ],
              );
            }
            return Row(
              children: [
                Container(
                  width: 172,
                  color: _deskSidebar,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      for (final t in _DeskTab.values.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: _menuButton(t),
                        ),
                      const Spacer(),
                      for (final t in _DeskTab.values.skip(3)) _menuButton(t),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1, color: _deskLine),
                Expanded(child: content),
              ],
            );
          },
        ),
      ),
    );
  }
}
