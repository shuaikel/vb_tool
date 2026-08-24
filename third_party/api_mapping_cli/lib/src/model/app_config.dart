final class AppEndpointConfig {
  AppEndpointConfig({
    required this.contract,
    required this.mappedName,
    Set<String> includeRequest = const <String>{},
    Set<String> excludeRequest = const <String>{},
    Set<String> includeResponse = const <String>{},
    Set<String> excludeResponse = const <String>{},
  })  : includeRequest = Set<String>.unmodifiable(includeRequest),
        excludeRequest = Set<String>.unmodifiable(excludeRequest),
        includeResponse = Set<String>.unmodifiable(includeResponse),
        excludeResponse = Set<String>.unmodifiable(excludeResponse);

  final String contract;
  final String mappedName;
  final Set<String> includeRequest;
  final Set<String> excludeRequest;
  final Set<String> includeResponse;
  final Set<String> excludeResponse;
}

enum AppCustomParameterScope { request, response, both }

final class AppCustomParameterConfig {
  AppCustomParameterConfig({
    required this.standardName,
    required this.dartType,
    required this.description,
    this.required = false,
    this.scope = AppCustomParameterScope.request,
  });

  final String standardName;
  final String dartType;
  final String description;
  final bool required;
  final AppCustomParameterScope scope;
}

final class DartGenerationConfig {
  const DartGenerationConfig({
    required this.dartOutput,
    required this.classPrefix,
    required this.classSuffix,
    required this.mappedNameMember,
  });

  final String dartOutput;
  final String classPrefix;
  final String classSuffix;
  final String mappedNameMember;
}

final class SensorMappingConfig {
  const SensorMappingConfig({
    required this.localNamePrefix,
    required this.dartOutput,
    required this.eventClassName,
    required this.eventPropertyClassName,
    required this.userPropertyClassName,
  });

  final String localNamePrefix;
  final String dartOutput;
  final String eventClassName;
  final String eventPropertyClassName;
  final String userPropertyClassName;
}

final class BackendTrackMappingConfig {
  const BackendTrackMappingConfig({
    required this.localNamePrefix,
    required this.dartOutput,
    required this.eventClassName,
  });

  final String localNamePrefix;
  final String dartOutput;
  final String eventClassName;
}

final class AppConfig {
  AppConfig({
    required this.schemaVersion,
    required this.app,
    required this.appVersion,
    required this.appKey,
    required this.namingSeed,
    required this.templatePath,
    required this.generation,
    required this.sensorMapping,
    required this.backendTrackMapping,
    required List<AppEndpointConfig> endpoints,
    List<AppCustomParameterConfig> customParameters =
        const <AppCustomParameterConfig>[],
    required Map<String, Set<String>> legacySharedAliases,
  })  : endpoints = List<AppEndpointConfig>.unmodifiable(endpoints),
        customParameters =
            List<AppCustomParameterConfig>.unmodifiable(customParameters),
        legacySharedAliases = Map<String, Set<String>>.unmodifiable(
          legacySharedAliases.map(
            (key, value) => MapEntry<String, Set<String>>(
              key,
              Set<String>.unmodifiable(value),
            ),
          ),
        );

  final int schemaVersion;
  final String app;
  final String appVersion;
  final String appKey;
  final String namingSeed;
  final String templatePath;
  final DartGenerationConfig generation;
  final SensorMappingConfig sensorMapping;
  final BackendTrackMappingConfig backendTrackMapping;
  final List<AppEndpointConfig> endpoints;
  final List<AppCustomParameterConfig> customParameters;
  final Map<String, Set<String>> legacySharedAliases;
}
