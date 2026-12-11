part of '../main.dart';

enum _BackupType {
  staticSite('static', '仅静态网页', CupertinoIcons.globe),
  bridge('bridge', '仅 Bridge 后端', Icons.dns_outlined),
  full('full', '整站备份', CupertinoIcons.archivebox);

  const _BackupType(this.kind, this.label, this.icon);
  final String kind;
  final String label;
  final IconData icon;

  String get restoreLabel => switch (this) {
    _BackupType.staticSite => '回滚静态网页',
    _BackupType.bridge => '回滚并重启 Bridge',
    _BackupType.full => '回滚整站并重启 Bridge',
  };
}

class _PublicResourceSwitch extends StatelessWidget {
  const _PublicResourceSwitch({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    contentPadding: EdgeInsets.zero,
    title: const Text('校验公网静态资源'),
    subtitle: const Text('从站点域名核对首页、启动脚本、主包和版本文件。'),
    value: value,
    onChanged: onChanged,
  );
}

class _WebRollbackPage extends StatefulWidget {
  const _WebRollbackPage({
    super.key,
    required this.profile,
    required this.onBusy,
    this.focusPath,
    required this.service,
    required this.passwords,
    required this.initialBackups,
    required this.onInventory,
    required this.onRestore,
    required this.initialVerifyPublic,
  });
  final WebDeploymentProfile profile;
  final ValueChanged<bool> onBusy;
  final String? focusPath;
  final WebDeployService service;
  final Future<Map<String, String>?> Function() passwords;
  final List<Map<String, dynamic>>? initialBackups;
  final ValueChanged<List<Map<String, dynamic>>?> onInventory;
  final VoidCallback onRestore;
  final bool initialVerifyPublic;

  @override
  State<_WebRollbackPage> createState() => _WebRollbackPageState();
}

class _WebRollbackPageState extends State<_WebRollbackPage> {
  _BackupType? _expandedType;
  late bool _verifyPublic = widget.initialVerifyPublic;
  late List<Map<String, dynamic>> _entries = widget.initialBackups ?? [];
  late bool _loaded = widget.initialBackups != null;
  bool _busy = false;
  bool _awaitingConfirmation = false;
  String _status = '';
  bool _attention = false;
  WebDeployProgress? _progress;
  Map<String, dynamic>? _receipt;

  Future<bool> _confirm(Map<String, dynamic>? row) async {
    final p = widget.profile.values;
    final ssh = p['ssh'] as Map;
    final create = row == null;
    final kind = row == null
        ? _BackupType.full
        : _BackupType.values.firstWhere((type) => type.kind == row['kind']);
    return await showCupertinoDialog<bool>(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: Text(create ? '创建整站备份' : kind.restoreLabel),
            content: Text(
              [
                '${widget.profile.name} · ${widget.profile.environment}',
                "${ssh['user']}@${ssh['host']}:${ssh['port']}",
                if (row != null) "备份：${row['path']}",
                if (kind != _BackupType.bridge)
                  "静态目录：${p['staticRoot'].toString().isEmpty && p['preset'] == 'cppetProduction' ? '正式站 Nginx 当前生效目录' : p['staticRoot']}",
                if (kind != _BackupType.staticSite)
                  "Bridge 程序：${p['bridgeFile']}",
                if (create) "归档位置：${p['backupRoot']}",
                if (!create) '执行前会备份当前版本。',
                if (!create && kind != _BackupType.staticSite)
                  '恢复程序后将重启 Bridge 并检查健康状态。',
              ].join('\n'),
            ),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              CupertinoDialogAction(
                isDestructiveAction: !create,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(create ? '创建备份' : '确认执行'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _run(
    String action,
    String label, {
    Map<String, dynamic>? row,
  }) async {
    if (_busy || _awaitingConfirmation) return;
    final readOnly = action == 'listBackups';
    _awaitingConfirmation = true;
    try {
      if (!readOnly && !await _confirm(row)) return;
      if (!mounted) return;
      final passwords = await widget.passwords();
      if (passwords == null || !mounted) return;
      widget.onBusy(true);
      setState(() {
        _busy = true;
        _status = '$label…';
        _attention = false;
        _progress = null;
        _receipt = null;
      });
      if (action == 'restoreBackup') widget.onRestore();
      final result = await widget.service.execute(
        profile: widget.profile,
        action: action,
        sessionPasswords: passwords,
        arguments: {
          'includeBackupInventory': false,
          if (row != null) ...{
            for (final key in ['kind', 'name', 'revision']) key: row[key],
            'verifyPublicResources': _verifyPublic,
          },
        },
        onProgress: (event) {
          if (mounted) setState(() => _progress = event);
        },
      );
      if (!mounted) return;
      final list = (result['backups'] as List?)?.cast<Map<String, dynamic>>();
      widget.onInventory(list);
      setState(() {
        _loaded = list != null;
        _entries = list ?? [];
        if (readOnly && widget.focusPath != null && _expandedType == null) {
          final entry = _entries
              .where((e) => e['path'] == widget.focusPath)
              .firstOrNull;
          if (entry != null) {
            _expandedType = _BackupType.values
                .where((t) => t.kind == entry['kind'])
                .firstOrNull;
          }
        }
        _progress = null;
        _receipt = readOnly ? null : result;
        _attention =
            result['status'] == 'needs-attention' ||
            result['backupsError'] != null;
        _status = [
          if (!readOnly)
            result['status'] == 'needs-attention'
                ? '$label已执行，校验待处理'
                : '$label完成',
          if (result['publicVerification'] == 'skipped') '已跳过公网静态资源校验',
          if (result['backupsError'] != null) result['backupsError'] as String,
        ].join(' · ');
      });
    } on Object catch (e) {
      if (mounted) {
        widget.onInventory(null);
        setState(() {
          _loaded = false;
          _entries = [];
          _status = '$label失败：$e';
          _attention = true;
          _progress = null;
        });
      }
    } finally {
      _awaitingConfirmation = false;
      if (mounted) {
        setState(() => _busy = false);
        widget.onBusy(false);
      }
    }
  }

  Widget _backupDrawer(_BackupType type) {
    final expanded = _expandedType == type;
    final rows = _entries.where((e) => e['kind'] == type.kind).toList();
    void toggle() => setState(() => _expandedType = expanded ? null : type);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        clipBehavior: Clip.antiAlias,
        color: expanded ? const Color(0xfff5f8fd) : const Color(0xfff8f9fb),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(
            color: expanded ? const Color(0xffb1c9e9) : const Color(0xffe0e5ec),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: expanded,
              button: true,
              child: ListTile(
                leading: Icon(type.icon, color: const Color(0xff3568a1)),
                title: Text(
                  '${type.label} · ${rows.length}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: AnimatedRotation(
                  turns: expanded ? .25 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: const Icon(CupertinoIcons.chevron_right, size: 16),
                ),
                onTap: toggle,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 160),
              alignment: Alignment.topCenter,
              child: !expanded
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (type != _BackupType.bridge)
                            _PublicResourceSwitch(
                              value: _verifyPublic,
                              onChanged: _busy
                                  ? null
                                  : (value) =>
                                        setState(() => _verifyPublic = value),
                            ),
                          if (rows.isEmpty && !_busy && !_attention)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Text(switch (type) {
                                _BackupType.staticSite => '暂无静态网页备份',
                                _BackupType.bridge => '暂无 Bridge 后端备份',
                                _BackupType.full => '暂无同时包含静态网页和 Bridge 的整站备份',
                              }),
                            ),
                          for (final b in rows) ...[
                            const Divider(height: 1),
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 4,
                              ),
                              enabled: !_busy,
                              leading: Icon(
                                type.icon,
                                color: const Color(0xff44729e),
                              ),
                              title: Text(
                                b['name'] as String,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  b['path'] as String,
                                  [
                                    DateTime.fromMillisecondsSinceEpoch(
                                      (b['modified'] as int) * 1000,
                                    ).toLocal().toString().split('.').first,
                                    if (b['bytes'] case final int size)
                                      '${(size / 1048576).toStringAsFixed(2)} MiB',
                                  ].join(' · '),
                                ].join('\n'),
                              ),
                              trailing: const Icon(
                                CupertinoIcons.chevron_forward,
                                size: 16,
                              ),
                              onTap: _busy
                                  ? null
                                  : () => _run(
                                      'restoreBackup',
                                      type.restoreLabel,
                                      row: b,
                                    ),
                            ),
                          ],

                          if (rows.length > 6)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: toggle,
                                icon: const Icon(
                                  CupertinoIcons.chevron_up,
                                  size: 14,
                                ),
                                label: const Text('收起列表'),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.profile;
    final ssh = target.values['ssh'] as Map;
    final host = ssh['host'] as String? ?? '';
    final user = ssh['user'] as String? ?? '';
    final directory = target.values['backupRoot'] as String? ?? '';
    final location = [
      if (host.isNotEmpty) user.isEmpty ? host : '$user@$host',
      if (directory.isNotEmpty) directory,
    ].join('  ·  ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(location, style: Theme.of(context).textTheme.bodySmall),
            Wrap(
              children: [
                MacButton(
                  label: '创建整站备份',
                  icon: Icons.add_box_outlined,
                  filled: true,
                  onPressed: _busy
                      ? null
                      : () => _run('createFullBackup', '创建整站备份'),
                ),
                MacButton(
                  label: _loaded ? '刷新备份' : '读取服务器备份',
                  icon: Icons.refresh,
                  onPressed: _busy
                      ? null
                      : () => _run('listBackups', '读取服务器备份'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_busy) LinearProgressIndicator(value: _progress?.fraction),
        if (_status.isNotEmpty || (_busy && _progress != null))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SelectableText(
              _busy && _progress != null ? _progress!.description : _status,
              style: TextStyle(
                color: _attention ? const Color(0xffa64211) : null,
              ),
            ),
          ),
        if (_receipt case final receipt?)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('操作详情'),
            children: [
              SelectableText(
                const JsonEncoder.withIndent('  ').convert({
                  for (final e in receipt.entries)
                    if (e.key != 'backups') e.key: e.value,
                }),
              ),
            ],
          ),
        if (_loaded)
          for (final type in _BackupType.values) _backupDrawer(type),
      ],
    );
  }
}
