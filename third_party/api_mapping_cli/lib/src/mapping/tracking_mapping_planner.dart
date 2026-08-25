import '../errors/tool_failure.dart';
import '../model/app_config.dart';
import '../model/mapping_lock.dart';
import '../model/tracking_mapping.dart';
import 'alias_generator.dart';

final class TrackingMappingPlanner {
  const TrackingMappingPlanner();

  TrackingMappingPlan plan({
    required AppConfig config,
    required List<SensorTemplateRow> sensorRows,
    required List<BackendTrackTemplateRow> backendTrackRows,
    required SensorMappingLock sensorLock,
    required BackendTrackMappingLock backendTrackLock,
  }) {
    _validateAppKey(config, sensorRows, backendTrackRows);
    _validateLock(config, sensorLock.app, sensorLock.seedFingerprint);
    _validateLock(
        config, backendTrackLock.app, backendTrackLock.seedFingerprint);

    final sensorByIdentity = <SensorMappingIdentity, SensorTemplateRow>{
      for (final row in sensorRows) row.identity: row,
    };
    final backendById = <String, BackendTrackTemplateRow>{
      for (final row in backendTrackRows) row.reportEventId: row,
    };
    _validateHistory(
        sensorLock.mappings, sensorByIdentity, (row) => row.importedLocalName);
    _validateHistory(
        backendTrackLock.events, backendById, (row) => row.importedLocalName);

    final sensorEntries = <SensorMappingIdentity, TrackingMappingEntry>{
      ...sensorLock.mappings,
    };
    final backendEntries = <String, TrackingMappingEntry>{
      ...backendTrackLock.events
    };
    final sensorReserved = <String>{
      for (final entry in sensorLock.mappings.values) entry.localName,
    };
    final backendReserved = <String>{
      for (final entry in backendTrackLock.events.values) entry.localName,
    };
    final newSensor = <SensorMappingIdentity>{};
    final newBackend = <String>{};
    final retainedSensor = <SensorMappingIdentity>{};
    final retainedBackend = <String>{};
    final resolvedSensor = <ResolvedSensorMapping>[];
    final resolvedBackend = <ResolvedBackendTrackMapping>[];
    const aliases = AliasGenerator();

    for (final row in sensorRows) {
      var entry = sensorEntries[row.identity];
      if (entry == null) {
        entry = TrackingMappingEntry(
          localName: aliases.generateWithPrefix(
            seed: config.namingSeed,
            appKey: config.appKey,
            identity: row.identity.hashMessage,
            prefix: config.sensorMapping.localNamePrefix,
            reserved: sensorReserved,
          ),
          introducedIn: config.appVersion,
          source: MappingSource.generated,
          retained: true,
        );
        sensorEntries[row.identity] = entry;
        sensorReserved.add(entry.localName);
        newSensor.add(row.identity);
      } else {
        retainedSensor.add(row.identity);
      }
      resolvedSensor.add(ResolvedSensorMapping(row: row, entry: entry));
    }
    for (final row in backendTrackRows) {
      var entry = backendEntries[row.reportEventId];
      if (entry == null) {
        entry = TrackingMappingEntry(
          localName: aliases.generateWithPrefix(
            seed: config.namingSeed,
            appKey: config.appKey,
            identity: row.hashMessage,
            prefix: config.backendTrackMapping.localNamePrefix,
            reserved: backendReserved,
          ),
          introducedIn: config.appVersion,
          source: MappingSource.generated,
          retained: true,
        );
        backendEntries[row.reportEventId] = entry;
        backendReserved.add(entry.localName);
        newBackend.add(row.reportEventId);
      } else {
        retainedBackend.add(row.reportEventId);
      }
      resolvedBackend.add(ResolvedBackendTrackMapping(row: row, entry: entry));
    }

    return TrackingMappingPlan(
      sensorLock: SensorMappingLock(
        schemaVersion: sensorLock.schemaVersion,
        app: sensorLock.app,
        seedFingerprint: aliases.seedFingerprint(
          config.namingSeed,
          appKey: config.appKey,
        ),
        mappings: sensorEntries,
      ),
      backendTrackLock: BackendTrackMappingLock(
        schemaVersion: backendTrackLock.schemaVersion,
        app: backendTrackLock.app,
        seedFingerprint: aliases.seedFingerprint(
          config.namingSeed,
          appKey: config.appKey,
        ),
        events: backendEntries,
      ),
      sensorMappings: resolvedSensor,
      backendTrackMappings: resolvedBackend,
      newSensorIdentities: newSensor,
      newBackendTrackIds: newBackend,
      retainedSensorIdentities: retainedSensor,
      retainedBackendTrackIds: retainedBackend,
    );
  }

  void _validateAppKey(
    AppConfig config,
    List<SensorTemplateRow> sensorRows,
    List<BackendTrackTemplateRow> backendRows,
  ) {
    if (config.appKey.trim().isEmpty) {
      throw _failure(
          'app.app_key.empty', 'The project App key must be configured.');
    }
    for (final key in <String?>[
      ...sensorRows.map((row) => row.importedAppKey),
      ...backendRows.map((row) => row.importedAppKey),
    ]) {
      if (key != null && key != config.appKey) {
        throw _failure('tracking.app_key.mismatch',
            'An imported App key differs from the configured App key.');
      }
    }
  }

  void _validateLock(AppConfig config, String app, String lockFingerprint) {
    if (app != config.app) {
      throw _failure('tracking_lock.app.mismatch',
          'A tracking lock belongs to a different App.');
    }
    const aliases = AliasGenerator();
    final expected = aliases.seedFingerprint(
      config.namingSeed,
      appKey: config.appKey,
    );
    final legacy = aliases.seedFingerprint(config.namingSeed);
    if (lockFingerprint != expected && lockFingerprint != legacy) {
      throw _failure('tracking_lock.seed.changed',
          'The naming seed does not match a tracking lock fingerprint.');
    }
  }

  void _validateHistory<K, R>(
    Map<K, TrackingMappingEntry> lock,
    Map<K, R> rows,
    String? Function(R row) importedName,
  ) {
    for (final item in lock.entries) {
      final row = rows[item.key];
      if (row == null) {
        throw _failure('tracking_history.missing',
            'A retained tracking identity is missing from its template.');
      }
      final imported = importedName(row);
      if (imported != null && imported != item.value.localName) {
        throw _failure('tracking_history.mutation',
            'An imported local name differs from retained tracking history.');
      }
    }
    for (final item in rows.entries) {
      final imported = importedName(item.value);
      if (imported != null && !lock.containsKey(item.key)) {
        throw _failure('tracking_history.mutation',
            'An imported local name is missing from retained tracking history.');
      }
    }
  }

  ToolFailure _failure(String code, String message) => ToolFailure(
        code: code,
        message: message,
        details: const <String, Object?>{},
      );
}
