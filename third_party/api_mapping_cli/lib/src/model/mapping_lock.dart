enum MappingSource { imported, generated }

final class MappingEntry {
  const MappingEntry({
    required this.wireName,
    required this.introducedIn,
    required this.source,
    required this.retained,
  });

  final String wireName;
  final String introducedIn;
  final MappingSource source;
  final bool retained;
}

final class MappingLock {
  MappingLock({
    required this.schemaVersion,
    required this.app,
    required this.seedFingerprint,
    required Map<String, MappingEntry> parameters,
  }) : parameters = Map<String, MappingEntry>.unmodifiable(parameters);

  final int schemaVersion;
  final String app;
  final String seedFingerprint;
  final Map<String, MappingEntry> parameters;
}
