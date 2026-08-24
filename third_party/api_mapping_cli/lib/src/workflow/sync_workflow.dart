import 'dart:io';

import 'package:path/path.dart' as p;

import '../config/app_config_codec.dart';
import '../config/endpoint_contract_loader.dart';
import '../config/generated_output_lock_codec.dart';
import '../config/mapping_lock_codec.dart';
import '../config/tracking_lock_codec.dart';
import '../csv/template_csv.dart';
import '../errors/tool_failure.dart';
import '../generation/csv_generator.dart';
import '../generation/dart_model_generator.dart';
import '../generation/markdown_generator.dart';
import '../generation/tracking_dart_generator.dart';
import '../generation/tracking_markdown_generator.dart';
import '../io/atomic_file_set_writer.dart';
import '../io/project_output_path_validator.dart';
import '../mapping/mapping_planner.dart';
import '../mapping/tracking_mapping_planner.dart';
import '../model/endpoint_contract.dart';
import '../model/generated_output_lock.dart';
import '../model/mapping_lock.dart';
import '../model/mapping_plan.dart';
import '../model/tracking_mapping.dart';
import '../xlsx/backend_track_mapping_workbook.dart';
import '../xlsx/sensor_mapping_workbook.dart';

final class SyncRequest {
  const SyncRequest(
      {required this.projectRoot, required this.contractDirectory});
  final String projectRoot;
  final String contractDirectory;
}

final class SyncResult {
  const SyncResult({
    required this.bundle,
    required this.apiPlan,
    this.trackingPlan,
  });

  final ArtifactBundle bundle;
  final MappingPlan apiPlan;
  final TrackingMappingPlan? trackingPlan;

  /// Backward-compatible API mapping plan accessor.
  MappingPlan get plan => apiPlan;
}

final class SyncWorkflow {
  SyncWorkflow({ArtifactBundleWriter? writer})
      : _writer = writer ?? AtomicFileSetWriter();

  final ArtifactBundleWriter _writer;

  static const generatedOutputLockPath =
      'tool/api_mapping/generated_output.lock.yaml';
  static const sensorTemplatePath =
      'tool/api_mapping/sensor_mapping_template.xlsx';
  static const backendTrackTemplatePath =
      'tool/api_mapping/backend_track_mapping_template.xlsx';
  static const fullSensorMappingPath =
      'tool/api_mapping/full_sensor_mapping.xlsx';
  static const fullBackendTrackMappingPath =
      'tool/api_mapping/full_backend_track_mapping.xlsx';

  Future<SyncResult> build(SyncRequest request) async {
    final projectRoot = p.normalize(request.projectRoot);
    final configPath =
        p.join(projectRoot, 'tool/api_mapping/app_contract.yaml');
    final config = const AppConfigCodec()
        .parse(await File(configPath).readAsString(), sourceName: configPath);
    final previousOutputs = await _previousOutputs(projectRoot);
    final destinations = <String>[
      config.generation.dartOutput,
      config.sensorMapping.dartOutput,
      config.backendTrackMapping.dartOutput,
      ...previousOutputs.values,
    ];
    await const ProjectOutputPathValidator()
        .validateResolvedDestinations(projectRoot, destinations);
    await _validatePreviousOutputs(
        projectRoot, previousOutputs, <String, String>{
      'api': config.generation.dartOutput,
      'sensor': config.sensorMapping.dartOutput,
      'backendTrack': config.backendTrackMapping.dartOutput,
    });

    final apiLockPath =
        p.join(projectRoot, 'tool/api_mapping/parameter_alias.lock.yaml');
    final sensorLockPath =
        p.join(projectRoot, 'tool/api_mapping/sensor_mapping.lock.yaml');
    final backendLockPath =
        p.join(projectRoot, 'tool/api_mapping/backend_track_mapping.lock.yaml');
    final apiLock = const MappingLockCodec()
        .parse(await File(apiLockPath).readAsString(), sourceName: apiLockPath);
    final sensorLock = const SensorMappingLockCodec().parse(
        await File(sensorLockPath).readAsString(),
        sourceName: sensorLockPath);
    final backendLock = const BackendTrackMappingLockCodec().parse(
        await File(backendLockPath).readAsString(),
        sourceName: backendLockPath);
    final apiTemplate = TemplateCsv.parse(
        await File(_withinProject(projectRoot, config.templatePath))
            .readAsString());
    final sensorWorkbook = SensorMappingWorkbook.parse(
        await File(p.join(projectRoot, sensorTemplatePath)).readAsBytes(),
        sourceName: sensorTemplatePath);
    final backendWorkbook = BackendTrackMappingWorkbook.parse(
        await File(p.join(projectRoot, backendTrackTemplatePath)).readAsBytes(),
        sourceName: backendTrackTemplatePath);

    final contractDirectory = p.isAbsolute(request.contractDirectory)
        ? p.normalize(request.contractDirectory)
        : p.join(projectRoot, request.contractDirectory);
    final contracts = <String, EndpointContract>{};
    for (final endpoint in config.endpoints) {
      final path = p.join(contractDirectory, endpoint.contract);
      contracts[endpoint.contract] = const EndpointContractLoader()
          .parse(await File(path).readAsString(), sourceName: path);
    }
    final apiPlan = const MappingPlanner()
        .plan(config: config, contracts: contracts, lock: apiLock);
    final trackingPlan = const TrackingMappingPlanner().plan(
        config: config,
        sensorRows: sensorWorkbook.rows,
        backendTrackRows: backendWorkbook.rows,
        sensorLock: sensorLock,
        backendTrackLock: backendLock);
    final documentationPlan = _documentationPlan(trackingPlan);
    final sensorNames = <SensorMappingIdentity, String>{
      for (final entry in trackingPlan.sensorLock.mappings.entries)
        entry.key: entry.value.localName,
    };
    final backendNames = <String, String>{
      for (final entry in trackingPlan.backendTrackLock.events.entries)
        entry.key: entry.value.localName,
    };
    final newOutputs = <String, String>{
      'api': config.generation.dartOutput,
      'sensor': config.sensorMapping.dartOutput,
      'backendTrack': config.backendTrackMapping.dartOutput,
    };
    final textFiles = <String, String>{
      'tool/api_mapping/parameter_alias.lock.yaml':
          const MappingLockCodec().encode(apiPlan.lock),
      'tool/api_mapping/sensor_mapping.lock.yaml':
          const SensorMappingLockCodec().encode(trackingPlan.sensorLock),
      'tool/api_mapping/backend_track_mapping.lock.yaml':
          const BackendTrackMappingLockCodec()
              .encode(trackingPlan.backendTrackLock),
      'tool/api_mapping/generated_docs.md':
          const MarkdownGenerator().generate(apiPlan),
      'tool/api_mapping/generated_sensor_docs.md':
          const TrackingMarkdownGenerator().generateSensor(documentationPlan),
      'tool/api_mapping/generated_backend_track_docs.md':
          const TrackingMarkdownGenerator()
              .generateBackendTrack(documentationPlan),
      'tool/api_mapping/full_parameter_mapping.csv': const CsvGenerator()
          .generate(template: apiTemplate, lock: apiPlan.lock),
      'tool/api_mapping/change_report.md':
          _changeReport(config.appVersion, apiPlan, trackingPlan, newOutputs),
      generatedOutputLockPath: const GeneratedOutputLockCodec().encode(
          GeneratedOutputLock(
              schemaVersion: 1,
              apiDartOutput: newOutputs['api']!,
              sensorDartOutput: newOutputs['sensor']!,
              backendTrackDartOutput: newOutputs['backendTrack']!)),
      newOutputs['api']!: const DartModelGenerator()
          .generate(apiPlan, generation: config.generation),
      newOutputs['sensor']!: const TrackingDartGenerator()
          .generateSensor(trackingPlan, config.sensorMapping),
      newOutputs['backendTrack']!: const TrackingDartGenerator()
          .generateBackendTrack(trackingPlan, config.backendTrackMapping),
    };
    final deletePaths = <String>{
      for (final entry in previousOutputs.entries)
        if (entry.value != newOutputs[entry.key]) entry.value,
    };
    return SyncResult(
        bundle: ArtifactBundle(textFiles,
            binaryFiles: <String, List<int>>{
              fullSensorMappingPath: sensorWorkbook.render(
                  appKey: config.appKey, localNames: sensorNames),
              fullBackendTrackMappingPath: backendWorkbook.render(
                  appKey: config.appKey, localNames: backendNames),
            },
            deletePaths: deletePaths),
        apiPlan: apiPlan,
        trackingPlan: trackingPlan);
  }

  Future<SyncResult> sync(SyncRequest request) async {
    final result = await build(request);
    await _validateHistoricalMappings(request.projectRoot, result.apiPlan.lock,
        result.trackingPlan!.sensorLock, result.trackingPlan!.backendTrackLock);
    await _writer.write(request.projectRoot, result.bundle);
    return result;
  }

  String _withinProject(String root, String path) =>
      p.isAbsolute(path) ? path : p.join(root, path);

  Future<void> _validateHistoricalMappings(
      String projectRoot,
      MappingLock apiLock,
      SensorMappingLock sensorLock,
      BackendTrackMappingLock backendLock) async {
    final config = const AppConfigCodec().parse(
        await File(p.join(projectRoot, 'tool/api_mapping/app_contract.yaml'))
            .readAsString(),
        sourceName: 'tool/api_mapping/app_contract.yaml');
    final apiTemplates = <TemplateCsv>[
      TemplateCsv.parse(
          await File(_withinProject(projectRoot, config.templatePath))
              .readAsString())
    ];
    final apiSnapshot = File(
        p.join(projectRoot, 'tool/api_mapping/full_parameter_mapping.csv'));
    if (await apiSnapshot.exists()) {
      apiTemplates.add(TemplateCsv.parse(await apiSnapshot.readAsString()));
    }
    for (final template in apiTemplates) {
      for (final entry in template.existingMappings.entries) {
        final planned = apiLock.parameters[entry.key];
        if (planned == null || planned.wireName != entry.value) {
          throw _historyFailure('mapping_history.mutation', entry.key,
              entry.value, planned?.wireName);
        }
      }
    }
    final sensorSnapshot = File(p.join(projectRoot, fullSensorMappingPath));
    if (await sensorSnapshot.exists()) {
      final workbook = SensorMappingWorkbook.parse(
          await sensorSnapshot.readAsBytes(),
          sourceName: sensorSnapshot.path);
      for (final row in workbook.rows) {
        final planned = sensorLock.mappings[row.identity];
        if (row.importedLocalName != null &&
            (planned == null || planned.localName != row.importedLocalName)) {
          throw _historyFailure(
              'tracking_history.mutation',
              row.identity.reportName,
              row.importedLocalName,
              planned?.localName);
        }
      }
    }
    final backendSnapshot =
        File(p.join(projectRoot, fullBackendTrackMappingPath));
    if (await backendSnapshot.exists()) {
      final workbook = BackendTrackMappingWorkbook.parse(
          await backendSnapshot.readAsBytes(),
          sourceName: backendSnapshot.path);
      for (final row in workbook.rows) {
        final planned = backendLock.events[row.reportEventId];
        if (row.importedLocalName != null &&
            (planned == null || planned.localName != row.importedLocalName)) {
          throw _historyFailure('tracking_history.mutation', row.reportEventId,
              row.importedLocalName, planned?.localName);
        }
      }
    }
  }

  ToolFailure _historyFailure(
          String code, String identity, String? previous, String? planned) =>
      ToolFailure(
          code: code,
          message: 'Existing mappings are append-only during sync.',
          details: <String, Object?>{
            'identity': identity,
            'previousLocalName': previous,
            'plannedLocalName': planned
          });

  TrackingMappingPlan _documentationPlan(TrackingMappingPlan plan) {
    final activeSensor = <SensorMappingIdentity>{
      for (final mapping in plan.sensorMappings) mapping.row.identity,
    };
    final activeBackend = <String>{
      for (final mapping in plan.backendTrackMappings)
        mapping.row.reportEventId,
    };
    return TrackingMappingPlan(
      sensorLock: plan.sensorLock,
      backendTrackLock: plan.backendTrackLock,
      sensorMappings: plan.sensorMappings,
      backendTrackMappings: plan.backendTrackMappings,
      newSensorIdentities: plan.newSensorIdentities,
      newBackendTrackIds: plan.newBackendTrackIds,
      retainedSensorIdentities: plan.sensorLock.mappings.keys
          .where((identity) => !activeSensor.contains(identity))
          .toSet(),
      retainedBackendTrackIds: plan.backendTrackLock.events.keys
          .where((id) => !activeBackend.contains(id))
          .toSet(),
    );
  }

  Future<Map<String, String>> _previousOutputs(String projectRoot) async {
    final file = File(p.join(projectRoot, generatedOutputLockPath));
    if (!await file.exists()) return const <String, String>{};
    final lock = const GeneratedOutputLockCodec()
        .parse(await file.readAsString(), sourceName: file.path);
    return <String, String>{
      'api': lock.apiDartOutput,
      'sensor': lock.sensorDartOutput,
      'backendTrack': lock.backendTrackDartOutput
    };
  }

  Future<void> _validatePreviousOutputs(String root,
      Map<String, String> previous, Map<String, String> current) async {
    for (final entry in previous.entries) {
      if (entry.value == current[entry.key]) continue;
      final file = File(p.join(root, entry.value));
      if (!await file.exists()) continue;
      final contents = await file.readAsString();
      const marker =
          '// GENERATED CODE - DO NOT MODIFY BY HAND.\n// Generated by api_mapping_cli.\n';
      if (!contents.startsWith(marker)) {
        throw ToolFailure(
            code: 'generated_output_lock.target.unmanaged',
            message:
                'Refusing to delete a Dart file not generated by this tool.',
            details: <String, Object?>{'path': entry.value});
      }
    }
  }

  String _changeReport(String version, MappingPlan api,
      TrackingMappingPlan tracking, Map<String, String> outputs) {
    final apiNew = api.lock.parameters.entries
        .where((entry) =>
            entry.value.source == MappingSource.generated &&
            entry.value.introducedIn == version)
        .map((entry) => entry.key)
        .toList()
      ..sort();
    final sensorNew = tracking.sensorLock.mappings.entries
        .where((entry) =>
            entry.value.source == MappingSource.generated &&
            entry.value.introducedIn == version)
        .map((entry) => entry.key)
        .toList()
      ..sort((a, b) => a.hashMessage.compareTo(b.hashMessage));
    final backendNew = tracking.backendTrackLock.events.entries
        .where((entry) =>
            entry.value.source == MappingSource.generated &&
            entry.value.introducedIn == version)
        .map((entry) => entry.key)
        .toList()
      ..sort();
    final paths = <String>[
      'tool/api_mapping/parameter_alias.lock.yaml',
      'tool/api_mapping/sensor_mapping.lock.yaml',
      'tool/api_mapping/backend_track_mapping.lock.yaml',
      'tool/api_mapping/generated_docs.md',
      'tool/api_mapping/generated_sensor_docs.md',
      'tool/api_mapping/generated_backend_track_docs.md',
      'tool/api_mapping/full_parameter_mapping.csv',
      fullSensorMappingPath,
      fullBackendTrackMappingPath,
      'tool/api_mapping/change_report.md',
      generatedOutputLockPath,
      ...outputs.values
    ]..sort();
    return <String>[
      '# API mapping change report',
      '',
      '## New parameter mappings',
      if (apiNew.isEmpty)
        '- None.'
      else
        for (final name in apiNew)
          '- `$name` → `${api.lock.parameters[name]!.wireName}`',
      '',
      '## New Sensors Analytics mappings',
      if (sensorNew.isEmpty)
        '- None.'
      else
        for (final id in sensorNew)
          '- `${id.dataType.label}:${id.reportName}` → `${tracking.sensorLock.mappings[id]!.localName}`',
      '',
      '## New backend tracking mappings',
      if (backendNew.isEmpty)
        '- None.'
      else
        for (final id in backendNew)
          '- `$id` → `${tracking.backendTrackLock.events[id]!.localName}`',
      '',
      '## Generated file paths',
      for (final path in paths) '- `$path`',
      '',
    ].join('\n');
  }
}
