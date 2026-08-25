import '../config/dart_generation_config_validator.dart';
import '../csv/template_csv.dart';
import '../errors/tool_failure.dart';
import '../generation/dart_field_name_resolver.dart';
import '../mapping/alias_generator.dart';
import '../mapping/tracking_lock_initializer.dart';
import '../model/app_config.dart';
import '../model/mapping_lock.dart';
import '../model/mapping_plan.dart';
import '../model/tracking_mapping.dart';
import '../xlsx/backend_track_mapping_workbook.dart';
import '../xlsx/sensor_mapping_workbook.dart';

final class InitRequest {
  const InitRequest({
    required this.app,
    required this.appVersion,
    this.appKey = '',
    required this.namingSeed,
    required this.templatePath,
    required this.templateText,
    required this.generation,
    required this.sensorTemplateBytes,
    required this.backendTrackTemplateBytes,
    required this.sensorMapping,
    required this.backendTrackMapping,
  });

  final String app;
  final String appVersion;
  final String appKey;
  final String namingSeed;
  final String templatePath;
  final String templateText;
  final DartGenerationConfig generation;
  final List<int> sensorTemplateBytes;
  final List<int> backendTrackTemplateBytes;
  final SensorMappingConfig sensorMapping;
  final BackendTrackMappingConfig backendTrackMapping;
}

final class InitArtifacts {
  const InitArtifacts({
    required this.config,
    required this.lock,
    required this.sensorLock,
    required this.backendTrackLock,
    required this.reportMarkdown,
  });

  final AppConfig config;
  final MappingLock lock;
  final SensorMappingLock sensorLock;
  final BackendTrackMappingLock backendTrackLock;
  final String reportMarkdown;
}

final class InitWorkflow {
  const InitWorkflow();

  InitArtifacts plan(InitRequest request) {
    const DartGenerationConfigValidator().validate(
      request.generation,
      sourceName: 'init arguments',
    );
    final template = TemplateCsv.parse(request.templateText);
    final sensorWorkbook = SensorMappingWorkbook.parse(
      request.sensorTemplateBytes,
      sourceName: 'sensor mapping template',
    );
    final backendTrackWorkbook = BackendTrackMappingWorkbook.parse(
      request.backendTrackTemplateBytes,
      sourceName: 'backend tracking template',
    );
    final importedAppKeys = <String>{
      for (final row in sensorWorkbook.rows)
        if (row.importedAppKey != null) row.importedAppKey!,
      for (final row in backendTrackWorkbook.rows)
        if (row.importedAppKey != null) row.importedAppKey!,
    };
    if (importedAppKeys.length > 1) {
      throw ToolFailure(
        code: 'init.app_key.inconsistent',
        message: 'Imported tracking templates must use the same App key.',
        details: <String, Object?>{'appKeys': importedAppKeys.toList()..sort()},
      );
    }
    final parameters = <String, MappingEntry>{
      for (final entry in template.existingMappings.entries)
        entry.key: MappingEntry(
          wireName: entry.value,
          introducedIn: request.appVersion,
          source: MappingSource.imported,
          retained: true,
        ),
    };
    final config = AppConfig(
      schemaVersion: 1,
      app: request.app,
      appVersion: request.appVersion,
      appKey: request.appKey.trim(),
      namingSeed: request.namingSeed,
      templatePath: request.templatePath,
      generation: request.generation,
      sensorMapping: request.sensorMapping,
      backendTrackMapping: request.backendTrackMapping,
      endpoints: const <AppEndpointConfig>[],
      legacySharedAliases: const <String, Set<String>>{},
    );
    final lock = MappingLock(
      schemaVersion: 1,
      app: request.app,
      seedFingerprint: const AliasGenerator().seedFingerprint(
        request.namingSeed,
        appKey: request.appKey,
      ),
      parameters: parameters,
    );
    final initializer = const TrackingLockInitializer();
    final sensorLock = initializer.sensor(
      app: request.app,
      appVersion: request.appVersion,
      appKey: request.appKey,
      namingSeed: request.namingSeed,
      rows: sensorWorkbook.rows,
    );
    final backendTrackLock = initializer.backendTrack(
      app: request.app,
      appVersion: request.appVersion,
      appKey: request.appKey,
      namingSeed: request.namingSeed,
      rows: backendTrackWorkbook.rows,
    );
    return InitArtifacts(
      config: config,
      lock: lock,
      sensorLock: sensorLock,
      backendTrackLock: backendTrackLock,
      reportMarkdown: _report(
        template.sharedAliasGroups,
        parameters,
        request.generation.mappedNameMember,
        sensorImportedCount: sensorLock.mappings.length,
        backendTrackImportedCount: backendTrackLock.events.length,
        configuredAppKey: config.appKey,
        detectedAppKey: importedAppKeys.isEmpty ? null : importedAppKeys.single,
      ),
    );
  }

  String _report(
    Map<String, Set<String>> sharedAliasGroups,
    Map<String, MappingEntry> parameters,
    String mappedNameMember, {
    required int sensorImportedCount,
    required int backendTrackImportedCount,
    required String configuredAppKey,
    required String? detectedAppKey,
  }) {
    final buffer = StringBuffer('# Existing CSV import report\n');
    if (sharedAliasGroups.isEmpty) {
      buffer.writeln('\nNo shared legacy aliases were detected.');
    } else {
      buffer.writeln('\n## Shared legacy aliases requiring approval\n');
      for (final entry in sharedAliasGroups.entries) {
        final standardNames = entry.value.toList()..sort();
        buffer.writeln('- `${entry.key}`: ${standardNames.join(', ')}');
      }
    }

    final compatibilityFields = <ResolvedDartField>[
      for (final entry in parameters.entries)
        const DartFieldNameResolver().resolve(
          <ResolvedParameter>[
            ResolvedParameter(
              standardName: entry.key,
              wireName: entry.value.wireName,
              dartType: 'String',
              required: true,
              description: '',
            ),
          ],
          reservedNames: <String>{mappedNameMember},
        ).single,
    ].where((field) => field.usesCompatibilityName);
    buffer.writeln('\n## Dart compatibility identifiers\n');
    if (compatibilityFields.isEmpty) {
      buffer.writeln('No compatibility identifiers are required.');
    } else {
      for (final field in compatibilityFields) {
        buffer.writeln(
          '- `${field.parameter.standardName}`: `${field.parameter.wireName}` '
          'uses Dart field `${field.name}`.',
        );
      }
    }
    buffer.writeln('\n## Sensors Analytics import');
    buffer.writeln('Imported local names: $sensorImportedCount.');
    buffer.writeln('检测到的 App key: ${detectedAppKey ?? '无（空模板）'}。');
    buffer.writeln('\n## Backend tracking import');
    buffer.writeln('Imported local names: $backendTrackImportedCount.');
    buffer.writeln('检测到的 App key: ${detectedAppKey ?? '无（空模板）'}。');
    buffer.writeln('\n## App key next step');
    if (configuredAppKey.trim().isEmpty) {
      buffer.writeln(
        '`tool/api_mapping/app_contract.yaml` keeps `appKey` empty after init. '
        'It must be filled in manually before running `sync` or `check`.',
      );
      buffer.writeln('初始化后 `app_contract.yaml` 中的 `appKey` 仍为空，'
          '需由开发者手动填写后才能执行 `sync` 或 `check`。');
    } else {
      buffer.writeln('Configured App key: `$configuredAppKey`.');
      buffer.writeln('已配置 App key：`$configuredAppKey`。');
    }
    if (detectedAppKey != null) {
      buffer.writeln(
        'The detected imported App key `$detectedAppKey` can be used as a reference.',
      );
      buffer.writeln('检测到的导入 App key `$detectedAppKey` 可作为填写参考。');
    }
    return buffer.toString();
  }
}
