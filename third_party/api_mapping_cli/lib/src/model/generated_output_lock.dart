final class GeneratedOutputLock {
  const GeneratedOutputLock({
    required this.schemaVersion,
    required this.apiDartOutput,
    required this.sensorDartOutput,
    required this.backendTrackDartOutput,
  });

  final int schemaVersion;
  final String apiDartOutput;
  final String sensorDartOutput;
  final String backendTrackDartOutput;

  @Deprecated('Use apiDartOutput.')
  String get dartOutput => apiDartOutput;
}
