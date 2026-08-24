final class ParameterContract {
  const ParameterContract({
    required this.standardName,
    required this.dartType,
    required this.required,
    required this.description,
    required this.verified,
  });

  final String standardName;
  final String dartType;
  final bool required;
  final String description;
  final bool verified;
}

final class ResponseContract {
  ResponseContract({
    required this.dartType,
    required List<ParameterContract> parameters,
  }) : parameters = List<ParameterContract>.unmodifiable(parameters);

  final String dartType;
  final List<ParameterContract> parameters;
}

final class EndpointContract {
  EndpointContract({
    required this.schemaVersion,
    required this.endpoint,
    required this.description,
    required this.verified,
    required List<ParameterContract> parameters,
    this.response,
  }) : parameters = List<ParameterContract>.unmodifiable(parameters);

  final int schemaVersion;
  final String endpoint;
  final String description;
  final bool verified;
  final List<ParameterContract> parameters;
  final ResponseContract? response;
}
