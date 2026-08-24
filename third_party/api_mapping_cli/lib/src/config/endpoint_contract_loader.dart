import 'package:yaml/yaml.dart';

import '../errors/tool_failure.dart';
import '../model/endpoint_contract.dart';

final class EndpointContractLoader {
  const EndpointContractLoader();

  static const Set<String> _supportedDartTypes = <String>{
    'String',
    'int',
    'double',
    'bool',
    'List<String>',
    'List<int>',
    'List<double>',
    'List<bool>',
    'List<dynamic>',
    'List<Map<String, dynamic>>',
    'Map<String, dynamic>',
    'dynamic',
  };

  EndpointContract parse(String yamlText, {required String sourceName}) {
    final document = loadYaml(yamlText);
    if (document is! YamlMap) {
      throw _failure(
        'contract.schema.unsupported',
        'The contract must be a YAML mapping.',
        sourceName,
      );
    }

    final schemaVersion = document['schemaVersion'];
    if (schemaVersion is! int || (schemaVersion != 1 && schemaVersion != 2)) {
      throw _failure(
        'contract.schema.unsupported',
        'Only schema versions 1 and 2 are supported.',
        sourceName,
      );
    }

    final endpoint = _requireText(
      document['endpoint'],
      code: 'contract.endpoint.empty',
      field: 'endpoint',
      sourceName: sourceName,
    );
    final description = _requireText(
      document['description'],
      code: 'contract.endpoint.empty',
      field: 'description',
      sourceName: sourceName,
    );
    final verified = document['verified'];
    if (verified is! bool || !verified) {
      throw _failure(
        'contract.unverified',
        'The endpoint contract must be verified.',
        sourceName,
      );
    }

    final parameters = _parseParameters(
      document['parameters'],
      field: 'parameters',
      sourceName: sourceName,
      requireOptional: schemaVersion == 2,
    );

    ResponseContract? response;
    final responseNode = document['response'];
    if (schemaVersion == 2 && responseNode is! YamlMap) {
      throw _failure(
        'contract.response.missing',
        'Schema version 2 contracts must define a response mapping.',
        sourceName,
      );
    }
    if (responseNode is YamlMap) {
      final responseDartType = _requireText(
        responseNode['dartType'],
        code: 'contract.parameter.type.empty',
        field: 'response.dartType',
        sourceName: sourceName,
      );
      _validateDartType(
        responseDartType,
        field: 'response.dartType',
        sourceName: sourceName,
      );
      response = ResponseContract(
        dartType: responseDartType,
        parameters: _parseParameters(
          responseNode['parameters'],
          field: 'response.parameters',
          sourceName: sourceName,
          requireOptional: schemaVersion == 2,
        ),
      );
    }

    return EndpointContract(
      schemaVersion: schemaVersion,
      endpoint: endpoint,
      description: description,
      verified: verified,
      parameters: parameters,
      response: response,
    );
  }

  List<ParameterContract> _parseParameters(
    Object? value, {
    required String field,
    required String sourceName,
    required bool requireOptional,
  }) {
    if (value is! YamlList) {
      throw _failure(
        'contract.schema.unsupported',
        'The $field value must be a YAML list.',
        sourceName,
      );
    }

    final standardNames = <String>{};
    final parameters = <ParameterContract>[];
    for (final parameterNode in value) {
      if (parameterNode is! YamlMap) {
        throw _failure(
          'contract.schema.unsupported',
          'Each $field item must be a YAML mapping.',
          sourceName,
        );
      }

      final standardName = _requireText(
        parameterNode['standardName'],
        code: 'contract.parameter.name.empty',
        field: '$field.standardName',
        sourceName: sourceName,
      );
      if (!standardNames.add(standardName)) {
        throw _failure(
          'contract.parameter.duplicate',
          'Each $field standardName must be unique.',
          sourceName,
          field: '$field.standardName',
          value: standardName,
        );
      }

      final dartType = _requireText(
        parameterNode['dartType'],
        code: 'contract.parameter.type.empty',
        field: '$field.dartType',
        sourceName: sourceName,
      );
      _validateDartType(
        dartType,
        field: '$field.dartType',
        sourceName: sourceName,
      );

      final required = parameterNode['required'];
      if (required is! bool) {
        throw _failure(
          'contract.parameter.required.invalid',
          'The parameter required value must be a boolean.',
          sourceName,
        );
      }
      if (requireOptional && required) {
        throw _failure(
          'contract.parameter.required.must_be_false',
          'Schema version 2 parameters must set required to false.',
          sourceName,
          field: '$field.required',
          value: standardName,
        );
      }
      final parameterDescription = _requireText(
        parameterNode['description'],
        code: 'contract.parameter.description.empty',
        field: '$field.description',
        sourceName: sourceName,
      );
      final parameterVerified = parameterNode['verified'];
      if (parameterVerified is! bool || !parameterVerified) {
        throw _failure(
          'contract.parameter.unverified',
          'Each parameter must be verified.',
          sourceName,
        );
      }

      parameters.add(
        ParameterContract(
          standardName: standardName,
          dartType: dartType,
          required: required,
          description: parameterDescription,
          verified: parameterVerified,
        ),
      );
    }
    return parameters;
  }

  void _validateDartType(
    String dartType, {
    required String field,
    required String sourceName,
  }) {
    if (!_supportedDartTypes.contains(dartType)) {
      throw _failure(
        'contract.parameter.type.unsupported',
        'The parameter Dart type is not supported.',
        sourceName,
        field: field,
        value: dartType,
      );
    }
  }

  ToolFailure _failure(
    String code,
    String message,
    String sourceName, {
    String? field,
    Object? value,
  }) {
    return ToolFailure(
      code: code,
      message: message,
      details: <String, Object?>{
        'sourceName': sourceName,
        if (field != null) 'field': field,
        if (value != null) 'value': value,
      },
    );
  }

  String _requireText(
    Object? value, {
    required String code,
    required String field,
    required String sourceName,
  }) {
    if (value is! String || value.trim().isEmpty) {
      throw _failure(
        code,
        'The $field field must be non-empty.',
        sourceName,
        field: field,
      );
    }
    return value;
  }
}
