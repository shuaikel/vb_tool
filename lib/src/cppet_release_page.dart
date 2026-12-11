part of '../main.dart';

class _CppetTaskOutput {
  String status = '', log = '', stage = '';
  Map<String, dynamic>? built;
  CppetBuildProgress? progress;
  CppetBuildScope? scope;
  CppetTarget? target;
  String? project;
  String? restorePoint;
  bool logExpanded = false;

  void reset(String message) {
    status = message;
    log = '';
    stage = '';
    built = null;
    progress = null;
    restorePoint = null;
  }

  List<String> get steps => [
    'prepare',
    if (scope != CppetBuildScope.bridge) ...[
      if (target == CppetTarget.production) 'reserve',
      'compile',
      'assets',
      'compress',
      'metadata',
      'webZip',
      'webVerify',
      'webFinalize',
    ],
    if (scope == CppetBuildScope.full) 'assembleFull',
    if (scope == CppetBuildScope.bridge) 'assembleBridge',
    if (scope != CppetBuildScope.staticWeb) ...[
      'packageManifest',
      'packageZip',
      'packageVerify',
      'packageFinalize',
    ],
  ];
}

class _CppetTask extends StatefulWidget {
  const _CppetTask({
    super.key,
    required this.target,
    required this.action,
    required this.project,
    required this.artifacts,
    required this.onBusy,
    required this.onChooseProject,
    required this.onPublish,
    required this.allowStaticPublish,
    required this.onBackup,
    required this.service,
    this.zip = '',
    this.digest,
    this.compare,
    this.retainedOutput,
  });
  final CppetTarget target;
  final CppetAction action;
  final String project, artifacts, zip;
  final String? digest;
  final Future<String> Function(CppetPackagePreview preview)? compare;
  final ValueChanged<bool> onBusy;
  final VoidCallback onChooseProject;
  final bool allowStaticPublish;
  final void Function(String path, String sha256, CppetBuildScope scope)
  onPublish;
  final ValueChanged<String> onBackup;
  final CppetReleaseService service;
  final _CppetTaskOutput? retainedOutput;

  @override
  State<_CppetTask> createState() => _CppetTaskState();
}

class _CppetTaskState extends State<_CppetTask> {
  late final _zip = TextEditingController(text: widget.zip);
  final _version = TextEditingController(), _info = TextEditingController();
  final _webVersion = TextEditingController(),
      _buildNumber = TextEditingController();
  var _manualVersion = false;
  late final _artifacts = TextEditingController(text: widget.artifacts);
  var _scope = CppetBuildScope.staticWeb;
  var _busy = false;
  var _confirming = false;
  late final _output = widget.retainedOutput ?? _CppetTaskOutput();
  CppetBuildCancellation? _cancellation;
  bool get _build => widget.action == CppetAction.build;
  bool get _rollback => widget.action == CppetAction.rollback;
  bool get _choose => _rollback || widget.action == CppetAction.zip;
  bool get _canSetVersion =>
      widget.target == CppetTarget.production &&
      (_build && _scope != CppetBuildScope.bridge ||
          widget.action == CppetAction.auto);
  bool get _fixedVersion => _canSetVersion && _manualVersion;
  String get _domain => widget.target == CppetTarget.production
      ? 'pet365.net'
      : 'testxps2jq.pet365.net';
  @override
  void dispose() {
    _cancellation?.cancel();
    for (final c in [
      _zip,
      _version,
      _info,
      _artifacts,
      _webVersion,
      _buildNumber,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _selectVersionMode(bool manual) {
    if (manual && _webVersion.text.isEmpty) {
      final root = cppetProjectDirectory(widget.project);
      if (root != null) {
        try {
          final config = jsonDecode(
            File(
              path.join(root.path, 'config', 'web.version.json'),
            ).readAsStringSync(),
          );
          if (config is Map && config['version'] is String)
            _webVersion.text = config['version'] as String;
        } on FormatException {
          // Leave the input editable when the selected checkout has no valid default.
        } on FileSystemException {
          // Older checkouts may not have a Web version config.
        }
      }
    }
    setState(() => _manualVersion = manual);
  }

  Widget _path(
    String label,
    TextEditingController c, {
    bool folder = false,
  }) => MacFieldBlock(
    label: label,
    child: Row(
      children: [
        Expanded(
          child: MacTextField(
            controller: c,
            placeholder: label,
            enabled: !_busy,
          ),
        ),
        IconButton(
          tooltip: '选择$label',
          icon: const Icon(Icons.folder_open_outlined),
          onPressed: _busy
              ? null
              : () async {
                  try {
                    final result = await Process.run('/usr/bin/osascript', [
                      '-e',
                      folder
                          ? folderPickerScript(label)
                          : 'POSIX path of (choose file with prompt ${jsonEncode(label)})',
                    ]);
                    if (mounted && result.exitCode == 0) {
                      setState(
                        () => c.text = result.stdout.toString().trimRight(),
                      );
                    }
                  } on Object catch (e) {
                    if (mounted) setState(() => _output.status = '$e');
                  }
                },
        ),
      ],
    ),
  );

  void _update(String tail) {
    if (!mounted) return;
    final lines = const LineSplitter().convert(tail);
    final last = lines
        .where((s) => s.trim().isNotEmpty && !s.startsWith('{'))
        .lastOrNull;
    setState(() {
      _output.log = tail;
      if (last != null) _output.stage = last;
      for (final line in lines) {
        if (line.startsWith('回滚目录 ')) {
          _output.restorePoint = line.substring('回滚目录 '.length).trim();
        }
        if (_build && line.startsWith('{')) {
          try {
            final value = jsonDecode(line);
            if (value is Map<String, dynamic> &&
                value['archive'] is String &&
                value['sha256'] is String) {
              _output.built = value;
            }
          } on FormatException {
            continue;
          }
        }
      }
    });
  }

  Future<bool> _confirm(
    CppetPackagePreview? preview,
    String? comparison,
  ) async {
    final label = _build
        ? '确认打包'
        : _rollback
        ? '回滚到${widget.target.label}'
        : '发布到${widget.target.label}';
    return await showCupertinoDialog<bool>(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: Text(
              _build
                  ? '预留正式 Web 版本'
                  : _rollback
                  ? '核对历史版本'
                  : '核对本次发布',
            ),
            content: Text(
              [
                '${widget.target.label} · $_domain',
                if (_build) '将预留正式 Web 版本并构建${_scope.label}。',
                if (_canSetVersion)
                  _fixedVersion
                      ? 'Version ${_webVersion.text.trim()} · Build ${_buildNumber.text.trim().isEmpty ? '自动分配（重打取该版本最大 Build + 1）' : _buildNumber.text.trim()}'
                      : '自动分配下一版本和 Build。',
                if (preview != null) ...[
                  '${preview.version} · ${preview.files} 个文件',
                  preview.archive,
                  'SHA-256 ${preview.sha256}',
                  comparison ?? '本机验包通过。设置对应环境的服务器连接后，可在此预览源站差异。',
                ],
                if (widget.action == CppetAction.auto)
                  '从当前本地源码构建，并发布本次新生成的静态 ZIP。',
                if (!_build && widget.target != CppetTarget.production)
                  '测试首页与 /?pre=1 共用静态文件。',
              ].join('\n'),
            ),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(label),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _run() async {
    if (_busy) return;
    widget.onBusy(true);
    setState(() {
      _busy = true;
      if (!_build) _output.reset('核对本次操作');
    });
    try {
      final req = CppetReleaseRequest(
        project: widget.project,
        target: widget.target,
        action: widget.action,
        scope: _scope,
        zip: _choose ? _zip.text.trim() : '',
        version: _version.text.trim(),
        webVersion: _fixedVersion ? _webVersion.text.trim() : null,
        webBuildNumber: _fixedVersion ? _buildNumber.text.trim() : null,
        artifacts: _artifacts.text.trim(),
        buildInfo: _choose ? _info.text.trim() : '',
      );
      var args = req.arguments();
      CppetPackagePreview? preview;
      String? comparison;
      if (!_build && widget.action != CppetAction.auto) {
        setState(() => _output.stage = '正在本地选择并校验静态 ZIP…');
        preview = await widget.service.preview(
          args,
          expectedDigest: req.zip == widget.zip ? widget.digest : null,
        );
        if (!mounted) return;
        if (widget.compare != null && preview.hashes.isNotEmpty) {
          setState(() => _output.stage = '正在核对服务器文件差异…');
          comparison = await widget.compare!(preview);
        }
        // Bind both the archive and its bytes even when another "latest" build appears.
        final idx = args.indexOf('--zip');
        if (idx >= 0) {
          args[idx + 1] = preview.archive;
        } else {
          args.addAll(['--zip', preview.archive]);
        }
        args.addAll(['--sha256', preview.sha256]);
      }
      if (!mounted) return;
      final confirm =
          !_build ||
          (widget.target == CppetTarget.production &&
              _scope != CppetBuildScope.bridge);
      if (confirm) {
        setState(() => _confirming = true);
        final accepted = await _confirm(preview, comparison);
        if (!mounted) return;
        setState(() => _confirming = false);
        if (!accepted) {
          if (!_build) setState(() => _output.reset(''));
          return;
        }
      }
      final cancellation = _build ? CppetBuildCancellation() : null;
      setState(() {
        _cancellation = cancellation;
        _output.reset(
          _build ? '正在构建${_scope.label}' : '正在执行，SSH 或 sudo 认证请在终端中完成',
        );
        if (_build) {
          _output.scope = _scope;
          _output.target = widget.target;
          _output.project = widget.project;
          _output.progress = const CppetBuildProgress('prepare');
        }
      });
      final code = await widget.service.run(
        args,
        _update,
        cancellation: cancellation,
        onProgress: (event) {
          if (mounted) setState(() => _output.progress = event);
        },
      );
      if (mounted) {
        setState(() {
          _output.status = code == 0
              ? (_build
                    ? '本地打包完成'
                    : _rollback
                    ? '版本回滚完成'
                    : '发布完成')
              : (_build
                    ? (code == 130 && cancellation?.requested == true
                          ? '打包已取消'
                          : '打包失败（退出码 $code）')
                    : '执行未完成（退出码 $code），请核对终端回执与站点状态');
          if (code != 0) _output.built = null;
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _output.built = null;
          _output.status = e is FormatException ? e.message : e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _cancellation = null;
        });
        widget.onBusy(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final noProject = widget.project.trim().isEmpty;
    final noScript =
        !noProject && cppetProjectDirectory(widget.project) == null;
    final archive = _output.built?['archive'] as String?,
        sha = _output.built?['sha256'] as String?;
    final progress = _output.progress;
    final steps = _output.steps;
    final step = progress == null ? -1 : steps.indexOf(progress.stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (noProject || noScript)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : widget.onChooseProject,
              icon: const Icon(Icons.folder_open_outlined),
              label: Text(noProject ? '选择本地项目目录' : '原项目目录已移动或缺少发布脚本，重新选择'),
            ),
          )
        else
          Row(
            children: [
              const Icon(Icons.folder_outlined, size: 17),
              const SizedBox(width: 8),
              Expanded(
                child: Tooltip(
                  message: widget.project,
                  child: Text(
                    widget.project,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              IconButton(
                tooltip: '切换本地项目目录',
                onPressed: _busy ? null : widget.onChooseProject,
                icon: const Icon(Icons.drive_file_move_outline, size: 19),
              ),
            ],
          ),
        const SizedBox(height: 10),
        if (_build) ...[
          const Text(
            '打包范围',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final width = c.maxWidth >= 510
                  ? (c.maxWidth - 20) / 3
                  : c.maxWidth;
              return Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final scope in CppetBuildScope.values)
                    SizedBox(
                      width: width,
                      child: _ScopeCard(
                        scope,
                        _scope == scope,
                        _busy ? null : () => setState(() => _scope = scope),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Text(switch (_scope) {
            CppetBuildScope.staticWeb => 'Flutter Web 页面、静态资源和构建信息',
            CppetBuildScope.bridge => 'Bridge 程序、Python 依赖、公开配置和部署模板',
            CppetBuildScope.full => '同一个 ZIP 内包含 web/ 静态网页和 backend/ 后端。',
          }),
        ],
        if (_canSetVersion) ...[
          const SizedBox(height: 12),
          MacFieldBlock(
            label: '正式 Web 版本',
            child: MacPopupField<bool>(
              value: _manualVersion,
              enabled: !_busy,
              items: const [
                MacPopupItem(false, '自动生成下一版本'),
                MacPopupItem(true, '重打或指定版本'),
              ],
              onChanged: (v) {
                if (v != null) _selectVersionMode(v);
              },
            ),
          ),
          if (_manualVersion) ...[
            MacFieldBlock(
              label: 'Version',
              child: MacTextField(
                controller: _webVersion,
                enabled: !_busy,
                placeholder: '例如 1.1.0',
              ),
            ),
            MacFieldBlock(
              label: 'Build（可选）',
              child: MacTextField(
                controller: _buildNumber,
                enabled: !_busy,
                placeholder: '留空自动分配',
              ),
            ),
            const Text('重打已有版本时，Build 默认为该版本最大 Build + 1。'),
          ] else
            const Text('版本逢十进位，例如 1.0.9 → 1.1.0；自动跳过含 4 的版本。'),
        ],
        if (_rollback)
          MacFieldBlock(
            label: '目标版本',
            child: MacTextField(
              controller: _version,
              enabled: !_busy,
              placeholder: 'X.Y.Z 或 X.Y.Z+构建号',
            ),
          ),
        if (_choose) _path(_rollback ? '本地 ZIP（可选）' : '本地 ZIP', _zip),
        ExpansionTile(
          title: const Text('产物路径选项'),
          tilePadding: EdgeInsets.zero,
          children: [
            _path('构建产物目录（可选）', _artifacts, folder: true),
            if (_choose) _path('纯静态包的 build-info.json（可选）', _info),
          ],
        ),
        if (!_build) Text('目标站点  $_domain · 校验源站与公网静态资源'),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 8,
            children: [
              if (_build)
                OutlinedButton.icon(
                  onPressed: switch (_cancellation) {
                    final cancellation? when !cancellation.requested =>
                      () => setState(() {
                        cancellation.cancel();
                        _output.status = '正在取消打包…';
                      }),
                    _ => null,
                  },
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('取消打包'),
                ),
              MacButton(
                label: _build
                    ? '开始打包'
                    : _rollback
                    ? '核对历史版本'
                    : widget.action == CppetAction.auto
                    ? '核对打包与发布'
                    : '预览发布',
                icon: _build
                    ? Icons.inventory_2_outlined
                    : Icons.fact_check_outlined,
                filled: true,
                onPressed: _busy || noProject || noScript ? null : _run,
              ),
            ],
          ),
        ),
        if (_output.status.isNotEmpty) ...[
          const Divider(height: 26),
          Text(
            _output.status,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (_output.scope case final scope?)
            Text('${_output.target!.label} · ${scope.label}'),
        ],
        if (_busy && !_confirming) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            color: _deskBlue,
            backgroundColor: _deskLine,
            borderRadius: BorderRadius.circular(4),
            value: _build ? progress?.fraction : _uploadFraction(_output.stage),
          ),
          if (_build && _cancellation?.requested != true && progress != null)
            Text(
              step < 0
                  ? progress.message
                  : '步骤 ${step + 1}/${steps.length} · ${progress.message}',
            ),
        ],
        if (_output.stage.isNotEmpty && (_busy || !_build))
          Text(_output.stage, maxLines: 3, overflow: TextOverflow.ellipsis),
        if (!_busy && archive != null && sha != null) ...[
          if (_output.built?['webAppVersion'] != null &&
              _output.built?['webBuildNumber'] != null)
            SelectableText(
              'Version ${_output.built!['webAppVersion']} · Build ${_output.built!['webBuildNumber']}',
            ),
          SelectableText(archive),
          SelectableText('SHA-256  $sha'),
          Wrap(
            children: [
              TextButton.icon(
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('在 Finder 中显示'),
                onPressed: () async {
                  final r = await Process.run('/usr/bin/open', ['-R', archive]);
                  if (mounted && r.exitCode != 0) {
                    setState(() => _output.status = '无法在 Finder 中显示产物');
                  }
                },
              ),
              if (_output.target == widget.target &&
                  _output.project == widget.project &&
                  (_output.scope != CppetBuildScope.staticWeb ||
                      widget.allowStaticPublish))
                TextButton.icon(
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('用此包发布'),
                  onPressed: () =>
                      widget.onPublish(archive, sha, _output.scope!),
                ),
            ],
          ),
        ],
        if (!_busy && _output.restorePoint != null)
          TextButton.icon(
            icon: const Icon(Icons.restore),
            label: Text('本次恢复点 · ${_output.restorePoint}'),
            onPressed: () => widget.onBackup(_output.restorePoint!),
          ),
        if (_output.log.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: _build && _output.logExpanded,
            onExpansionChanged: _build
                ? (expanded) => _output.logExpanded = expanded
                : null,
            title: Text(_build ? '最近一次打包日志' : '执行日志'),
            children: [
              Container(
                alignment: Alignment.topLeft,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _deskCanvas,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: SelectableText(
                  _output.log,
                  style: const TextStyle(
                    fontFamily: 'Menlo',
                    fontSize: 12,
                    height: 1.45,
                    color: _deskInk,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  double? _uploadFraction(String s) {
    final m = RegExp(r'^上传 ZIP\s+(\d+)%').firstMatch(s);
    return m == null ? null : int.parse(m[1]!) / 100;
  }
}
