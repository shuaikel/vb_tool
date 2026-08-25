import '../model/mapping_lock.dart';
import '../model/tracking_mapping.dart';
import 'alias_generator.dart';

final class TrackingLockInitializer {
  const TrackingLockInitializer();

  SensorMappingLock sensor({
    required String app,
    required String appVersion,
    String appKey = '',
    required String namingSeed,
    required List<SensorTemplateRow> rows,
  }) {
    final mappings = <SensorMappingIdentity, TrackingMappingEntry>{};
    for (final row in rows) {
      final localName = row.importedLocalName;
      if (localName == null) continue;
      mappings[row.identity] = TrackingMappingEntry(
        localName: localName,
        introducedIn: appVersion,
        source: MappingSource.imported,
        retained: true,
      );
    }
    return SensorMappingLock(
      schemaVersion: 1,
      app: app,
      seedFingerprint: const AliasGenerator().seedFingerprint(
        namingSeed,
        appKey: appKey,
      ),
      mappings: mappings,
    );
  }

  BackendTrackMappingLock backendTrack({
    required String app,
    required String appVersion,
    String appKey = '',
    required String namingSeed,
    required List<BackendTrackTemplateRow> rows,
  }) {
    final events = <String, TrackingMappingEntry>{};
    for (final row in rows) {
      final localName = row.importedLocalName;
      if (localName == null) continue;
      events[row.reportEventId] = TrackingMappingEntry(
        localName: localName,
        introducedIn: appVersion,
        source: MappingSource.imported,
        retained: true,
      );
    }
    return BackendTrackMappingLock(
      schemaVersion: 1,
      app: app,
      seedFingerprint: const AliasGenerator().seedFingerprint(
        namingSeed,
        appKey: appKey,
      ),
      events: events,
    );
  }
}
