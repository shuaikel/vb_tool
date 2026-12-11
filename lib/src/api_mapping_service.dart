part of '../main.dart';

enum ApiMappingAction { init, sync, exportMappings }

class ApiMappingEndpointInput {
  const ApiMappingEndpointInput({
    required this.contract,
    required this.mappedName,
    this.includeRequest = const <String>{},
    this.excludeRequest = const <String>{},
    this.includeResponse = const <String>{},
    this.excludeResponse = const <String>{},
  });

  final String contract;
  final String mappedName;
  final Set<String> includeRequest;
  final Set<String> excludeRequest;
  final Set<String> includeResponse;
  final Set<String> excludeResponse;
}

class ApiMappingContractOption {
  const ApiMappingContractOption({
    required this.fileName,
    required this.endpoint,
    required this.description,
  });

  final String fileName;
  final String endpoint;
  final String description;
}

class ApiMappingParameterDetail {
  const ApiMappingParameterDetail({
    required this.standardName,
    required this.dartType,
    required this.required,
    required this.description,
    this.custom = false,
    this.scope = api_mapping.AppCustomParameterScope.request,
  });

  final String standardName;
  final String dartType;
  final bool required;
  final String description;
  final bool custom;
  final api_mapping.AppCustomParameterScope scope;
}

class ApiMappingEndpointDetail {
  const ApiMappingEndpointDetail({
    required this.input,
    required this.endpoint,
    required this.description,
    required this.requestParameters,
    required this.responseDartType,
    required this.responseParameters,
    this.error,
  });

  final ApiMappingEndpointInput input;
  final String endpoint;
  final String description;
  final List<ApiMappingParameterDetail> requestParameters;
  final String? responseDartType;
  final List<ApiMappingParameterDetail> responseParameters;
  final String? error;
}

class ApiMappingOperationResult {
  const ApiMappingOperationResult({
    required this.title,
    required this.message,
    required this.projectRoot,
    this.generatedFiles = const <String>[],
    this.reportText = '',
  });

  final String title;
  final String message;
  final String projectRoot;
  final List<String> generatedFiles;
  final String reportText;
}

class ApiMappingContractImportResult {
  const ApiMappingContractImportResult({
    required this.contractCount,
    required this.sourceLabel,
    this.revision,
  });

  final int contractCount;
  final String sourceLabel;
  final String? revision;
}

class ApiMappingLegacyMappingConflict {
  const ApiMappingLegacyMappingConflict({
    required this.standardName,
    required this.lockWireName,
    required this.legacyWireName,
    required this.sourcePath,
  });

  final String standardName;
  final String? lockWireName;
  final String legacyWireName;
  final String sourcePath;
}

class ApiMappingLegacyMappingProtectionResult {
  const ApiMappingLegacyMappingProtectionResult({
    required this.importedStandardNames,
    required this.conflicts,
    this.backupDirectory,
  });

  final List<String> importedStandardNames;
  final List<ApiMappingLegacyMappingConflict> conflicts;
  final String? backupDirectory;

  bool get hasConflicts => conflicts.isNotEmpty;
}

enum ApiMappingLegacyConflictResolution { keepCurrent, useLegacyCsv }

class ApiMappingFormInput {
  const ApiMappingFormInput({
    required this.projectRoot,
    required this.app,
    required this.appVersion,
    required this.appKey,
    required this.dartOutput,
    required this.classPrefix,
    required this.classSuffix,
    required this.mappedNameMember,
    required this.sensorLocalNamePrefix,
    required this.sensorDartOutput,
    required this.sensorEventClassName,
    required this.sensorEventPropertyClassName,
    required this.sensorUserPropertyClassName,
    required this.backendLocalNamePrefix,
    required this.backendDartOutput,
    required this.backendEventClassName,
    required this.endpoints,
    this.customParameters = const <ApiMappingParameterDetail>[],
    this.parameterTemplatePath = '',
    this.sensorTemplatePath = '',
    this.backendTrackTemplatePath = '',
  });

  final String projectRoot;
  final String app;
  final String appVersion;
  final String appKey;
  final String dartOutput;
  final String classPrefix;
  final String classSuffix;
  final String mappedNameMember;
  final String sensorLocalNamePrefix;
  final String sensorDartOutput;
  final String sensorEventClassName;
  final String sensorEventPropertyClassName;
  final String sensorUserPropertyClassName;
  final String backendLocalNamePrefix;
  final String backendDartOutput;
  final String backendEventClassName;
  final List<ApiMappingEndpointInput> endpoints;
  final List<ApiMappingParameterDetail> customParameters;
  final String parameterTemplatePath;
  final String sensorTemplatePath;
  final String backendTrackTemplatePath;

  ApiMappingFormInput copyWith({
    List<ApiMappingEndpointInput>? endpoints,
    List<ApiMappingParameterDetail>? customParameters,
  }) {
    return ApiMappingFormInput(
      projectRoot: projectRoot,
      app: app,
      appVersion: appVersion,
      appKey: appKey,
      dartOutput: dartOutput,
      classPrefix: classPrefix,
      classSuffix: classSuffix,
      mappedNameMember: mappedNameMember,
      sensorLocalNamePrefix: sensorLocalNamePrefix,
      sensorDartOutput: sensorDartOutput,
      sensorEventClassName: sensorEventClassName,
      sensorEventPropertyClassName: sensorEventPropertyClassName,
      sensorUserPropertyClassName: sensorUserPropertyClassName,
      backendLocalNamePrefix: backendLocalNamePrefix,
      backendDartOutput: backendDartOutput,
      backendEventClassName: backendEventClassName,
      endpoints: endpoints ?? this.endpoints,
      customParameters: customParameters ?? this.customParameters,
      parameterTemplatePath: parameterTemplatePath,
      sensorTemplatePath: sensorTemplatePath,
      backendTrackTemplatePath: backendTrackTemplatePath,
    );
  }
}

class ApiMappingService {
  ApiMappingService({Directory? localContractDirectory})
    : _localContractDirectoryOverride = localContractDirectory;

  static const _assetRoot = 'third_party/api_mapping_cli';
  static const _contractsAssetRoot = '$_assetRoot/contracts/endpoints';
  static const mappingRepositoryUrl =
      'https://cnb.cool/toponegames/xuanwu/tec_coder/flutter_api_mapping_tool';
  static const mappingRepositoryBranch = 'develop';

  final Directory? _localContractDirectoryOverride;

  Future<List<ApiMappingContractOption>> listBundledContracts() async {
    final sourceDirectory = await _activeContractDirectoryOrNull();
    final loader = api_mapping.EndpointContractLoader();
    final options = <ApiMappingContractOption>[];
    if (sourceDirectory != null) {
      final files =
          sourceDirectory
              .listSync(recursive: true)
              .whereType<File>()
              .where(_isContractFile)
              .toList()
            ..sort(
              (left, right) => path
                  .relative(left.path, from: sourceDirectory.path)
                  .compareTo(
                    path.relative(right.path, from: sourceDirectory.path),
                  ),
            );
      for (final file in files) {
        try {
          final contract = loader.parse(
            await file.readAsString(),
            sourceName: file.path,
          );
          options.add(
            ApiMappingContractOption(
              fileName: path.relative(file.path, from: sourceDirectory.path),
              endpoint: contract.endpoint,
              description: contract.description,
            ),
          );
        } on Object {
          options.add(
            ApiMappingContractOption(
              fileName: path.relative(file.path, from: sourceDirectory.path),
              endpoint: '',
              description: 'contract 解析失败',
            ),
          );
        }
      }
      return options;
    }
    final assets = await _contractAssetKeys();
    for (final asset in assets) {
      try {
        final contract = loader.parse(
          await rootBundle.loadString(asset),
          sourceName: asset,
        );
        options.add(
          ApiMappingContractOption(
            fileName: path.basename(asset),
            endpoint: contract.endpoint,
            description: contract.description,
          ),
        );
      } on Object {
        options.add(
          ApiMappingContractOption(
            fileName: path.basename(asset),
            endpoint: '',
            description: 'contract 解析失败',
          ),
        );
      }
    }
    return options;
  }

  Future<List<ApiMappingEndpointDetail>> loadEndpointDetails(
    List<ApiMappingEndpointInput> endpoints,
    List<ApiMappingParameterDetail> customParameters,
  ) async {
    final details = <ApiMappingEndpointDetail>[];
    for (final endpoint in endpoints) {
      try {
        final contract = await _loadEndpointContract(endpoint.contract);
        details.add(
          ApiMappingEndpointDetail(
            input: endpoint,
            endpoint: contract.endpoint,
            description: contract.description,
            requestParameters: contract.parameters
                .map(_parameterDetail)
                .followedBy(
                  _customParametersFor(
                    contract.parameters,
                    customParameters,
                    response: false,
                  ),
                )
                .toList(growable: false),
            responseDartType: contract.response?.dartType,
            responseParameters:
                (contract.response?.parameters ??
                        const <api_mapping.ParameterContract>[])
                    .map(_parameterDetail)
                    .followedBy(
                      _customParametersFor(
                        contract.response?.parameters ??
                            const <api_mapping.ParameterContract>[],
                        customParameters,
                        response: true,
                      ),
                    )
                    .toList(growable: false),
          ),
        );
      } on Object catch (error) {
        details.add(
          ApiMappingEndpointDetail(
            input: endpoint,
            endpoint: '',
            description: '',
            requestParameters: const <ApiMappingParameterDetail>[],
            responseDartType: null,
            responseParameters: const <ApiMappingParameterDetail>[],
            error: error.toString(),
          ),
        );
      }
    }
    return details;
  }

  ApiMappingParameterDetail _parameterDetail(
    api_mapping.ParameterContract parameter,
  ) {
    return ApiMappingParameterDetail(
      standardName: parameter.standardName,
      dartType: parameter.dartType,
      required: parameter.required,
      description: parameter.description,
    );
  }

  Iterable<ApiMappingParameterDetail> _customParametersFor(
    List<api_mapping.ParameterContract> contractParameters,
    List<ApiMappingParameterDetail> customParameters, {
    required bool response,
  }) sync* {
    final contractNames = contractParameters
        .map((parameter) => parameter.standardName)
        .toSet();
    for (final parameter in customParameters) {
      if (!contractNames.contains(parameter.standardName) &&
          _customParameterMatchesScope(parameter, response: response)) {
        yield ApiMappingParameterDetail(
          standardName: parameter.standardName,
          dartType: parameter.dartType,
          required: parameter.required,
          description: parameter.description,
          custom: true,
          scope: parameter.scope,
        );
      }
    }
  }

  bool _customParameterMatchesScope(
    ApiMappingParameterDetail parameter, {
    required bool response,
  }) {
    switch (parameter.scope) {
      case api_mapping.AppCustomParameterScope.request:
        return !response;
      case api_mapping.AppCustomParameterScope.response:
        return response;
      case api_mapping.AppCustomParameterScope.both:
        return true;
    }
  }

  Future<ApiMappingOperationResult> initialize(
    ApiMappingFormInput input, {
    bool overwriteExisting = false,
  }) async {
    final projectRoot = _normalizeProjectRoot(input.projectRoot);
    final configPath = path.join(
      projectRoot,
      'tool/api_mapping/app_contract.yaml',
    );
    if (!overwriteExisting && await File(configPath).exists()) {
      return ApiMappingOperationResult(
        title: '已有配置',
        message: '检测到项目已经存在 app_contract.yaml，已跳过初始化。请使用同步生成。',
        projectRoot: projectRoot,
        generatedFiles: _generatedInitFiles(projectRoot),
        reportText: await _readOptionalText(
          path.join(projectRoot, 'tool/api_mapping/init_report.md'),
        ),
      );
    }
    final generation = api_mapping.DartGenerationConfig(
      dartOutput: _required(input.dartOutput, '接口 Dart 输出路径'),
      classPrefix: _required(input.classPrefix, '接口类名前缀'),
      classSuffix: _required(input.classSuffix, '接口类名后缀'),
      mappedNameMember: _required(input.mappedNameMember, '接口名称成员名'),
    );
    final sensorMapping = api_mapping.SensorMappingConfig(
      localNamePrefix: _required(input.sensorLocalNamePrefix, '神策本地名前缀'),
      dartOutput: _required(input.sensorDartOutput, '神策 Dart 输出路径'),
      eventClassName: _required(input.sensorEventClassName, '神策事件类名'),
      eventPropertyClassName: _required(
        input.sensorEventPropertyClassName,
        '神策事件属性类名',
      ),
      userPropertyClassName: _required(
        input.sensorUserPropertyClassName,
        '神策用户属性类名',
      ),
    );
    final backendTrackMapping = api_mapping.BackendTrackMappingConfig(
      localNamePrefix: _required(input.backendLocalNamePrefix, '后台埋点本地名前缀'),
      dartOutput: _required(input.backendDartOutput, '后台埋点 Dart 输出路径'),
      eventClassName: _required(input.backendEventClassName, '后台埋点事件类名'),
    );
    await api_mapping.ProjectOutputPathValidator()
        .validateResolvedDestinations(projectRoot, <String>[
          generation.dartOutput,
          sensorMapping.dartOutput,
          backendTrackMapping.dartOutput,
        ]);
    final templateText = await _loadTemplateText(
      projectRoot,
      input.parameterTemplatePath,
      '$_assetRoot/legacy_mapping.csv',
    );
    final sensorTemplateBytes = await _loadTemplateBytes(
      projectRoot,
      input.sensorTemplatePath,
      '$_assetRoot/sensor_mapping.xlsx',
    );
    final backendTrackTemplateBytes = await _loadTemplateBytes(
      projectRoot,
      input.backendTrackTemplatePath,
      '$_assetRoot/backend_track_mapping.xlsx',
    );
    final artifacts = api_mapping.InitWorkflow().plan(
      api_mapping.InitRequest(
        app: _required(input.app, 'App 标识'),
        appVersion: _required(input.appVersion, '版本号'),
        appKey: input.appKey.trim(),
        namingSeed: _newNamingSeed(),
        templatePath: 'tool/api_mapping/parameter_template.csv',
        templateText: templateText,
        generation: generation,
        sensorTemplateBytes: sensorTemplateBytes,
        backendTrackTemplateBytes: backendTrackTemplateBytes,
        sensorMapping: sensorMapping,
        backendTrackMapping: backendTrackMapping,
      ),
    );
    await api_mapping.AtomicFileSetWriter().write(
      projectRoot,
      api_mapping.ArtifactBundle(
        <String, String>{
          'tool/api_mapping/app_contract.yaml': api_mapping.AppConfigCodec()
              .encode(artifacts.config),
          'tool/api_mapping/parameter_alias.lock.yaml':
              api_mapping.MappingLockCodec().encode(artifacts.lock),
          'tool/api_mapping/sensor_mapping.lock.yaml':
              api_mapping.SensorMappingLockCodec().encode(artifacts.sensorLock),
          'tool/api_mapping/backend_track_mapping.lock.yaml':
              api_mapping.BackendTrackMappingLockCodec().encode(
                artifacts.backendTrackLock,
              ),
          'tool/api_mapping/parameter_template.csv': templateText,
          'tool/api_mapping/init_report.md': artifacts.reportMarkdown,
        },
        binaryFiles: <String, List<int>>{
          'tool/api_mapping/sensor_mapping_template.xlsx': sensorTemplateBytes,
          'tool/api_mapping/backend_track_mapping_template.xlsx':
              backendTrackTemplateBytes,
        },
      ),
    );

    await _updateConfig(projectRoot, input);
    final files = _generatedInitFiles(projectRoot);
    return ApiMappingOperationResult(
      title: '初始化完成',
      message: '已创建 tool/api_mapping 配置和 lock 文件。',
      projectRoot: projectRoot,
      generatedFiles: files,
      reportText: await _readOptionalText(
        path.join(projectRoot, 'tool/api_mapping/init_report.md'),
      ),
    );
  }

  Future<ApiMappingOperationResult> sync(
    ApiMappingFormInput input, {
    ApiMappingLegacyConflictResolution? legacyConflictResolution,
  }) async {
    final projectRoot = _normalizeProjectRoot(input.projectRoot);
    final protection = await protectLegacyMappings(
      projectRoot,
      resolution: legacyConflictResolution,
    );
    if (protection.hasConflicts) {
      throw StateError(_legacyMappingConflictMessage(protection.conflicts));
    }
    await _updateConfig(projectRoot, input);
    final result = await api_mapping.SyncWorkflow().sync(
      api_mapping.SyncRequest(
        projectRoot: projectRoot,
        contractDirectory: await _materializeContractDirectory(),
      ),
    );
    final reportPath = path.join(
      projectRoot,
      'tool/api_mapping/change_report.md',
    );
    final protectionReport = protection.importedStandardNames.isEmpty
        ? ''
        : '历史映射保护：已写入 ${protection.importedStandardNames.length} 个已有字段映射。'
              '${protection.backupDirectory == null ? '' : '\n备份目录：${protection.backupDirectory}'}';
    final reportText = await _readOptionalText(reportPath);
    return ApiMappingOperationResult(
      title: '同步完成',
      message:
          '已生成 ${result.bundle.files.length} 个文件。新增接口参数 ${result.apiPlan.newStandardNames.length} 个。',
      projectRoot: projectRoot,
      generatedFiles: result.bundle.files.keys.toList()..sort(),
      reportText: <String>[
        protectionReport,
        reportText,
      ].where((item) => item.trim().isNotEmpty).join('\n\n'),
    );
  }

  Future<ApiMappingOperationResult> exportParameterMappings(
    ApiMappingFormInput input,
  ) async {
    final projectRoot = _normalizeProjectRoot(input.projectRoot);
    await _updateConfig(projectRoot, input);
    final result = await api_mapping.SyncWorkflow().build(
      api_mapping.SyncRequest(
        projectRoot: projectRoot,
        contractDirectory: await _materializeContractDirectory(),
      ),
    );
    final csv =
        result.bundle.textFiles['tool/api_mapping/full_parameter_mapping.csv'];
    if (csv == null) {
      throw const FormatException('未能生成字段映射 CSV 内容');
    }
    const exportPath = 'tool/api_mapping/parameter_mapping_export.csv';
    final outputFile = File(path.join(projectRoot, exportPath));
    await outputFile.parent.create(recursive: true);
    await outputFile.writeAsString(csv);
    return ApiMappingOperationResult(
      title: '导出完成',
      message: '已导出 ${result.apiPlan.lock.parameters.length} 个字段映射关系。',
      projectRoot: projectRoot,
      generatedFiles: <String>[exportPath],
      reportText: csv,
    );
  }

  Future<void> revealMappingDirectory(String projectRoot) async {
    final directory = path.join(
      _normalizeProjectRoot(projectRoot),
      'tool/api_mapping',
    );
    final result = await Process.run('open', ['-R', directory]);
    if (result.exitCode != 0) {
      throw ProcessException(
        'open',
        ['-R', directory],
        [
          result.stdout.toString(),
          result.stderr.toString(),
        ].where((value) => value.trim().isNotEmpty).join('\n'),
        result.exitCode,
      );
    }
  }

  Future<api_mapping.AppConfig?> readConfig(String projectRoot) async {
    final configFile = File(
      path.join(
        _normalizeProjectRoot(projectRoot),
        'tool/api_mapping/app_contract.yaml',
      ),
    );
    if (!await configFile.exists()) return null;
    return api_mapping.AppConfigCodec().parse(
      await configFile.readAsString(),
      sourceName: configFile.path,
    );
  }

  Future<bool> configExists(String projectRoot) async {
    final configFile = File(
      path.join(
        _normalizeProjectRoot(projectRoot),
        'tool/api_mapping/app_contract.yaml',
      ),
    );
    return configFile.exists();
  }

  ApiMappingFormInput prepareEndpointRemoval(
    ApiMappingFormInput input, {
    required ApiMappingEndpointInput endpoint,
    required Set<String> retainedRequestNames,
    required Set<String> retainedResponseNames,
  }) {
    final requestNamesToRemove = _customNamesToRemove(
      input.customParameters,
      selectedNames: endpoint.includeRequest,
      retainedNames: retainedRequestNames,
      response: false,
    );
    final responseNamesToRemove = _customNamesToRemove(
      input.customParameters,
      selectedNames: endpoint.includeResponse,
      retainedNames: retainedResponseNames,
      response: true,
    );
    final remainingEndpoints = input.endpoints
        .where(
          (item) =>
              item.contract != endpoint.contract ||
              item.mappedName != endpoint.mappedName,
        )
        .map(
          (item) => ApiMappingEndpointInput(
            contract: item.contract,
            mappedName: item.mappedName,
            includeRequest: item.includeRequest.difference(
              requestNamesToRemove,
            ),
            excludeRequest: item.excludeRequest.difference(
              requestNamesToRemove,
            ),
            includeResponse: item.includeResponse.difference(
              responseNamesToRemove,
            ),
            excludeResponse: item.excludeResponse.difference(
              responseNamesToRemove,
            ),
          ),
        )
        .toList(growable: false);
    final customParameters = <ApiMappingParameterDetail>[];
    for (final parameter in input.customParameters) {
      api_mapping.AppCustomParameterScope? scope = parameter.scope;
      if (requestNamesToRemove.contains(parameter.standardName)) {
        scope = _scopeAfterRemoval(scope, response: false);
      }
      if (scope != null &&
          responseNamesToRemove.contains(parameter.standardName)) {
        scope = _scopeAfterRemoval(scope, response: true);
      }
      if (scope == null) continue;
      customParameters.add(
        ApiMappingParameterDetail(
          standardName: parameter.standardName,
          dartType: parameter.dartType,
          required: parameter.required,
          description: parameter.description,
          custom: true,
          scope: scope,
        ),
      );
    }
    return input.copyWith(
      endpoints: remainingEndpoints,
      customParameters: customParameters,
    );
  }

  Set<String> _customNamesToRemove(
    List<ApiMappingParameterDetail> parameters, {
    required Set<String> selectedNames,
    required Set<String> retainedNames,
    required bool response,
  }) {
    return parameters
        .where(
          (parameter) =>
              selectedNames.contains(parameter.standardName) &&
              !retainedNames.contains(parameter.standardName) &&
              _customParameterMatchesScope(parameter, response: response),
        )
        .map((parameter) => parameter.standardName)
        .toSet();
  }

  api_mapping.AppCustomParameterScope? _scopeAfterRemoval(
    api_mapping.AppCustomParameterScope scope, {
    required bool response,
  }) {
    return switch ((scope, response)) {
      (api_mapping.AppCustomParameterScope.request, false) => null,
      (api_mapping.AppCustomParameterScope.request, true) => scope,
      (api_mapping.AppCustomParameterScope.response, false) => scope,
      (api_mapping.AppCustomParameterScope.response, true) => null,
      (api_mapping.AppCustomParameterScope.both, false) =>
        api_mapping.AppCustomParameterScope.response,
      (api_mapping.AppCustomParameterScope.both, true) =>
        api_mapping.AppCustomParameterScope.request,
    };
  }

  Future<void> saveConfiguration(ApiMappingFormInput input) async {
    await _updateConfig(_normalizeProjectRoot(input.projectRoot), input);
  }

  Future<ApiMappingLegacyMappingProtectionResult> protectLegacyMappings(
    String projectRoot, {
    bool apply = true,
    ApiMappingLegacyConflictResolution? resolution,
  }) async {
    final normalizedRoot = _normalizeProjectRoot(projectRoot);
    final mappingDirectory = path.join(normalizedRoot, 'tool/api_mapping');
    final configPath = path.join(mappingDirectory, 'app_contract.yaml');
    final configFile = File(configPath);
    if (!await configFile.exists()) {
      throw FileSystemException('未找到 app_contract.yaml，请先初始化', configPath);
    }
    final config = api_mapping.AppConfigCodec().parse(
      await configFile.readAsString(),
      sourceName: configPath,
    );
    final lockPath = path.join(mappingDirectory, 'parameter_alias.lock.yaml');
    final lockFile = File(lockPath);
    final lock = await lockFile.exists()
        ? api_mapping.MappingLockCodec().parse(
            await lockFile.readAsString(),
            sourceName: lockPath,
          )
        : api_mapping.MappingLock(
            schemaVersion: 1,
            app: config.app,
            seedFingerprint: api_mapping.AliasGenerator().seedFingerprint(
              config.namingSeed,
              appKey: config.appKey,
            ),
            parameters: const <String, api_mapping.MappingEntry>{},
          );
    final legacyMappings = await _readLegacyMappings(normalizedRoot, config);
    final conflicts = <ApiMappingLegacyMappingConflict>[];
    final additions = <String, api_mapping.MappingEntry>{};
    final replacements = <String, api_mapping.MappingEntry>{};
    for (final entry in legacyMappings.entries) {
      final standardName = entry.key;
      final legacy = entry.value;
      final existing = lock.parameters[standardName];
      if (existing == null) {
        additions[standardName] = api_mapping.MappingEntry(
          wireName: legacy.wireName,
          introducedIn: config.appVersion,
          source: api_mapping.MappingSource.imported,
          retained: true,
        );
        continue;
      }
      if (existing.wireName != legacy.wireName) {
        if (resolution == ApiMappingLegacyConflictResolution.useLegacyCsv) {
          replacements[standardName] = api_mapping.MappingEntry(
            wireName: legacy.wireName,
            introducedIn: existing.introducedIn,
            source: api_mapping.MappingSource.imported,
            retained: true,
          );
        } else if (resolution !=
            ApiMappingLegacyConflictResolution.keepCurrent) {
          conflicts.add(
            ApiMappingLegacyMappingConflict(
              standardName: standardName,
              lockWireName: existing.wireName,
              legacyWireName: legacy.wireName,
              sourcePath: legacy.sourcePath,
            ),
          );
        }
      }
    }
    if (conflicts.isNotEmpty) {
      return ApiMappingLegacyMappingProtectionResult(
        importedStandardNames: const <String>[],
        conflicts: List<ApiMappingLegacyMappingConflict>.unmodifiable(
          conflicts,
        ),
      );
    }
    final imported = <String>{...additions.keys, ...replacements.keys}.toList()
      ..sort();
    if (!apply || (additions.isEmpty && replacements.isEmpty)) {
      return const ApiMappingLegacyMappingProtectionResult(
        importedStandardNames: <String>[],
        conflicts: <ApiMappingLegacyMappingConflict>[],
      );
    }

    final mergedParameters = <String, api_mapping.MappingEntry>{
      ...lock.parameters,
      ...additions,
      ...replacements,
    };
    final updatedConfig = _configWithLegacySharedAliases(
      config,
      mergedParameters,
    );
    final backupDirectory = await _backupLegacyMappingFiles(
      mappingDirectory: mappingDirectory,
      configFile: configFile,
      lockFile: lockFile,
    );
    if (!identical(updatedConfig, config)) {
      await configFile.writeAsString(
        api_mapping.AppConfigCodec().encode(updatedConfig),
      );
    }
    await lockFile.writeAsString(
      api_mapping.MappingLockCodec().encode(
        api_mapping.MappingLock(
          schemaVersion: lock.schemaVersion,
          app: lock.app,
          seedFingerprint: lock.seedFingerprint,
          parameters: mergedParameters,
        ),
      ),
    );
    return ApiMappingLegacyMappingProtectionResult(
      importedStandardNames: List<String>.unmodifiable(imported),
      conflicts: const <ApiMappingLegacyMappingConflict>[],
      backupDirectory: backupDirectory,
    );
  }

  Future<void> _updateConfig(
    String projectRoot,
    ApiMappingFormInput input,
  ) async {
    final configFile = File(
      path.join(projectRoot, 'tool/api_mapping/app_contract.yaml'),
    );
    if (!await configFile.exists()) {
      throw FileSystemException('未找到 app_contract.yaml，请先初始化', configFile.path);
    }
    final current = api_mapping.AppConfigCodec().parse(
      await configFile.readAsString(),
      sourceName: configFile.path,
    );
    final updated = api_mapping.AppConfig(
      schemaVersion: current.schemaVersion,
      app: _required(input.app, 'App 标识'),
      appVersion: _required(input.appVersion, '版本号'),
      appKey: input.appKey.trim(),
      namingSeed: current.namingSeed,
      templatePath: current.templatePath,
      generation: api_mapping.DartGenerationConfig(
        dartOutput: _required(input.dartOutput, '接口 Dart 输出路径'),
        classPrefix: _required(input.classPrefix, '接口类名前缀'),
        classSuffix: _required(input.classSuffix, '接口类名后缀'),
        mappedNameMember: _required(input.mappedNameMember, '接口名称成员名'),
      ),
      sensorMapping: api_mapping.SensorMappingConfig(
        localNamePrefix: _required(input.sensorLocalNamePrefix, '神策本地名前缀'),
        dartOutput: _required(input.sensorDartOutput, '神策 Dart 输出路径'),
        eventClassName: _required(input.sensorEventClassName, '神策事件类名'),
        eventPropertyClassName: _required(
          input.sensorEventPropertyClassName,
          '神策事件属性类名',
        ),
        userPropertyClassName: _required(
          input.sensorUserPropertyClassName,
          '神策用户属性类名',
        ),
      ),
      backendTrackMapping: api_mapping.BackendTrackMappingConfig(
        localNamePrefix: _required(input.backendLocalNamePrefix, '后台埋点本地名前缀'),
        dartOutput: _required(input.backendDartOutput, '后台埋点 Dart 输出路径'),
        eventClassName: _required(input.backendEventClassName, '后台埋点事件类名'),
      ),
      endpoints: input.endpoints
          .map(
            (item) => api_mapping.AppEndpointConfig(
              contract: _required(item.contract, 'endpoint contract'),
              mappedName: _required(item.mappedName, 'endpoint mappedName'),
              includeRequest: item.includeRequest,
              excludeRequest: item.excludeRequest,
              includeResponse: item.includeResponse,
              excludeResponse: item.excludeResponse,
            ),
          )
          .toList(),
      customParameters: input.customParameters
          .map(
            (parameter) => api_mapping.AppCustomParameterConfig(
              standardName: _required(parameter.standardName, '自定义字段原始名'),
              dartType: _required(parameter.dartType, '自定义字段 Dart 类型'),
              description: parameter.description,
              required: parameter.required,
              scope: parameter.scope,
            ),
          )
          .toList(),
      legacySharedAliases: current.legacySharedAliases,
    );
    await configFile.writeAsString(
      api_mapping.AppConfigCodec().encode(updated),
    );
  }

  Future<Map<String, _LegacyMappingCandidate>> _readLegacyMappings(
    String projectRoot,
    api_mapping.AppConfig config,
  ) async {
    final sources = <String>[
      _withinProject(projectRoot, config.templatePath),
      path.join(projectRoot, 'tool/api_mapping/full_parameter_mapping.csv'),
    ];
    final mappings = <String, _LegacyMappingCandidate>{};
    for (final sourcePath in sources) {
      final file = File(sourcePath);
      if (!await file.exists()) continue;
      final template = api_mapping.TemplateCsv.parse(await file.readAsString());
      for (final entry in template.existingMappings.entries) {
        final existing = mappings[entry.key];
        if (existing != null) {
          // The editable template is authoritative. The full export is only a
          // fallback for legacy projects that do not have a populated template.
          continue;
        }
        mappings[entry.key] = _LegacyMappingCandidate(
          wireName: entry.value,
          sourcePath: sourcePath,
        );
      }
    }
    return mappings;
  }

  api_mapping.AppConfig _configWithLegacySharedAliases(
    api_mapping.AppConfig config,
    Map<String, api_mapping.MappingEntry> parameters,
  ) {
    final namesByAlias = <String, Set<String>>{};
    for (final entry in parameters.entries) {
      namesByAlias
          .putIfAbsent(entry.value.wireName, () => <String>{})
          .add(entry.key);
    }
    final mergedAliases = <String, Set<String>>{
      for (final entry in config.legacySharedAliases.entries)
        entry.key: <String>{...entry.value},
    };
    var changed = false;
    for (final entry in namesByAlias.entries) {
      if (entry.value.length < 2) continue;
      final existing = mergedAliases[entry.key];
      if (existing != null &&
          existing.length == entry.value.length &&
          existing.containsAll(entry.value)) {
        continue;
      }
      mergedAliases[entry.key] = entry.value;
      changed = true;
    }
    if (!changed) return config;
    return api_mapping.AppConfig(
      schemaVersion: config.schemaVersion,
      app: config.app,
      appVersion: config.appVersion,
      appKey: config.appKey,
      namingSeed: config.namingSeed,
      templatePath: config.templatePath,
      generation: config.generation,
      sensorMapping: config.sensorMapping,
      backendTrackMapping: config.backendTrackMapping,
      endpoints: config.endpoints,
      customParameters: config.customParameters,
      legacySharedAliases: mergedAliases,
    );
  }

  Future<String> _backupLegacyMappingFiles({
    required String mappingDirectory,
    required File configFile,
    required File lockFile,
  }) async {
    final timestamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[^0-9]'),
      '',
    );
    final directory = Directory(
      path.join(mappingDirectory, 'xwtool_legacy_backups', timestamp),
    );
    await directory.create(recursive: true);
    await configFile.copy(path.join(directory.path, 'app_contract.yaml'));
    if (await lockFile.exists()) {
      await lockFile.copy(
        path.join(directory.path, 'parameter_alias.lock.yaml'),
      );
    }
    return directory.path;
  }

  String _withinProject(String projectRoot, String value) {
    final expanded = _expandHome(value);
    return path.isAbsolute(expanded)
        ? path.normalize(expanded)
        : path.join(projectRoot, expanded);
  }

  String _legacyMappingConflictMessage(
    List<ApiMappingLegacyMappingConflict> conflicts,
  ) {
    final preview = conflicts
        .take(5)
        .map(
          (conflict) =>
              '${conflict.standardName}: lock=${conflict.lockWireName}，'
              '历史 CSV=${conflict.legacyWireName}',
        )
        .join('\n');
    final suffix = conflicts.length > 5
        ? '\n另有 ${conflicts.length - 5} 个冲突。'
        : '';
    return '检测到历史字段映射冲突，已停止同步且未写入任何映射。\n$preview$suffix';
  }

  String _normalizeProjectRoot(String value) {
    final trimmed = _required(value, '项目目录');
    return path.normalize(_expandHome(trimmed));
  }

  String _expandHome(String value) {
    if (value == '~') return Platform.environment['HOME'] ?? value;
    if (value.startsWith('~/')) {
      final home = Platform.environment['HOME'];
      if (home == null || home.isEmpty) return value;
      return path.join(home, value.substring(2));
    }
    return value;
  }

  String _required(String value, String label) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw FormatException('$label 不能为空');
    }
    return trimmed;
  }

  Future<String> _readOptionalText(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  Future<String> _loadTemplateText(
    String projectRoot,
    String userPath,
    String assetPath,
  ) async {
    if (userPath.trim().isNotEmpty) {
      return File(_resolveInputPath(projectRoot, userPath)).readAsString();
    }
    return rootBundle.loadString(assetPath);
  }

  Future<List<int>> _loadTemplateBytes(
    String projectRoot,
    String userPath,
    String assetPath,
  ) async {
    if (userPath.trim().isNotEmpty) {
      return File(_resolveInputPath(projectRoot, userPath)).readAsBytes();
    }
    final data = await rootBundle.load(assetPath);
    return data.buffer
        .asUint8List(data.offsetInBytes, data.lengthInBytes)
        .toList(growable: false);
  }

  String _resolveInputPath(String projectRoot, String value) {
    final expanded = _expandHome(value.trim());
    return path.isAbsolute(expanded)
        ? path.normalize(expanded)
        : path.normalize(path.join(projectRoot, expanded));
  }

  Future<String> _materializeContractDirectory() async {
    final sourceDirectory = await _activeContractDirectoryOrNull();
    if (sourceDirectory != null) return sourceDirectory.path;
    final directory = Directory(
      path.join(Directory.systemTemp.path, 'xwtool-api-mapping-contracts'),
    );
    await directory.create(recursive: true);
    final assets = await _contractAssetKeys();
    for (final asset in assets) {
      final data = await rootBundle.load(asset);
      final relativePath = asset.substring('$_contractsAssetRoot/'.length);
      final output = File(path.join(directory.path, relativePath));
      await output.parent.create(recursive: true);
      await output.writeAsBytes(
        data.buffer
            .asUint8List(data.offsetInBytes, data.lengthInBytes)
            .toList(growable: false),
      );
    }
    return directory.path;
  }

  Future<api_mapping.EndpointContract> _loadEndpointContract(
    String contractName,
  ) async {
    final sourceDirectory = await _activeContractDirectoryOrNull();
    final loader = api_mapping.EndpointContractLoader();
    if (sourceDirectory != null) {
      final file = File(path.join(sourceDirectory.path, contractName));
      if (await file.exists()) {
        return loader.parse(await file.readAsString(), sourceName: file.path);
      }
    }
    final asset = '$_contractsAssetRoot/$contractName';
    return loader.parse(await rootBundle.loadString(asset), sourceName: asset);
  }

  Future<String> refreshContractsFromSwagger(String swaggerSource) async {
    final source = swaggerSource.trim();
    if (source.isEmpty) {
      throw const FormatException('Swagger 来源不能为空');
    }
    final toolRoot = await _findToolProjectRoot();
    final cliRoot = path.join(toolRoot, 'third_party/api_mapping_cli');
    final script = File(path.join(cliRoot, 'tool/sync_swagger_contracts.dart'));
    if (!await script.exists()) {
      throw FileSystemException('未找到 Swagger contract 同步脚本', script.path);
    }
    final contractDirectory = (await _localContractDirectory()).path;
    await Directory(contractDirectory).create(recursive: true);
    final templatePath = path.join(cliRoot, 'legacy_mapping.csv');
    final swaggerPath = await _prepareSwaggerFile(source);
    final dart = await _resolveDartExecutable();
    final result = await Process.run(dart, [
      'run',
      'tool/sync_swagger_contracts.dart',
      '--swagger',
      swaggerPath,
      '--contracts',
      contractDirectory,
      '--template',
      templatePath,
    ], workingDirectory: cliRoot);
    if (result.exitCode != 0) {
      throw ProcessException(
        dart,
        const ['run', 'tool/sync_swagger_contracts.dart'],
        [
          result.stdout.toString(),
          result.stderr.toString(),
        ].where((value) => value.trim().isNotEmpty).join('\n'),
        result.exitCode,
      );
    }
    return [
      '已刷新 Swagger contracts。',
      result.stdout.toString().trim(),
    ].where((value) => value.isNotEmpty).join('\n');
  }

  Future<ApiMappingContractImportResult> refreshContractsFromGitRepository({
    String repositoryUrl = mappingRepositoryUrl,
    String branch = mappingRepositoryBranch,
  }) async {
    final cloneDirectory = Directory(
      path.join(
        Directory.systemTemp.path,
        'xwtool-api-mapping-git-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    try {
      final clone = await Process.run('git', [
        'clone',
        '--depth',
        '1',
        '--branch',
        branch,
        repositoryUrl,
        cloneDirectory.path,
      ]);
      if (clone.exitCode != 0) {
        throw ProcessException(
          'git',
          const ['clone'],
          [
            clone.stdout.toString(),
            clone.stderr.toString(),
          ].where((value) => value.trim().isNotEmpty).join('\n'),
          clone.exitCode,
        );
      }
      final revisionResult = await Process.run('git', const [
        'rev-parse',
        '--short=8',
        'HEAD',
      ], workingDirectory: cloneDirectory.path);
      final imported = await importContractsFromDirectory(
        cloneDirectory,
        sourceLabel: 'Git 仓库 $branch',
      );
      return ApiMappingContractImportResult(
        contractCount: imported.contractCount,
        sourceLabel: imported.sourceLabel,
        revision: revisionResult.exitCode == 0
            ? revisionResult.stdout.toString().trim()
            : null,
      );
    } finally {
      if (await cloneDirectory.exists()) {
        await cloneDirectory.delete(recursive: true);
      }
    }
  }

  Future<ApiMappingContractImportResult> importContractsFromDirectory(
    Directory repositoryDirectory, {
    required String sourceLabel,
  }) async {
    final sourceDirectory = Directory(
      path.join(repositoryDirectory.path, 'contracts', 'endpoints'),
    );
    if (!await sourceDirectory.exists()) {
      throw FileSystemException(
        '未找到 contracts/endpoints 接口契约目录',
        sourceDirectory.path,
      );
    }
    final files = await sourceDirectory
        .list(recursive: true)
        .where((entity) => entity is File && _isContractFile(entity))
        .cast<File>()
        .toList();
    if (files.isEmpty) {
      throw FileSystemException('接口契约目录中没有 YAML 文件', sourceDirectory.path);
    }
    final loader = api_mapping.EndpointContractLoader();
    for (final file in files) {
      loader.parse(await file.readAsString(), sourceName: file.path);
    }

    final destination = await _localContractDirectory();
    await _replaceDirectoryContents(sourceDirectory, destination, files);
    return ApiMappingContractImportResult(
      contractCount: files.length,
      sourceLabel: sourceLabel,
    );
  }

  Future<void> _replaceDirectoryContents(
    Directory source,
    Directory destination,
    List<File> sourceFiles,
  ) async {
    await destination.parent.create(recursive: true);
    final stage = Directory(
      path.join(
        destination.parent.path,
        '.xwtool-contract-stage-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    final backup = Directory(
      path.join(
        destination.parent.path,
        '.xwtool-contract-backup-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    var movedExisting = false;
    try {
      await stage.create(recursive: true);
      for (final sourceFile in sourceFiles) {
        final relativePath = path.relative(sourceFile.path, from: source.path);
        final target = File(path.join(stage.path, relativePath));
        await target.parent.create(recursive: true);
        await sourceFile.copy(target.path);
      }
      if (await destination.exists()) {
        await destination.rename(backup.path);
        movedExisting = true;
      }
      await stage.rename(destination.path);
      if (movedExisting && await backup.exists()) {
        await backup.delete(recursive: true);
      }
    } on Object {
      if (movedExisting &&
          !await destination.exists() &&
          await backup.exists()) {
        await backup.rename(destination.path);
      }
      rethrow;
    } finally {
      if (await stage.exists()) await stage.delete(recursive: true);
      if (await backup.exists() && await destination.exists()) {
        await backup.delete(recursive: true);
      }
    }
  }

  Future<String> _prepareSwaggerFile(String source) async {
    final uri = Uri.tryParse(source);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      final client = HttpClient();
      try {
        final request = await client.getUrl(uri);
        final response = await request.close();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpException(
            'Swagger 下载失败，HTTP ${response.statusCode}',
            uri: uri,
          );
        }
        final bytes = await response.fold<List<int>>(
          <int>[],
          (previous, chunk) => previous..addAll(chunk),
        );
        final file = File(
          path.join(
            Directory.systemTemp.path,
            'xwtool-swagger-${DateTime.now().microsecondsSinceEpoch}.json',
          ),
        );
        await file.writeAsBytes(bytes, flush: true);
        return file.path;
      } finally {
        client.close(force: true);
      }
    }
    final expanded = _expandHome(source);
    final file = File(
      path.isAbsolute(expanded)
          ? path.normalize(expanded)
          : path.normalize(path.join(Directory.current.path, expanded)),
    );
    if (!await file.exists()) {
      throw FileSystemException('未找到 Swagger JSON 文件', file.path);
    }
    return file.path;
  }

  Future<String> _resolveDartExecutable() async {
    for (final candidate in const [
      '/opt/homebrew/bin/dart',
      '/usr/local/bin/dart',
    ]) {
      if (await File(candidate).exists()) return candidate;
    }
    final which = await Process.run('/bin/zsh', ['-lc', 'command -v dart']);
    if (which.exitCode == 0) {
      final resolved = which.stdout.toString().trim();
      if (resolved.isNotEmpty) return resolved;
    }
    return 'dart';
  }

  Future<Directory?> _sourceContractDirectoryOrNull() async {
    final root = await _findToolProjectRootOrNull();
    if (root == null) return null;
    final directory = Directory(
      path.join(root, 'third_party/api_mapping_cli/contracts/endpoints'),
    );
    return directory.existsSync() ? directory : null;
  }

  Future<Directory?> _activeContractDirectoryOrNull() async {
    final local = await _localContractDirectory();
    if (await _containsContractFiles(local)) return local;
    return _sourceContractDirectoryOrNull();
  }

  Future<Directory> _localContractDirectory() async {
    final override = _localContractDirectoryOverride;
    if (override != null) return override;
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      return Directory(
        path.join(
          Directory.systemTemp.path,
          'xwtool',
          'api_mapping',
          'contracts',
          'endpoints',
        ),
      );
    }
    return Directory(
      path.join(
        home,
        'Library',
        'Application Support',
        'xw_tool',
        'api_mapping',
        'contracts',
        'endpoints',
      ),
    );
  }

  Future<bool> _containsContractFiles(Directory directory) async {
    if (!await directory.exists()) return false;
    await for (final entity in directory.list(recursive: true)) {
      if (entity is File && _isContractFile(entity)) return true;
    }
    return false;
  }

  static bool _isContractFile(File file) {
    final extension = path.extension(file.path).toLowerCase();
    return extension == '.yaml' || extension == '.yml';
  }

  Future<String> _findToolProjectRoot() async {
    final root = await _findToolProjectRootOrNull();
    if (root != null) return root;
    throw const FileSystemException(
      '未找到 XWTool 源码目录，无法刷新内置 contract。请从 XWTool 源码构建目录运行此工具。',
    );
  }

  Future<String?> _findToolProjectRootOrNull() async {
    final starts = <String>{
      Directory.current.path,
      path.dirname(Platform.resolvedExecutable),
    };
    for (final start in starts) {
      var directory = Directory(path.normalize(start));
      while (true) {
        final script = File(
          path.join(
            directory.path,
            'third_party/api_mapping_cli/tool/sync_swagger_contracts.dart',
          ),
        );
        if (await script.exists()) return directory.path;
        final parent = directory.parent;
        if (parent.path == directory.path) break;
        directory = parent;
      }
    }
    return null;
  }

  Future<List<String>> _contractAssetKeys() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return manifest
        .listAssets()
        .whereType<String>()
        .where(
          (key) =>
              key.startsWith('$_contractsAssetRoot/') && key.endsWith('.yaml'),
        )
        .toList()
      ..sort((a, b) => path.basename(a).compareTo(path.basename(b)));
  }

  String _newNamingSeed() {
    final random = Random.secure();
    return base64UrlEncode(
      List<int>.generate(18, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
  }

  List<String> _generatedInitFiles(String projectRoot) {
    return <String>[
      'tool/api_mapping/app_contract.yaml',
      'tool/api_mapping/parameter_template.csv',
      'tool/api_mapping/sensor_mapping_template.xlsx',
      'tool/api_mapping/backend_track_mapping_template.xlsx',
      'tool/api_mapping/parameter_alias.lock.yaml',
      'tool/api_mapping/sensor_mapping.lock.yaml',
      'tool/api_mapping/backend_track_mapping.lock.yaml',
      'tool/api_mapping/init_report.md',
    ];
  }
}

class _LegacyMappingCandidate {
  const _LegacyMappingCandidate({
    required this.wireName,
    required this.sourcePath,
  });

  final String wireName;
  final String sourcePath;
}

List<ApiMappingEndpointInput> parseApiMappingEndpoints(String input) {
  final endpoints = <ApiMappingEndpointInput>[];
  ApiMappingEndpointInput? current;
  final filters = <String, Set<String>>{};

  void flush() {
    final endpoint = current;
    if (endpoint == null) return;
    endpoints.add(
      ApiMappingEndpointInput(
        contract: endpoint.contract,
        mappedName: endpoint.mappedName,
        includeRequest: filters['includeRequest'] ?? const <String>{},
        excludeRequest: filters['excludeRequest'] ?? const <String>{},
        includeResponse: filters['includeResponse'] ?? const <String>{},
        excludeResponse: filters['excludeResponse'] ?? const <String>{},
      ),
    );
    current = null;
    filters.clear();
  }

  for (final rawLine in const LineSplitter().convert(input)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final filterMatch = RegExp(
      r'^(includeRequest|excludeRequest|includeResponse|excludeResponse)\s*[:=]\s*(.*)$',
    ).firstMatch(line);
    if (filterMatch != null) {
      if (current == null) {
        throw FormatException('字段裁剪配置必须跟在 Endpoint 后：$line');
      }
      final key = filterMatch.group(1)!;
      if (filters.containsKey(key)) {
        throw FormatException('字段裁剪配置重复：$key');
      }
      filters[key] = _parseEndpointFilterValues(filterMatch.group(2)!);
      continue;
    }
    flush();
    final parts = line.contains('=>')
        ? line.split('=>')
        : line.contains(',')
        ? line.split(',')
        : line.split(RegExp(r'\s+'));
    if (parts.length < 2) {
      throw FormatException('Endpoint 格式错误：$line');
    }
    current = ApiMappingEndpointInput(
      contract: parts.first.trim(),
      mappedName: parts.sublist(1).join(' ').trim(),
    );
  }
  flush();
  for (final endpoint in endpoints) {
    _rejectMixedEndpointFilters(
      endpoint.includeRequest,
      endpoint.excludeRequest,
      label: '${endpoint.contract} request',
    );
    _rejectMixedEndpointFilters(
      endpoint.includeResponse,
      endpoint.excludeResponse,
      label: '${endpoint.contract} response',
    );
  }
  return endpoints;
}

Set<String> _parseEndpointFilterValues(String raw) {
  final values = raw
      .split(RegExp(r'[,，\s]+'))
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toSet();
  if (values.isEmpty) {
    throw FormatException('字段裁剪配置不能为空：$raw');
  }
  return values;
}

void _rejectMixedEndpointFilters(
  Set<String> include,
  Set<String> exclude, {
  required String label,
}) {
  if (include.isEmpty || exclude.isEmpty) return;
  throw FormatException('$label 不能同时配置 include 和 exclude');
}

String formatApiMappingEndpoints(List<ApiMappingEndpointInput> endpoints) {
  return endpoints.map(_formatApiMappingEndpoint).join('\n');
}

String _formatApiMappingEndpoint(ApiMappingEndpointInput endpoint) {
  final buffer = StringBuffer()
    ..write('${endpoint.contract} => ${endpoint.mappedName}');
  _writeEndpointFilterLine(buffer, 'includeRequest', endpoint.includeRequest);
  _writeEndpointFilterLine(buffer, 'excludeRequest', endpoint.excludeRequest);
  _writeEndpointFilterLine(buffer, 'includeResponse', endpoint.includeResponse);
  _writeEndpointFilterLine(buffer, 'excludeResponse', endpoint.excludeResponse);
  return buffer.toString();
}

void _writeEndpointFilterLine(
  StringBuffer buffer,
  String key,
  Set<String> values,
) {
  if (values.isEmpty) return;
  final sorted = values.toList()..sort();
  buffer.write('\n  $key: ${sorted.join(', ')}');
}
