import 'mapping_lock.dart';

enum SensorDataType {
  event('元事件'),
  eventProperty('事件属性'),
  userProperty('用户属性');

  const SensorDataType(this.label);

  final String label;

  static SensorDataType? fromLabel(String label) {
    for (final value in values) {
      if (value.label == label) return value;
    }
    return null;
  }
}

final class SensorMappingIdentity {
  const SensorMappingIdentity({
    required this.dataType,
    required this.reportName,
  });

  final SensorDataType dataType;
  final String reportName;

  String get hashMessage => 'sensor:${dataType.label}:$reportName';

  @override
  bool operator ==(Object other) =>
      other is SensorMappingIdentity &&
      dataType == other.dataType &&
      reportName == other.reportName;

  @override
  int get hashCode => Object.hash(dataType, reportName);
}

final class SensorTemplateRow {
  const SensorTemplateRow({
    required this.rowNumber,
    required this.dataType,
    required this.reportName,
    required this.importedAppKey,
    required this.importedLocalName,
  });

  final int rowNumber;
  final SensorDataType dataType;
  final String reportName;
  final String? importedAppKey;
  final String? importedLocalName;

  SensorMappingIdentity get identity => SensorMappingIdentity(
        dataType: dataType,
        reportName: reportName,
      );
}

final class BackendTrackTemplateRow {
  const BackendTrackTemplateRow({
    required this.rowNumber,
    required this.importedAppKey,
    required this.importedLocalName,
    required this.reportEventId,
  });

  final int rowNumber;
  final String? importedAppKey;
  final String? importedLocalName;
  final String reportEventId;

  String get hashMessage => 'backend-track:$reportEventId';
}

final class TrackingMappingEntry {
  const TrackingMappingEntry({
    required this.localName,
    required this.introducedIn,
    required this.source,
    required this.retained,
  });

  final String localName;
  final String introducedIn;
  final MappingSource source;
  final bool retained;
}

final class SensorMappingLock {
  SensorMappingLock({
    required this.schemaVersion,
    required this.app,
    required this.seedFingerprint,
    required Map<SensorMappingIdentity, TrackingMappingEntry> mappings,
  }) : mappings = Map<SensorMappingIdentity, TrackingMappingEntry>.unmodifiable(
          mappings,
        );

  final int schemaVersion;
  final String app;
  final String seedFingerprint;
  final Map<SensorMappingIdentity, TrackingMappingEntry> mappings;
}

final class BackendTrackMappingLock {
  BackendTrackMappingLock({
    required this.schemaVersion,
    required this.app,
    required this.seedFingerprint,
    required Map<String, TrackingMappingEntry> events,
  }) : events = Map<String, TrackingMappingEntry>.unmodifiable(events);

  final int schemaVersion;
  final String app;
  final String seedFingerprint;
  final Map<String, TrackingMappingEntry> events;
}

final class ResolvedSensorMapping {
  const ResolvedSensorMapping({required this.row, required this.entry});

  final SensorTemplateRow row;
  final TrackingMappingEntry entry;
}

final class ResolvedBackendTrackMapping {
  const ResolvedBackendTrackMapping({required this.row, required this.entry});

  final BackendTrackTemplateRow row;
  final TrackingMappingEntry entry;
}

final class TrackingMappingPlan {
  TrackingMappingPlan({
    required this.sensorLock,
    required this.backendTrackLock,
    required List<ResolvedSensorMapping> sensorMappings,
    required List<ResolvedBackendTrackMapping> backendTrackMappings,
    required Set<SensorMappingIdentity> newSensorIdentities,
    required Set<String> newBackendTrackIds,
    required Set<SensorMappingIdentity> retainedSensorIdentities,
    required Set<String> retainedBackendTrackIds,
  })  : sensorMappings =
            List<ResolvedSensorMapping>.unmodifiable(sensorMappings),
        backendTrackMappings = List<ResolvedBackendTrackMapping>.unmodifiable(
            backendTrackMappings),
        newSensorIdentities =
            Set<SensorMappingIdentity>.unmodifiable(newSensorIdentities),
        newBackendTrackIds = Set<String>.unmodifiable(newBackendTrackIds),
        retainedSensorIdentities =
            Set<SensorMappingIdentity>.unmodifiable(retainedSensorIdentities),
        retainedBackendTrackIds =
            Set<String>.unmodifiable(retainedBackendTrackIds);

  final SensorMappingLock sensorLock;
  final BackendTrackMappingLock backendTrackLock;
  final List<ResolvedSensorMapping> sensorMappings;
  final List<ResolvedBackendTrackMapping> backendTrackMappings;
  final Set<SensorMappingIdentity> newSensorIdentities;
  final Set<String> newBackendTrackIds;
  final Set<SensorMappingIdentity> retainedSensorIdentities;
  final Set<String> retainedBackendTrackIds;
}
