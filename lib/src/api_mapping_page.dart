part of '../main.dart';

class ApiMappingPage extends StatefulWidget {
  const ApiMappingPage({super.key, this.service});

  final ApiMappingService? service;

  @override
  State<ApiMappingPage> createState() => _ApiMappingPageState();
}

class _ApiMappingPageState extends State<ApiMappingPage> {
  late final ApiMappingService _service;
  final _projectController = TextEditingController();
  final _appController = TextEditingController(text: 'ailisten');
  final _versionController = TextEditingController(text: '1.0.0');
  final _appKeyController = TextEditingController();
  final _dartOutputController = TextEditingController(
    text: 'lib/network/networkDefine.g.dart',
  );
  final _classPrefixController = TextEditingController(text: 'LA');
  final _classSuffixController = TextEditingController(text: 'Interface');
  final _mappedNameMemberController = TextEditingController(
    text: 'interfaceName',
  );
  final _sensorPrefixController = TextEditingController(text: 'LA');
  final _sensorOutputController = TextEditingController(
    text: 'lib/sensor/sensorDefine.g.dart',
  );
  final _sensorEventClassController = TextEditingController(
    text: 'LASensorEvents',
  );
  final _sensorEventPropertyClassController = TextEditingController(
    text: 'LASensorEventProperties',
  );
  final _sensorUserPropertyClassController = TextEditingController(
    text: 'LASensorUserProperties',
  );
  final _backendPrefixController = TextEditingController(text: 'LA');
  final _backendOutputController = TextEditingController(
    text: 'lib/track/trackDefine.g.dart',
  );
  final _backendEventClassController = TextEditingController(
    text: 'LABackendTrackEvents',
  );
  final _parameterTemplateController = TextEditingController();
  final _sensorTemplateController = TextEditingController();
  final _backendTemplateController = TextEditingController();
  final _endpointController = TextEditingController();
  final _contractFilterController = TextEditingController();

  Timer? _endpointRefreshTimer;
  bool _isWorking = false;
  bool _isLoadingContracts = true;
  bool _isLoadingEndpointDetails = false;
  _ApiMappingWorkspaceMode _workspaceMode =
      _ApiMappingWorkspaceMode.projectEndpoints;
  _ApiMappingProjectConfigurationSection _projectConfigurationSection =
      _ApiMappingProjectConfigurationSection.project;
  ApiMappingOperationResult? _result;
  String? _error;
  String? _endpointDetailError;
  String? _loadedConfigProjectRoot;
  String? _selectedEndpointIdentity;
  List<ApiMappingContractOption> _contracts =
      const <ApiMappingContractOption>[];
  List<ApiMappingParameterDetail> _customParameters =
      const <ApiMappingParameterDetail>[];
  List<ApiMappingEndpointDetail> _endpointDetails =
      const <ApiMappingEndpointDetail>[];

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ApiMappingService();
    _loadContracts();
    _classPrefixController.addListener(_syncDefaultClassNames);
    _projectController.addListener(_clearLoadedConfigWhenProjectChanges);
    _contractFilterController.addListener(_refreshContractFilter);
    _endpointController.addListener(_scheduleEndpointDetailsRefresh);
  }

  @override
  void dispose() {
    _classPrefixController.removeListener(_syncDefaultClassNames);
    _projectController.removeListener(_clearLoadedConfigWhenProjectChanges);
    _contractFilterController.removeListener(_refreshContractFilter);
    _endpointController.removeListener(_scheduleEndpointDetailsRefresh);
    _endpointRefreshTimer?.cancel();
    _projectController.dispose();
    _appController.dispose();
    _versionController.dispose();
    _appKeyController.dispose();
    _dartOutputController.dispose();
    _classPrefixController.dispose();
    _classSuffixController.dispose();
    _mappedNameMemberController.dispose();
    _sensorPrefixController.dispose();
    _sensorOutputController.dispose();
    _sensorEventClassController.dispose();
    _sensorEventPropertyClassController.dispose();
    _sensorUserPropertyClassController.dispose();
    _backendPrefixController.dispose();
    _backendOutputController.dispose();
    _backendEventClassController.dispose();
    _parameterTemplateController.dispose();
    _sensorTemplateController.dispose();
    _backendTemplateController.dispose();
    _endpointController.dispose();
    _contractFilterController.dispose();
    super.dispose();
  }

  void _refreshContractFilter() {
    if (mounted) setState(() {});
  }

  void _scheduleEndpointDetailsRefresh() {
    _endpointRefreshTimer?.cancel();
    _endpointRefreshTimer = Timer(
      const Duration(milliseconds: 250),
      _loadEndpointDetailsFromText,
    );
  }

  Future<void> _loadEndpointDetailsFromText() async {
    final text = _endpointController.text;
    if (text.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        _endpointDetails = const <ApiMappingEndpointDetail>[];
        _endpointDetailError = null;
        _isLoadingEndpointDetails = false;
      });
      return;
    }
    List<ApiMappingEndpointInput> endpoints;
    try {
      endpoints = parseApiMappingEndpoints(text);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _endpointDetailError = error.toString();
        _endpointDetails = const <ApiMappingEndpointDetail>[];
        _isLoadingEndpointDetails = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _isLoadingEndpointDetails = true;
      _endpointDetailError = null;
    });
    final details = await _service.loadEndpointDetails(
      endpoints,
      _customParameters,
    );
    if (!mounted) return;
    final selectedStillExists = details.any(
      (detail) => _endpointIdentity(detail.input) == _selectedEndpointIdentity,
    );
    setState(() {
      _endpointDetails = details;
      if (!selectedStillExists) {
        _selectedEndpointIdentity = details.isEmpty
            ? null
            : _endpointIdentity(details.first.input);
      }
      _isLoadingEndpointDetails = false;
    });
  }

  void _clearLoadedConfigWhenProjectChanges() {
    final current = _projectController.text.trim();
    if (_loadedConfigProjectRoot != null &&
        _loadedConfigProjectRoot != current) {
      _loadedConfigProjectRoot = null;
    }
  }

  void _syncDefaultClassNames() {
    final prefix = _classPrefixController.text.trim();
    if (prefix.isEmpty) return;
    if (_sensorEventClassController.text.trim().isEmpty) {
      _sensorEventClassController.text = '${prefix}SensorEvents';
    }
    if (_sensorEventPropertyClassController.text.trim().isEmpty) {
      _sensorEventPropertyClassController.text =
          '${prefix}SensorEventProperties';
    }
    if (_sensorUserPropertyClassController.text.trim().isEmpty) {
      _sensorUserPropertyClassController.text = '${prefix}SensorUserProperties';
    }
    if (_backendEventClassController.text.trim().isEmpty) {
      _backendEventClassController.text = '${prefix}BackendTrackEvents';
    }
  }

  Future<void> _loadContracts() async {
    try {
      final contracts = await _service.listBundledContracts();
      if (!mounted) return;
      setState(() {
        _contracts = contracts;
        _isLoadingContracts = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isLoadingContracts = false;
      });
    }
  }

  Future<void> _chooseProject() async {
    final path = await _pickPath(folderPickerScript('选择 Flutter 项目目录'));
    if (path == null) return;
    setState(() {
      _projectController.text = path;
      _error = null;
    });
    await _loadProjectConfig();
  }

  Future<void> _chooseTemplate(
    TextEditingController controller,
    String prompt,
  ) async {
    final path = await _pickPath(
      'POSIX path of (choose file with prompt "$prompt")',
    );
    if (path == null) return;
    setState(() {
      controller.text = path;
      _error = null;
    });
  }

  Future<void> _refreshContractsFromGitRepository() async {
    if (_isWorking) return;
    setState(() {
      _isWorking = true;
      _error = null;
      _result = null;
    });
    try {
      final update = await _service.refreshContractsFromGitRepository();
      await _loadContracts();
      await _loadEndpointDetailsFromText();
      if (!mounted) return;
      final revision = update.revision;
      setState(() {
        _result = ApiMappingOperationResult(
          title: '本地接口库已更新',
          message:
              '已从 Git 仓库更新 ${update.contractCount} 个接口契约。'
              '请确认目标项目依赖后再同步生成。',
          projectRoot: _projectController.text.trim(),
          reportText: [
            '来源：${update.sourceLabel}',
            if (revision != null && revision.isNotEmpty) '提交：$revision',
          ].join('\n'),
        );
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isWorking = false);
    }
  }

  Future<String?> _pickPath(String script) async {
    try {
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode != 0) return null;
      final picked = result.stdout.toString().trim();
      return picked.isEmpty ? null : picked;
    } on Object catch (error) {
      if (!mounted) return null;
      setState(() => _error = error.toString());
      return null;
    }
  }

  Future<void> _loadProjectConfig() async {
    await _readAndApplyProjectConfig(showMissingMessage: true);
  }

  Future<bool> _readAndApplyProjectConfig({
    required bool showMissingMessage,
  }) async {
    final root = _projectController.text.trim();
    if (root.isEmpty) return false;
    try {
      final config = await _service.readConfig(root);
      if (config == null) {
        if (mounted && showMissingMessage) {
          setState(() {
            _result = ApiMappingOperationResult(
              title: '未找到配置',
              message: '当前项目没有 tool/api_mapping/app_contract.yaml。新项目请先初始化。',
              projectRoot: root,
            );
            _error = null;
          });
        }
        return false;
      }
      if (!mounted) return false;
      setState(() {
        _loadedConfigProjectRoot = root;
        _appController.text = config.app;
        _versionController.text = config.appVersion;
        _appKeyController.text = config.appKey;
        _dartOutputController.text = config.generation.dartOutput;
        _classPrefixController.text = config.generation.classPrefix;
        _classSuffixController.text = config.generation.classSuffix;
        _mappedNameMemberController.text = config.generation.mappedNameMember;
        _sensorPrefixController.text = config.sensorMapping.localNamePrefix;
        _sensorOutputController.text = config.sensorMapping.dartOutput;
        _sensorEventClassController.text = config.sensorMapping.eventClassName;
        _sensorEventPropertyClassController.text =
            config.sensorMapping.eventPropertyClassName;
        _sensorUserPropertyClassController.text =
            config.sensorMapping.userPropertyClassName;
        _backendPrefixController.text =
            config.backendTrackMapping.localNamePrefix;
        _backendOutputController.text = config.backendTrackMapping.dartOutput;
        _backendEventClassController.text =
            config.backendTrackMapping.eventClassName;
        _endpointController.text = formatApiMappingEndpoints(
          config.endpoints
              .map(
                (item) => ApiMappingEndpointInput(
                  contract: item.contract,
                  mappedName: item.mappedName,
                  includeRequest: item.includeRequest,
                  excludeRequest: item.excludeRequest,
                  includeResponse: item.includeResponse,
                  excludeResponse: item.excludeResponse,
                ),
              )
              .toList(),
        );
        _customParameters = config.customParameters
            .map(
              (parameter) => ApiMappingParameterDetail(
                standardName: parameter.standardName,
                dartType: parameter.dartType,
                required: parameter.required,
                description: parameter.description,
                custom: true,
                scope: parameter.scope,
              ),
            )
            .toList();
        _error = null;
      });
      await _loadEndpointDetailsFromText();
      return true;
    } on Object catch (error) {
      if (!mounted) return false;
      setState(() => _error = error.toString());
      return false;
    }
  }

  Future<void> _run(ApiMappingAction action) async {
    if (_isWorking) return;
    setState(() {
      _isWorking = true;
      _error = null;
      _result = null;
    });
    try {
      final projectRoot = _projectController.text.trim();
      var overwriteExisting = false;
      if (action == ApiMappingAction.init &&
          await _service.configExists(projectRoot)) {
        overwriteExisting = await _confirmReinitialize(projectRoot);
        if (!overwriteExisting) return;
      }
      if (action != ApiMappingAction.init &&
          _loadedConfigProjectRoot != projectRoot &&
          await _service.configExists(projectRoot)) {
        await _readAndApplyProjectConfig(showMissingMessage: false);
      }
      final input = _buildInput();
      final ApiMappingOperationResult? result;
      switch (action) {
        case ApiMappingAction.init:
          result = await _service.initialize(
            input,
            overwriteExisting: overwriteExisting,
          );
        case ApiMappingAction.sync:
          result = await _syncWithLegacyMappingProtection(input);
        case ApiMappingAction.exportMappings:
          result = await _service.exportParameterMappings(input);
      }
      if (result == null) return;
      if (!mounted) return;
      setState(() => _result = result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isWorking = false);
      }
    }
  }

  Future<ApiMappingOperationResult?> _syncWithLegacyMappingProtection(
    ApiMappingFormInput input,
  ) async {
    if (!await _service.configExists(input.projectRoot)) {
      return _service.sync(input);
    }
    final inspection = await _service.protectLegacyMappings(
      input.projectRoot,
      apply: false,
    );
    ApiMappingLegacyConflictResolution? resolution;
    if (inspection.hasConflicts) {
      resolution = await _confirmLegacyMappingResolution(inspection.conflicts);
      if (resolution == null) return null;
    }
    return _service.sync(input, legacyConflictResolution: resolution);
  }

  Future<ApiMappingLegacyConflictResolution?> _confirmLegacyMappingResolution(
    List<ApiMappingLegacyMappingConflict> conflicts,
  ) {
    return showDialog<ApiMappingLegacyConflictResolution>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('发现历史字段映射冲突'),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '当前 lock 与项目中已有 CSV 映射的字段名称不一致。同步前请选择保留哪一份映射；操作会先备份现有配置。',
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: conflicts.length,
                  separatorBuilder: (_, _) => const Divider(height: 16),
                  itemBuilder: (context, index) {
                    final conflict = conflicts[index];
                    return SelectableText(
                      '${conflict.standardName}\n'
                      '当前：${conflict.lockWireName}\n'
                      '历史 CSV：${conflict.legacyWireName}\n'
                      '来源：${path.basename(conflict.sourcePath)}',
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(
              context,
            ).pop(ApiMappingLegacyConflictResolution.keepCurrent),
            child: const Text('保留当前映射'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(
              context,
            ).pop(ApiMappingLegacyConflictResolution.useLegacyCsv),
            child: const Text('使用历史 CSV 映射'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmReinitialize(String projectRoot) async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('项目已初始化'),
        content: Text(
          '检测到 ${path.join(projectRoot, 'tool/api_mapping/app_contract.yaml')}。\n\n'
          '继续会重新初始化接口映射配置。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('继续重新初始化'),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('再次确认覆盖'),
        content: const Text(
          '将覆盖 app_contract.yaml、字段映射 lock 及初始化模板。已有生成的 Dart 文件不会自动删除。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认覆盖'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  void _setEndpointSelection({
    required ApiMappingEndpointInput endpoint,
    required bool response,
    required String standardName,
    required bool selected,
  }) {
    final current = parseApiMappingEndpoints(_endpointController.text);
    final index = current.indexWhere(
      (item) =>
          item.contract == endpoint.contract &&
          item.mappedName == endpoint.mappedName,
    );
    if (index == -1) return;
    final source = response
        ? _selectedNames(
            parameters: _detailFor(endpoint).responseParameters,
            include: current[index].includeResponse,
            exclude: current[index].excludeResponse,
          )
        : _selectedNames(
            parameters: _detailFor(endpoint).requestParameters,
            include: current[index].includeRequest,
            exclude: current[index].excludeRequest,
          );
    final next = <String>{...source};
    if (selected) {
      next.add(standardName);
    } else {
      next.remove(standardName);
    }
    current[index] = ApiMappingEndpointInput(
      contract: current[index].contract,
      mappedName: current[index].mappedName,
      includeRequest: response ? current[index].includeRequest : next,
      excludeRequest: response
          ? current[index].excludeRequest
          : const <String>{},
      includeResponse: response ? next : current[index].includeResponse,
      excludeResponse: response
          ? const <String>{}
          : current[index].excludeResponse,
    );
    setState(() {
      _endpointController.text = formatApiMappingEndpoints(current);
    });
  }

  void _clearEndpointFilters(ApiMappingEndpointInput endpoint) {
    final current = parseApiMappingEndpoints(_endpointController.text);
    final index = current.indexWhere(
      (item) =>
          item.contract == endpoint.contract &&
          item.mappedName == endpoint.mappedName,
    );
    if (index == -1) return;
    current[index] = ApiMappingEndpointInput(
      contract: current[index].contract,
      mappedName: current[index].mappedName,
    );
    setState(() {
      _endpointController.text = formatApiMappingEndpoints(current);
    });
  }

  Future<void> _addEndpointContract(ApiMappingContractOption contract) async {
    List<ApiMappingEndpointInput> existing;
    try {
      existing = parseApiMappingEndpoints(_endpointController.text);
    } on Object catch (error) {
      setState(() => _endpointDetailError = error.toString());
      return;
    }
    final mappedName = await showDialog<String>(
      context: context,
      builder: (context) => _EndpointMappingDialog(
        contract: contract,
        existingMappedNames: existing.map((item) => item.mappedName).toSet(),
      ),
    );
    if (mappedName == null || !mounted) return;
    final current = _endpointController.text.trimRight();
    final line = '${contract.fileName} => $mappedName';
    setState(() {
      _endpointController.text = current.isEmpty ? line : '$current\n$line';
      _workspaceMode = _ApiMappingWorkspaceMode.projectEndpoints;
      _selectedEndpointIdentity = _endpointIdentity(
        ApiMappingEndpointInput(
          contract: contract.fileName,
          mappedName: mappedName,
        ),
      );
    });
  }

  Future<void> _confirmRemoveEndpoint(ApiMappingEndpointInput endpoint) async {
    final detail = _detailFor(endpoint);
    final selectedRequestNames = _selectedNames(
      parameters: detail.requestParameters,
      include: endpoint.includeRequest,
      exclude: endpoint.excludeRequest,
    );
    final selectedResponseNames = _selectedNames(
      parameters: detail.responseParameters,
      include: endpoint.includeResponse,
      exclude: endpoint.excludeResponse,
    );
    final requestCustomParameters = detail.requestParameters
        .where(
          (parameter) =>
              parameter.custom &&
              selectedRequestNames.contains(parameter.standardName),
        )
        .toList(growable: false);
    final responseCustomParameters = detail.responseParameters
        .where(
          (parameter) =>
              parameter.custom &&
              selectedResponseNames.contains(parameter.standardName),
        )
        .toList(growable: false);
    final decision = await showDialog<_EndpointRemovalDecision>(
      context: context,
      builder: (context) => _EndpointRemovalDialog(
        endpoint: endpoint,
        requestParameters: requestCustomParameters,
        responseParameters: responseCustomParameters,
      ),
    );
    if (decision == null || !mounted) return;

    final updatedInput = _service.prepareEndpointRemoval(
      _buildInput(),
      endpoint: endpoint,
      retainedRequestNames: decision.retainedRequestNames,
      retainedResponseNames: decision.retainedResponseNames,
    );
    setState(() {
      _endpointController.text = formatApiMappingEndpoints(
        updatedInput.endpoints,
      );
      _customParameters = updatedInput.customParameters;
      if (_selectedEndpointIdentity == _endpointIdentity(endpoint)) {
        _selectedEndpointIdentity = null;
      }
      _error = null;
      _result = null;
    });
    try {
      await _service.saveConfiguration(updatedInput);
      await _loadEndpointDetailsFromText();
      if (!mounted) return;
      setState(() {
        _result = ApiMappingOperationResult(
          title: 'Endpoint 已删除',
          message: '已从项目配置移除 ${endpoint.contract}。',
          projectRoot: _projectController.text.trim(),
        );
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _addCustomParameter({
    required ApiMappingEndpointInput endpoint,
    required bool response,
  }) async {
    final standardNameController = TextEditingController();
    final dartTypeController = TextEditingController(text: 'String');
    final descriptionController = TextEditingController();
    try {
      final parameter = await showDialog<ApiMappingParameterDetail>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('新增字段'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: standardNameController,
                  decoration: const InputDecoration(labelText: '字段原始名称'),
                  autofocus: true,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dartTypeController,
                  decoration: const InputDecoration(labelText: 'Dart 类型'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descriptionController,
                  decoration: const InputDecoration(labelText: '说明'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final standardName = standardNameController.text.trim();
                final dartType = dartTypeController.text.trim();
                if (standardName.isEmpty || dartType.isEmpty) return;
                Navigator.of(context).pop(
                  ApiMappingParameterDetail(
                    standardName: standardName,
                    dartType: dartType,
                    required: false,
                    description: descriptionController.text.trim(),
                    custom: true,
                    scope: response
                        ? api_mapping.AppCustomParameterScope.response
                        : api_mapping.AppCustomParameterScope.request,
                  ),
                );
              },
              child: const Text('添加'),
            ),
          ],
        ),
      );
      if (parameter == null) return;
      final existingIndex = _customParameters.indexWhere(
        (item) => item.standardName == parameter.standardName,
      );
      setState(() {
        if (existingIndex == -1) {
          _customParameters = <ApiMappingParameterDetail>[
            ..._customParameters,
            parameter,
          ];
        } else {
          final existing = _customParameters[existingIndex];
          final updated = <ApiMappingParameterDetail>[..._customParameters];
          updated[existingIndex] = ApiMappingParameterDetail(
            standardName: existing.standardName,
            dartType: existing.dartType,
            required: existing.required,
            description: existing.description,
            custom: true,
            scope: _mergeCustomParameterScope(existing.scope, parameter.scope),
          );
          _customParameters = updated;
        }
      });
      _setEndpointSelection(
        endpoint: endpoint,
        response: response,
        standardName: parameter.standardName,
        selected: true,
      );
      await _loadEndpointDetailsFromText();
    } finally {
      standardNameController.dispose();
      dartTypeController.dispose();
      descriptionController.dispose();
    }
  }

  Future<void> _confirmRemoveCustomParameter({
    required ApiMappingEndpointInput endpoint,
    required bool response,
    required String standardName,
  }) async {
    final scope = await showDialog<_CustomParameterDeleteScope>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除字段'),
        content: Text('请选择 "$standardName" 的删除范围。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(_CustomParameterDeleteScope.endpoint),
            child: const Text('仅当前接口移除'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(_CustomParameterDeleteScope.project),
            child: const Text('整个项目删除'),
          ),
        ],
      ),
    );
    if (scope == null) return;
    if (scope == _CustomParameterDeleteScope.endpoint) {
      _setEndpointSelection(
        endpoint: endpoint,
        response: response,
        standardName: standardName,
        selected: false,
      );
      return;
    }
    _removeCustomParameterFromProject(standardName);
  }

  void _removeCustomParameterFromProject(String standardName) {
    final current = parseApiMappingEndpoints(_endpointController.text);
    final updated = current
        .map(
          (endpoint) => ApiMappingEndpointInput(
            contract: endpoint.contract,
            mappedName: endpoint.mappedName,
            includeRequest: endpoint.includeRequest.difference({standardName}),
            excludeRequest: endpoint.excludeRequest.difference({standardName}),
            includeResponse: endpoint.includeResponse.difference({
              standardName,
            }),
            excludeResponse: endpoint.excludeResponse.difference({
              standardName,
            }),
          ),
        )
        .toList();
    setState(() {
      _customParameters = _customParameters
          .where((parameter) => parameter.standardName != standardName)
          .toList();
      _endpointController.text = formatApiMappingEndpoints(updated);
    });
    _loadEndpointDetailsFromText();
  }

  api_mapping.AppCustomParameterScope _mergeCustomParameterScope(
    api_mapping.AppCustomParameterScope left,
    api_mapping.AppCustomParameterScope right,
  ) {
    if (left == right) return left;
    if (left == api_mapping.AppCustomParameterScope.both ||
        right == api_mapping.AppCustomParameterScope.both) {
      return api_mapping.AppCustomParameterScope.both;
    }
    return api_mapping.AppCustomParameterScope.both;
  }

  ApiMappingEndpointDetail _detailFor(ApiMappingEndpointInput endpoint) {
    return _endpointDetails.firstWhere(
      (detail) =>
          detail.input.contract == endpoint.contract &&
          detail.input.mappedName == endpoint.mappedName,
      orElse: () => ApiMappingEndpointDetail(
        input: endpoint,
        endpoint: '',
        description: '',
        requestParameters: const <ApiMappingParameterDetail>[],
        responseDartType: null,
        responseParameters: const <ApiMappingParameterDetail>[],
      ),
    );
  }

  String _endpointIdentity(ApiMappingEndpointInput endpoint) {
    return '${endpoint.contract}\u0000${endpoint.mappedName}';
  }

  Set<String> _selectedNames({
    required List<ApiMappingParameterDetail> parameters,
    required Set<String> include,
    required Set<String> exclude,
  }) {
    if (include.isNotEmpty) return include;
    return parameters
        .where((parameter) => !parameter.custom)
        .map((parameter) => parameter.standardName)
        .toSet()
        .difference(exclude);
  }

  ApiMappingFormInput _buildInput() {
    return ApiMappingFormInput(
      projectRoot: _projectController.text,
      app: _appController.text,
      appVersion: _versionController.text,
      appKey: _appKeyController.text,
      dartOutput: _dartOutputController.text,
      classPrefix: _classPrefixController.text,
      classSuffix: _classSuffixController.text,
      mappedNameMember: _mappedNameMemberController.text,
      sensorLocalNamePrefix: _sensorPrefixController.text,
      sensorDartOutput: _sensorOutputController.text,
      sensorEventClassName: _sensorEventClassController.text,
      sensorEventPropertyClassName: _sensorEventPropertyClassController.text,
      sensorUserPropertyClassName: _sensorUserPropertyClassController.text,
      backendLocalNamePrefix: _backendPrefixController.text,
      backendDartOutput: _backendOutputController.text,
      backendEventClassName: _backendEventClassController.text,
      endpoints: parseApiMappingEndpoints(_endpointController.text),
      customParameters: _customParameters,
      parameterTemplatePath: _parameterTemplateController.text,
      sensorTemplatePath: _sensorTemplateController.text,
      backendTrackTemplatePath: _backendTemplateController.text,
    );
  }

  Future<void> _revealMappingDirectory() async {
    try {
      await _service.revealMappingDirectory(_projectController.text);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _copyReport() async {
    final result = _result;
    if (result == null) return;
    final text = [
      result.title,
      result.message,
      if (result.generatedFiles.isNotEmpty) result.generatedFiles.join('\n'),
      if (result.reportText.trim().isNotEmpty) result.reportText.trim(),
    ].join('\n\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('结果已复制')));
  }

  void _openHelp() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ApiMappingHelpPage(),
        settings: const RouteSettings(name: 'ApiMappingHelp'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 1080;
    final workspacePanelHeight = (MediaQuery.sizeOf(context).height - 260)
        .clamp(480, 700)
        .toDouble();
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('接口映射生成'),
        backgroundColor: const Color(0xFFF8FAFD),
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            onPressed: _openHelp,
            icon: const Icon(Icons.help_outline_rounded),
            tooltip: '查看帮助',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  isWide ? 36 : 20,
                  20,
                  isWide ? 36 : 20,
                  24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionCard(
                          title: '本地接口库更新',
                          icon: Icons.cloud_sync_rounded,
                          trailing: _TinyCount(
                            label: '契约',
                            value: _isLoadingContracts
                                ? '-'
                                : '${_contracts.length}',
                          ),
                          child: _buildContractRefreshSection(),
                        ),
                        const SizedBox(height: 14),
                        if (isWide)
                          SizedBox(
                            height: workspacePanelHeight,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _SectionCard(
                                    key: const Key(
                                      'api_mapping_project_configuration_panel',
                                    ),
                                    title: '项目配置',
                                    icon: Icons.tune_rounded,
                                    fillChild: true,
                                    child: _buildProjectConfigurationPanel(
                                      pinSegment: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: _SectionCard(
                                    key: const Key(
                                      'api_mapping_endpoint_manager_panel',
                                    ),
                                    title: '接口依赖管理',
                                    icon: Icons.account_tree_rounded,
                                    fillChild: true,
                                    child: _buildEndpointSection(
                                      isWide: false,
                                      pinSegment: true,
                                      contractLibraryHeight:
                                          (workspacePanelHeight - 180)
                                              .clamp(300, 520)
                                              .toDouble(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else ...[
                          _SectionCard(
                            title: '项目配置',
                            icon: Icons.tune_rounded,
                            child: _buildProjectSettingsDisclosure(),
                          ),
                          const SizedBox(height: 14),
                          _SectionCard(
                            title: '接口依赖管理',
                            icon: Icons.account_tree_rounded,
                            child: _buildEndpointSection(isWide: false),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          _StatusPanel(
                            icon: Icons.error_rounded,
                            color: const Color(0xFFD93025),
                            title: '执行失败',
                            message: _error!,
                          ),
                        ],
                        if (_result != null) ...[
                          const SizedBox(height: 14),
                          _buildResult(_result!),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _buildActionDock(),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectSettingsDisclosure() {
    return ExpansionTile(
      key: const Key('api_mapping_project_settings'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(top: 8),
      initiallyExpanded: false,
      title: Text(
        '项目与生成配置',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: const Color(0xFF202124),
        ),
      ),
      children: [_buildProjectConfigurationPanel()],
    );
  }

  Widget _buildProjectConfigurationPanel({bool pinSegment = false}) {
    final content = _buildProjectConfigurationContent();
    if (pinSegment) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildProjectConfigurationSegment(),
          const SizedBox(height: 18),
          Expanded(child: SingleChildScrollView(child: content)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildProjectConfigurationSegment(),
        const SizedBox(height: 18),
        content,
      ],
    );
  }

  Widget _buildProjectConfigurationSegment() {
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        key: const Key('api_mapping_project_configuration_segment'),
        width: 330,
        child:
            CupertinoSlidingSegmentedControl<
              _ApiMappingProjectConfigurationSection
            >(
              groupValue: _projectConfigurationSection,
              thumbColor: Colors.white,
              backgroundColor: const Color(0xFFE9EDF3),
              children: const {
                _ApiMappingProjectConfigurationSection.project: Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Text('项目'),
                ),
                _ApiMappingProjectConfigurationSection.api: Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Text('接口参数'),
                ),
                _ApiMappingProjectConfigurationSection.tracking: Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Text('埋点'),
                ),
              },
              onValueChanged: (value) {
                if (_isWorking || value == null) return;
                setState(() => _projectConfigurationSection = value);
              },
            ),
      ),
    );
  }

  Widget _buildProjectConfigurationContent() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: KeyedSubtree(
        key: ValueKey<_ApiMappingProjectConfigurationSection>(
          _projectConfigurationSection,
        ),
        child: switch (_projectConfigurationSection) {
          _ApiMappingProjectConfigurationSection.project =>
            _buildProjectSection(),
          _ApiMappingProjectConfigurationSection.api => _buildApiSection(),
          _ApiMappingProjectConfigurationSection.tracking =>
            _buildTrackingSection(),
        },
      ),
    );
  }

  Widget _buildProjectSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MacFieldBlock(
          label: 'Flutter 项目目录',
          icon: Icons.folder_rounded,
          child: MacTextField(
            controller: _projectController,
            enabled: !_isWorking,
            placeholder: '/Users/shuaike/Desktop/code/AIListen',
            keyOverride: const Key('api_mapping_project_root'),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            MacButton(
              onPressed: _isWorking ? null : _chooseProject,
              icon: Icons.folder_open_rounded,
              label: '选择项目',
            ),
            MacButton(
              onPressed: _isWorking ? null : _loadProjectConfig,
              icon: Icons.refresh_rounded,
              label: '读取配置',
            ),
          ],
        ),
        const SizedBox(height: 16),
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: 'App 标识',
              icon: Icons.apps_rounded,
              child: MacTextField(
                controller: _appController,
                enabled: !_isWorking,
                placeholder: 'ailisten',
              ),
            ),
            MacFieldBlock(
              label: '映射版本',
              icon: Icons.tag_rounded,
              child: MacTextField(
                controller: _versionController,
                enabled: !_isWorking,
                placeholder: '1.1.0',
              ),
            ),
            MacFieldBlock(
              label: 'App Key',
              icon: Icons.vpn_key_rounded,
              child: MacTextField(
                controller: _appKeyController,
                enabled: !_isWorking,
                placeholder: '同玩后台 App Key',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildTemplatePickers(),
      ],
    );
  }

  Widget _buildTemplatePickers() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MacFieldBlock(
          label: '接口参数 CSV 模板（可选）',
          icon: Icons.table_rows_rounded,
          child: MacTextField(
            controller: _parameterTemplateController,
            enabled: !_isWorking,
            placeholder: '留空使用内置 legacy_mapping.csv',
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: MacButton(
            onPressed: _isWorking
                ? null
                : () => _chooseTemplate(
                    _parameterTemplateController,
                    '选择接口参数 CSV 模板',
                  ),
            icon: Icons.attach_file_rounded,
            label: '选择 CSV',
          ),
        ),
        const SizedBox(height: 14),
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: '神策 XLSX 模板（可选）',
              icon: Icons.analytics_rounded,
              child: MacTextField(
                controller: _sensorTemplateController,
                enabled: !_isWorking,
                placeholder: '留空使用内置模板',
              ),
            ),
            MacFieldBlock(
              label: '后台埋点 XLSX 模板（可选）',
              icon: Icons.query_stats_rounded,
              child: MacTextField(
                controller: _backendTemplateController,
                enabled: !_isWorking,
                placeholder: '留空使用内置模板',
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            MacButton(
              onPressed: _isWorking
                  ? null
                  : () => _chooseTemplate(
                      _sensorTemplateController,
                      '选择神策 XLSX 模板',
                    ),
              icon: Icons.attach_file_rounded,
              label: '选择神策表',
            ),
            MacButton(
              onPressed: _isWorking
                  ? null
                  : () => _chooseTemplate(
                      _backendTemplateController,
                      '选择后台埋点 XLSX 模板',
                    ),
              icon: Icons.attach_file_rounded,
              label: '选择后台表',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildApiSection() {
    return _ResponsiveFields(
      children: [
        MacFieldBlock(
          label: 'Dart 输出路径',
          icon: Icons.code_rounded,
          child: MacTextField(
            controller: _dartOutputController,
            enabled: !_isWorking,
            placeholder: 'lib/network/networkDefine.g.dart',
          ),
        ),
        MacFieldBlock(
          label: '类名前缀',
          icon: Icons.text_fields_rounded,
          child: MacTextField(
            controller: _classPrefixController,
            enabled: !_isWorking,
            placeholder: 'LA',
          ),
        ),
        MacFieldBlock(
          label: '类名后缀',
          icon: Icons.short_text_rounded,
          child: MacTextField(
            controller: _classSuffixController,
            enabled: !_isWorking,
            placeholder: 'Interface',
          ),
        ),
        MacFieldBlock(
          label: '接口名成员',
          icon: Icons.data_object_rounded,
          child: MacTextField(
            controller: _mappedNameMemberController,
            enabled: !_isWorking,
            placeholder: 'interfaceName',
          ),
        ),
      ],
    );
  }

  Widget _buildTrackingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: '神策本地名前缀',
              icon: Icons.label_rounded,
              child: MacTextField(
                controller: _sensorPrefixController,
                enabled: !_isWorking,
                placeholder: 'LA',
              ),
            ),
            MacFieldBlock(
              label: '神策 Dart 输出路径',
              icon: Icons.code_rounded,
              child: MacTextField(
                controller: _sensorOutputController,
                enabled: !_isWorking,
                placeholder: 'lib/sensor/sensorDefine.g.dart',
              ),
            ),
            MacFieldBlock(
              label: '后台本地名前缀',
              icon: Icons.label_important_rounded,
              child: MacTextField(
                controller: _backendPrefixController,
                enabled: !_isWorking,
                placeholder: 'LA',
              ),
            ),
            MacFieldBlock(
              label: '后台 Dart 输出路径',
              icon: Icons.code_rounded,
              child: MacTextField(
                controller: _backendOutputController,
                enabled: !_isWorking,
                placeholder: 'lib/track/trackDefine.g.dart',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _ResponsiveFields(
          children: [
            MacFieldBlock(
              label: '神策事件类名',
              icon: Icons.event_rounded,
              child: MacTextField(
                controller: _sensorEventClassController,
                enabled: !_isWorking,
                placeholder: 'LASensorEvents',
              ),
            ),
            MacFieldBlock(
              label: '神策事件属性类名',
              icon: Icons.fact_check_rounded,
              child: MacTextField(
                controller: _sensorEventPropertyClassController,
                enabled: !_isWorking,
                placeholder: 'LASensorEventProperties',
              ),
            ),
            MacFieldBlock(
              label: '神策用户属性类名',
              icon: Icons.person_rounded,
              child: MacTextField(
                controller: _sensorUserPropertyClassController,
                enabled: !_isWorking,
                placeholder: 'LASensorUserProperties',
              ),
            ),
            MacFieldBlock(
              label: '后台事件类名',
              icon: Icons.track_changes_rounded,
              child: MacTextField(
                controller: _backendEventClassController,
                enabled: !_isWorking,
                placeholder: 'LABackendTrackEvents',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildContractRefreshSection() {
    return Align(
      alignment: Alignment.centerLeft,
      child: MacButton(
        onPressed: _isWorking ? null : _refreshContractsFromGitRepository,
        icon: Icons.cloud_download_rounded,
        label: '从 Git 仓库更新',
        filled: true,
      ),
    );
  }

  Widget _buildEndpointSection({
    required bool isWide,
    bool pinSegment = false,
    double? contractLibraryHeight,
  }) {
    final navigator = _buildEndpointNavigator(compact: isWide);
    final library = _buildContractLibrary(
      expand: isWide,
      maxHeight: contractLibraryHeight,
    );
    final inspector = _buildEndpointInspector();
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isWide)
          SizedBox(
            height: 620,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 390,
                  child:
                      _workspaceMode ==
                          _ApiMappingWorkspaceMode.projectEndpoints
                      ? navigator
                      : library,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAFBFC),
                      border: Border.all(color: const Color(0xFFE3E7EE)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(child: inspector),
                  ),
                ),
              ],
            ),
          )
        else ...[
          _workspaceMode == _ApiMappingWorkspaceMode.projectEndpoints
              ? navigator
              : library,
          if (_workspaceMode == _ApiMappingWorkspaceMode.projectEndpoints) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFBFC),
                border: Border.all(color: const Color(0xFFE3E7EE)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: inspector,
            ),
          ],
        ],
      ],
    );

    if (pinSegment) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildWorkspaceModeControl(),
          const SizedBox(height: 14),
          Expanded(child: SingleChildScrollView(child: content)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildWorkspaceModeControl(),
        const SizedBox(height: 14),
        content,
      ],
    );
  }

  Widget _buildWorkspaceModeControl() {
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        key: const Key('api_mapping_endpoint_workspace_segment'),
        width: 260,
        child: CupertinoSlidingSegmentedControl<_ApiMappingWorkspaceMode>(
          groupValue: _workspaceMode,
          thumbColor: Colors.white,
          backgroundColor: const Color(0xFFE9EDF3),
          children: const {
            _ApiMappingWorkspaceMode.projectEndpoints: Padding(
              padding: EdgeInsets.symmetric(vertical: 7),
              child: Text('项目依赖'),
            ),
            _ApiMappingWorkspaceMode.contractLibrary: Padding(
              padding: EdgeInsets.symmetric(vertical: 7),
              child: Text('接口库'),
            ),
          },
          onValueChanged: (value) {
            if (_isWorking || value == null) return;
            setState(() => _workspaceMode = value);
          },
        ),
      ),
    );
  }

  Widget _buildEndpointNavigator({required bool compact}) {
    if (_endpointDetailError != null) {
      return _withAdvancedEndpointConfiguration(
        _StatusPanel(
          icon: Icons.error_rounded,
          color: const Color(0xFFD93025),
          title: '接口配置解析失败',
          message: _endpointDetailError!,
        ),
        compact: compact,
      );
    }
    if (_isLoadingEndpointDetails) {
      return _withAdvancedEndpointConfiguration(
        const _InlineInfo(
          icon: Icons.hourglass_top_rounded,
          color: Color(0xFF5F6368),
          text: '正在加载接口字段',
        ),
        compact: compact,
      );
    }
    if (_endpointDetails.isEmpty) {
      return _withAdvancedEndpointConfiguration(
        const _InlineInfo(
          icon: Icons.info_outline_rounded,
          color: Color(0xFF5F6368),
          text: '读取配置后会在这里展示当前项目使用的接口',
        ),
        compact: compact,
      );
    }
    final list = ListView.separated(
      shrinkWrap: !compact,
      physics: compact
          ? const AlwaysScrollableScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      itemCount: _endpointDetails.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final detail = _endpointDetails[index];
        return _EndpointListItem(
          detail: detail,
          selected:
              _endpointIdentity(detail.input) == _selectedEndpointIdentity,
          selectedRequestNames: _selectedNames(
            parameters: detail.requestParameters,
            include: detail.input.includeRequest,
            exclude: detail.input.excludeRequest,
          ),
          selectedResponseNames: _selectedNames(
            parameters: detail.responseParameters,
            include: detail.input.includeResponse,
            exclude: detail.input.excludeResponse,
          ),
          onTap: () => setState(
            () => _selectedEndpointIdentity = _endpointIdentity(detail.input),
          ),
          onRemove: () => _confirmRemoveEndpoint(detail.input),
        );
      },
    );
    return _withAdvancedEndpointConfiguration(list, compact: compact);
  }

  Widget _withAdvancedEndpointConfiguration(
    Widget content, {
    required bool compact,
  }) {
    if (compact) {
      return Column(
        children: [
          Expanded(child: content),
          const SizedBox(height: 10),
          _buildAdvancedEndpointConfiguration(),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        content,
        const SizedBox(height: 12),
        _buildAdvancedEndpointConfiguration(),
      ],
    );
  }

  Widget _buildEndpointInspector() {
    ApiMappingEndpointDetail? detail;
    for (final item in _endpointDetails) {
      if (_endpointIdentity(item.input) == _selectedEndpointIdentity) {
        detail = item;
        break;
      }
    }
    if (detail == null) {
      return const _InlineInfo(
        icon: Icons.touch_app_rounded,
        color: Color(0xFF5F6368),
        text: '从左侧选择接口后编辑字段',
      );
    }
    final ApiMappingEndpointDetail selectedDetail = detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '接口详情',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: const Color(0xFF202124),
          ),
        ),
        const SizedBox(height: 12),
        _EndpointDetailEditor(
          detail: selectedDetail,
          selectedRequestNames: _selectedNames(
            parameters: selectedDetail.requestParameters,
            include: selectedDetail.input.includeRequest,
            exclude: selectedDetail.input.excludeRequest,
          ),
          selectedResponseNames: _selectedNames(
            parameters: selectedDetail.responseParameters,
            include: selectedDetail.input.includeResponse,
            exclude: selectedDetail.input.excludeResponse,
          ),
          onSelectionChanged:
              ({required response, required standardName, required selected}) {
                _setEndpointSelection(
                  endpoint: selectedDetail.input,
                  response: response,
                  standardName: standardName,
                  selected: selected,
                );
              },
          onClearFilters: () => _clearEndpointFilters(selectedDetail.input),
          onAddParameter: (response) => _addCustomParameter(
            endpoint: selectedDetail.input,
            response: response,
          ),
          onDeleteCustomParameter:
              ({required response, required standardName}) =>
                  _confirmRemoveCustomParameter(
                    endpoint: selectedDetail.input,
                    response: response,
                    standardName: standardName,
                  ),
        ),
      ],
    );
  }

  Widget _buildContractLibrary({required bool expand, double? maxHeight}) {
    final filter = _contractFilterController.text.trim().toLowerCase();
    final visibleContracts = _contracts
        .where((item) {
          if (filter.isEmpty) return true;
          return item.fileName.toLowerCase().contains(filter) ||
              item.endpoint.toLowerCase().contains(filter) ||
              item.description.toLowerCase().contains(filter);
        })
        .take(40)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MacFieldBlock(
          label: '本地后端接口列表',
          icon: Icons.search_rounded,
          child: MacTextField(
            controller: _contractFilterController,
            enabled: !_isWorking,
            placeholder: '输入文件名、接口或描述筛选',
            keyOverride: const Key('api_mapping_contract_filter'),
          ),
        ),
        const SizedBox(height: 10),
        if (_isLoadingContracts)
          const _InlineInfo(
            icon: Icons.hourglass_top_rounded,
            color: Color(0xFF5F6368),
            text: '正在加载内置 contract',
          )
        else if (expand)
          Expanded(
            child: _ContractList(
              contracts: visibleContracts,
              onAppend: _isWorking ? (_) {} : _addEndpointContract,
              maxHeight: maxHeight,
            ),
          )
        else
          _ContractList(
            contracts: visibleContracts,
            onAppend: _isWorking ? (_) {} : _addEndpointContract,
            maxHeight: maxHeight,
          ),
      ],
    );
  }

  Widget _buildAdvancedEndpointConfiguration() {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      title: Text(
        '依赖配置（高级）',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: const Color(0xFF202124),
        ),
      ),
      children: [
        MacFieldBlock(
          label: '接口依赖配置',
          icon: Icons.account_tree_rounded,
          child: MacTextField(
            controller: _endpointController,
            enabled: !_isWorking,
            minLines: 6,
            maxLines: 10,
            keyOverride: const Key('api_mapping_endpoint_input'),
            placeholder:
                'getAppConfig.yaml => /config/fetchNew\n  includeResponse: skuList, paywallConfig\ndoCommonUserInfo.yaml => /user/fetchInfo',
          ),
        ),
      ],
    );
  }

  Widget _buildActions() {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        MacButton(
          onPressed: _isWorking ? null : () => _run(ApiMappingAction.init),
          icon: _isWorking
              ? Icons.hourglass_top_rounded
              : Icons.create_new_folder_rounded,
          label: _isWorking ? '执行中' : '初始化',
        ),
        MacButton(
          onPressed: _isWorking ? null : () => _run(ApiMappingAction.sync),
          icon: Icons.sync_rounded,
          label: '同步生成',
          filled: true,
        ),
        MacButton(
          onPressed: _isWorking
              ? null
              : () => _run(ApiMappingAction.exportMappings),
          icon: Icons.file_download_rounded,
          label: '导出字段映射',
        ),
        MacButton(
          onPressed: _isWorking ? null : _revealMappingDirectory,
          icon: Icons.folder_open_rounded,
          label: 'Finder 中显示',
        ),
        if (_result != null)
          MacButton(
            onPressed: _copyReport,
            icon: Icons.copy_rounded,
            label: '复制结果',
          ),
      ],
    );
  }

  Widget _buildActionDock() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFD),
        border: Border(top: BorderSide(color: Color(0xFFE3E7EE))),
        boxShadow: [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 12,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1440),
              child: _buildActions(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResult(ApiMappingOperationResult result) {
    final detail = [
      if (result.generatedFiles.isNotEmpty) result.generatedFiles.join('\n'),
      if (result.reportText.trim().isNotEmpty) result.reportText.trim(),
    ].join('\n\n');
    return _OperationResultPanel(
      icon: result.title == '发现差异'
          ? Icons.warning_rounded
          : Icons.check_circle_rounded,
      color: result.title == '发现差异'
          ? const Color(0xFFF29900)
          : const Color(0xFF188038),
      title: result.title,
      summary: result.message,
      detail: detail,
    );
  }
}

typedef _EndpointSelectionChanged =
    void Function({
      required bool response,
      required String standardName,
      required bool selected,
    });

typedef _CustomParameterDeleteRequested =
    void Function({required bool response, required String standardName});

enum _CustomParameterDeleteScope { endpoint, project }

enum _ApiMappingWorkspaceMode { projectEndpoints, contractLibrary }

enum _ApiMappingProjectConfigurationSection { project, api, tracking }

class _OperationResultPanel extends StatefulWidget {
  const _OperationResultPanel({
    required this.icon,
    required this.color,
    required this.title,
    required this.summary,
    required this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String summary;
  final String detail;

  @override
  State<_OperationResultPanel> createState() => _OperationResultPanelState();
}

class _OperationResultPanelState extends State<_OperationResultPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final hasDetail = widget.detail.trim().isNotEmpty;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.08),
        border: Border.all(color: widget.color.withValues(alpha: 0.24)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(widget.icon, color: widget.color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: widget.color,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  widget.summary,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF202124),
                  ),
                ),
                if (hasDetail) ...[
                  const SizedBox(height: 4),
                  TextButton.icon(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    icon: Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                    ),
                    label: Text(_expanded ? '收起详情' : '展开详情'),
                  ),
                  if (_expanded)
                    Container(
                      key: const Key('api_mapping_result_details'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: SelectableText(
                        widget.detail,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF3C4043),
                        ),
                      ),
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

class _EndpointRemovalDecision {
  const _EndpointRemovalDecision({
    required this.retainedRequestNames,
    required this.retainedResponseNames,
  });

  final Set<String> retainedRequestNames;
  final Set<String> retainedResponseNames;
}

class _EndpointRemovalDialog extends StatefulWidget {
  const _EndpointRemovalDialog({
    required this.endpoint,
    required this.requestParameters,
    required this.responseParameters,
  });

  final ApiMappingEndpointInput endpoint;
  final List<ApiMappingParameterDetail> requestParameters;
  final List<ApiMappingParameterDetail> responseParameters;

  @override
  State<_EndpointRemovalDialog> createState() => _EndpointRemovalDialogState();
}

class _EndpointRemovalDialogState extends State<_EndpointRemovalDialog> {
  final _retainedRequestNames = <String>{};
  final _retainedResponseNames = <String>{};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('删除 Endpoint'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('确认从当前项目移除 "${widget.endpoint.contract}" 吗？'),
              const SizedBox(height: 12),
              const Text(
                '选择需要保留的自定义字段',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text('未勾选的字段会从项目及所有 Endpoint 中移除。'),
              if (widget.requestParameters.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('请求字段'),
                ...widget.requestParameters.map(
                  (parameter) => CheckboxListTile(
                    key: Key(
                      'api_mapping_retain_request_${parameter.standardName}',
                    ),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(parameter.standardName),
                    subtitle: Text(parameter.dartType),
                    value: _retainedRequestNames.contains(
                      parameter.standardName,
                    ),
                    onChanged: (value) => setState(() {
                      if (value ?? false) {
                        _retainedRequestNames.add(parameter.standardName);
                      } else {
                        _retainedRequestNames.remove(parameter.standardName);
                      }
                    }),
                  ),
                ),
              ],
              if (widget.responseParameters.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('响应字段'),
                ...widget.responseParameters.map(
                  (parameter) => CheckboxListTile(
                    key: Key(
                      'api_mapping_retain_response_${parameter.standardName}',
                    ),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(parameter.standardName),
                    subtitle: Text(parameter.dartType),
                    value: _retainedResponseNames.contains(
                      parameter.standardName,
                    ),
                    onChanged: (value) => setState(() {
                      if (value ?? false) {
                        _retainedResponseNames.add(parameter.standardName);
                      } else {
                        _retainedResponseNames.remove(parameter.standardName);
                      }
                    }),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _EndpointRemovalDecision(
              retainedRequestNames: _retainedRequestNames,
              retainedResponseNames: _retainedResponseNames,
            ),
          ),
          child: const Text('删除'),
        ),
      ],
    );
  }
}

class _EndpointListItem extends StatelessWidget {
  const _EndpointListItem({
    required this.detail,
    required this.selected,
    required this.selectedRequestNames,
    required this.selectedResponseNames,
    required this.onTap,
    required this.onRemove,
  });

  final ApiMappingEndpointDetail detail;
  final bool selected;
  final Set<String> selectedRequestNames;
  final Set<String> selectedResponseNames;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected
        ? const Color(0xFF1A73E8)
        : const Color(0xFFE3E7EE);
    return Material(
      color: selected ? const Color(0xFFEAF2FE) : Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: ValueKey<String>(
          'api_endpoint_${detail.input.contract}_${detail.input.mappedName}',
        ),
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.input.contract,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF202124),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail.input.mappedName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF5F6368),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _TinyCount(
                          label: '请求',
                          value:
                              '${selectedRequestNames.length}/${detail.requestParameters.length}',
                        ),
                        _TinyCount(
                          label: '响应',
                          value:
                              '${selectedResponseNames.length}/${detail.responseParameters.length}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '删除 Endpoint',
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EndpointDetailEditor extends StatelessWidget {
  const _EndpointDetailEditor({
    required this.detail,
    required this.selectedRequestNames,
    required this.selectedResponseNames,
    required this.onSelectionChanged,
    required this.onClearFilters,
    required this.onAddParameter,
    required this.onDeleteCustomParameter,
  });

  final ApiMappingEndpointDetail detail;
  final Set<String> selectedRequestNames;
  final Set<String> selectedResponseNames;
  final _EndpointSelectionChanged onSelectionChanged;
  final VoidCallback onClearFilters;
  final ValueChanged<bool> onAddParameter;
  final _CustomParameterDeleteRequested onDeleteCustomParameter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE3E7EE)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            detail.input.contract,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF202124),
            ),
          ),
          const SizedBox(height: 3),
          SelectableText(
            [
              detail.input.mappedName,
              if (detail.endpoint.isNotEmpty) detail.endpoint,
            ].join(' · '),
            maxLines: 2,
            style: theme.textTheme.bodySmall?.copyWith(
              color: const Color(0xFF5F6368),
            ),
          ),
          const SizedBox(height: 12),
          if (detail.error != null)
            _StatusPanel(
              icon: Icons.error_rounded,
              color: const Color(0xFFD93025),
              title: 'contract 加载失败',
              message: detail.error!,
            )
          else ...[
            if (detail.description.trim().isNotEmpty) ...[
              Text(
                detail.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF5F6368),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onClearFilters,
                icon: const Icon(Icons.select_all_rounded, size: 18),
                label: const Text('跟随契约全量'),
              ),
            ),
            const SizedBox(height: 6),
            _ParameterGroup(
              title: '请求字段原始名称',
              emptyText: '无请求字段',
              parameters: detail.requestParameters,
              selectedNames: selectedRequestNames,
              onChanged: (standardName, selected) => onSelectionChanged(
                response: false,
                standardName: standardName,
                selected: selected,
              ),
              onAddParameter: () => onAddParameter(false),
              onDeleteCustomParameter: (standardName) =>
                  onDeleteCustomParameter(
                    response: false,
                    standardName: standardName,
                  ),
            ),
            const SizedBox(height: 14),
            _ResponseModelHeader(dartType: detail.responseDartType),
            const SizedBox(height: 8),
            _ParameterGroup(
              title: '响应字段',
              emptyText: '无响应字段',
              parameters: detail.responseParameters,
              selectedNames: selectedResponseNames,
              onChanged: (standardName, selected) => onSelectionChanged(
                response: true,
                standardName: standardName,
                selected: selected,
              ),
              onAddParameter: () => onAddParameter(true),
              onDeleteCustomParameter: (standardName) =>
                  onDeleteCustomParameter(
                    response: true,
                    standardName: standardName,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TinyCount extends StatelessWidget {
  const _TinyCount({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F4),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label $value',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: const Color(0xFF3C4043),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ResponseModelHeader extends StatelessWidget {
  const _ResponseModelHeader({required this.dartType});

  final String? dartType;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.data_object_rounded,
          size: 16,
          color: Color(0xFF5F6368),
        ),
        const SizedBox(width: 6),
        Text(
          '响应模型',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: const Color(0xFF5F6368),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            dartType?.trim().isEmpty ?? true ? '-' : dartType!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: const Color(0xFF202124),
              fontFamily: 'Menlo',
            ),
          ),
        ),
      ],
    );
  }
}

class _ParameterGroup extends StatelessWidget {
  const _ParameterGroup({
    required this.title,
    required this.emptyText,
    required this.parameters,
    required this.selectedNames,
    required this.onChanged,
    required this.onAddParameter,
    required this.onDeleteCustomParameter,
  });

  final String title;
  final String emptyText;
  final List<ApiMappingParameterDetail> parameters;
  final Set<String> selectedNames;
  final void Function(String standardName, bool selected) onChanged;
  final VoidCallback onAddParameter;
  final ValueChanged<String> onDeleteCustomParameter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      key: ValueKey<String>('api_parameter_group_$title'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      initiallyExpanded: false,
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.labelMedium?.copyWith(
                color: const Color(0xFF5F6368),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: onAddParameter,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('新增字段'),
          ),
        ],
      ),
      children: [
        const SizedBox(height: 4),
        if (parameters.isEmpty)
          _InlineInfo(
            icon: Icons.info_outline_rounded,
            color: const Color(0xFF5F6368),
            text: emptyText,
          )
        else
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFAFBFC),
              border: Border.all(color: const Color(0xFFE8EAED)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                for (var index = 0; index < parameters.length; index++) ...[
                  _ParameterRow(
                    parameter: parameters[index],
                    selected: selectedNames.contains(
                      parameters[index].standardName,
                    ),
                    onChanged: (selected) =>
                        onChanged(parameters[index].standardName, selected),
                    onDeleteCustomParameter: parameters[index].custom
                        ? () => onDeleteCustomParameter(
                            parameters[index].standardName,
                          )
                        : null,
                  ),
                  if (index != parameters.length - 1)
                    const Divider(height: 1, color: Color(0xFFE8EAED)),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ParameterRow extends StatelessWidget {
  const _ParameterRow({
    required this.parameter,
    required this.selected,
    required this.onChanged,
    this.onDeleteCustomParameter,
  });

  final ApiMappingParameterDetail parameter;
  final bool selected;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onDeleteCustomParameter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final description = parameter.description.trim();
    final typeLabel = parameter.custom
        ? '${parameter.dartType} · 自定义'
        : parameter.dartType;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(!selected),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: selected,
                visualDensity: VisualDensity.compact,
                onChanged: (value) => onChanged(value ?? false),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          parameter.standardName,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF202124),
                          ),
                        ),
                        Text(
                          typeLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF5F6368),
                            fontFamily: 'Menlo',
                          ),
                        ),
                      ],
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF5F6368),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onDeleteCustomParameter != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: '删除自定义字段',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDeleteCustomParameter,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EndpointMappingDialog extends StatefulWidget {
  const _EndpointMappingDialog({
    required this.contract,
    required this.existingMappedNames,
  });

  final ApiMappingContractOption contract;
  final Set<String> existingMappedNames;

  @override
  State<_EndpointMappingDialog> createState() => _EndpointMappingDialogState();
}

class _EndpointMappingDialogState extends State<_EndpointMappingDialog> {
  late final TextEditingController _mappedNameController;
  String? _validationMessage;

  @override
  void initState() {
    super.initState();
    _mappedNameController = TextEditingController(
      text: widget.contract.endpoint,
    );
  }

  @override
  void dispose() {
    _mappedNameController.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _mappedNameController.text.trim();
    final message = switch (value) {
      '' => '请输入接口映射名称',
      _ when widget.existingMappedNames.contains(value) => '该接口映射名称已被使用',
      _ => null,
    };
    if (message != null) {
      setState(() => _validationMessage = message);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('新增接口依赖'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.contract.fileName),
            const SizedBox(height: 6),
            Text(
              '该名称会生成到接口模型的 interfaceName 常量。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('api_mapping_endpoint_mapped_name'),
              controller: _mappedNameController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: '接口映射名称',
                hintText: '/config/fetchNew',
                errorText: _validationMessage,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('添加接口')),
      ],
    );
  }
}

class _ContractList extends StatelessWidget {
  const _ContractList({
    required this.contracts,
    required this.onAppend,
    this.maxHeight,
  });

  final List<ApiMappingContractOption> contracts;
  final ValueChanged<ApiMappingContractOption> onAppend;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    if (contracts.isEmpty) {
      return const _InlineInfo(
        icon: Icons.search_off_rounded,
        color: Color(0xFF5F6368),
        text: '没有匹配的 contract',
      );
    }
    final height = maxHeight ?? 260.0;
    return Container(
      key: const Key('api_mapping_contract_list'),
      constraints: BoxConstraints.tightFor(height: height),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE3E7EE)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: contracts.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final contract = contracts[index];
          return ListTile(
            dense: true,
            title: Text(
              contract.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              [
                contract.endpoint,
                contract.description,
              ].where((value) => value.trim().isNotEmpty).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: '追加到 Endpoint',
              onPressed: () => onAppend(contract),
              icon: const Icon(Icons.add_rounded),
            ),
          );
        },
      ),
    );
  }
}
