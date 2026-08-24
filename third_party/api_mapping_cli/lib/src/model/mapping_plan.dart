import 'mapping_lock.dart';

final class ResolvedParameter {
  const ResolvedParameter({
    required this.standardName,
    required this.wireName,
    required this.dartType,
    required this.required,
    required this.description,
  });

  final String standardName;
  final String wireName;
  final String dartType;
  final bool required;
  final String description;
}

final class ResolvedEndpoint {
  ResolvedEndpoint({
    required this.contract,
    required this.mappedName,
    required List<ResolvedParameter> parameters,
    this.responseDartType,
    List<ResolvedParameter> responseParameters = const <ResolvedParameter>[],
  })  : parameters = List<ResolvedParameter>.unmodifiable(parameters),
        responseParameters =
            List<ResolvedParameter>.unmodifiable(responseParameters);

  final String contract;
  final String mappedName;
  final List<ResolvedParameter> parameters;
  final String? responseDartType;
  final List<ResolvedParameter> responseParameters;
}

final class MappingPlan {
  MappingPlan({
    required this.lock,
    required List<ResolvedEndpoint> endpoints,
    required List<String> newStandardNames,
    required List<String> retainedStandardNames,
    required List<String> warnings,
  })  : endpoints = List<ResolvedEndpoint>.unmodifiable(endpoints),
        newStandardNames = List<String>.unmodifiable(newStandardNames),
        retainedStandardNames =
            List<String>.unmodifiable(retainedStandardNames),
        warnings = List<String>.unmodifiable(warnings);

  final MappingLock lock;
  final List<ResolvedEndpoint> endpoints;
  final List<String> newStandardNames;
  final List<String> retainedStandardNames;
  final List<String> warnings;
}
