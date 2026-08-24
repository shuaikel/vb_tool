import 'dart:convert';

import 'package:yaml/yaml.dart';

import '../errors/tool_failure.dart';
import '../model/app_config.dart';
import 'dart_generation_config_validator.dart';
import 'tracking_generation_config_validator.dart';

final class AppConfigCodec {
  const AppConfigCodec();

  AppConfig parse(String yamlText, {required String sourceName}) {
    final document = loadYaml(yamlText);
    if (document is! YamlMap ||
        document['schemaVersion'] is! int ||
        document['schemaVersion'] != 1) {
      throw _failure(
        'app.schema.unsupported',
        'Only schema version 1 is supported.',
        sourceName,
      );
    }
    final config = AppConfig(
      schemaVersion: 1,
      app: _requireText(document['app'],
          code: 'app.name.empty', field: 'app', sourceName: sourceName),
      appVersion: _requireText(document['appVersion'],
          code: 'app.version.empty',
          field: 'appVersion',
          sourceName: sourceName),
      appKey: _requireString(document['appKey'],
          code: 'app.key.missing', field: 'appKey', sourceName: sourceName),
      namingSeed: _requireText(document['namingSeed'],
          code: 'app.naming_seed.empty',
          field: 'namingSeed',
          sourceName: sourceName),
      templatePath: _requireText(document['template'],
          code: 'app.template.empty',
          field: 'template',
          sourceName: sourceName),
      generation: _parseGeneration(document['generation'], sourceName),
      sensorMapping: _parseSensorMapping(document['sensorMapping'], sourceName),
      backendTrackMapping: _parseBackendTrackMapping(
          document['backendTrackMapping'], sourceName),
      endpoints: _parseEndpoints(document['endpoints'], sourceName),
      customParameters:
          _parseCustomParameters(document['customParameters'], sourceName),
      legacySharedAliases: _parseLegacySharedAliases(
          document['legacySharedAliases'], sourceName),
    );
    const TrackingGenerationConfigValidator()
        .validate(config, sourceName: sourceName);
    return config;
  }

  String encode(AppConfig config) {
    if (config.schemaVersion != 1) {
      throw _failure('app.schema.unsupported',
          'Only schema version 1 is supported.', 'AppConfig');
    }
    const DartGenerationConfigValidator()
        .validate(config.generation, sourceName: 'AppConfig');
    const TrackingGenerationConfigValidator()
        .validate(config, sourceName: 'AppConfig');
    final buffer = StringBuffer()
      ..writeln('schemaVersion: ${config.schemaVersion}')
      ..writeln('app: ${jsonEncode(config.app)}')
      ..writeln('appVersion: ${jsonEncode(config.appVersion)}')
      ..writeln()
      ..writeln('# 同一项目的应用 appKey；神策和后台埋点共用。')
      ..writeln('# init 后必须由开发者填写，不能为空。')
      ..writeln('appKey: ${jsonEncode(config.appKey)}')
      ..writeln()
      ..writeln('namingSeed: ${jsonEncode(config.namingSeed)}')
      ..writeln('template: ${jsonEncode(config.templatePath)}')
      ..writeln('generation:')
      ..writeln('  dartOutput: ${jsonEncode(config.generation.dartOutput)}')
      ..writeln('  classPrefix: ${jsonEncode(config.generation.classPrefix)}')
      ..writeln('  classSuffix: ${jsonEncode(config.generation.classSuffix)}')
      ..writeln(
          '  mappedNameMember: ${jsonEncode(config.generation.mappedNameMember)}')
      ..writeln()
      ..writeln('sensorMapping:')
      ..writeln('# 自动生成的神策本地命名前缀，必须能组成合法 Dart 标识符。')
      ..writeln(
          '  localNamePrefix: ${jsonEncode(config.sensorMapping.localNamePrefix)}')
      ..writeln('# 神策常量类的生成文件位置，必须是项目内的 .dart 文件。')
      ..writeln('  dartOutput: ${jsonEncode(config.sensorMapping.dartOutput)}')
      ..writeln('# 元事件对应的常量类名。')
      ..writeln(
          '  eventClassName: ${jsonEncode(config.sensorMapping.eventClassName)}')
      ..writeln('# 事件属性对应的常量类名。')
      ..writeln(
          '  eventPropertyClassName: ${jsonEncode(config.sensorMapping.eventPropertyClassName)}')
      ..writeln('# 用户属性对应的常量类名。')
      ..writeln(
          '  userPropertyClassName: ${jsonEncode(config.sensorMapping.userPropertyClassName)}')
      ..writeln()
      ..writeln('backendTrackMapping:')
      ..writeln('# 自动生成的后台埋点本地命名前缀，必须能组成合法 Dart 标识符。')
      ..writeln(
          '  localNamePrefix: ${jsonEncode(config.backendTrackMapping.localNamePrefix)}')
      ..writeln('# 后台埋点常量类的生成文件位置，必须是项目内的 .dart 文件。')
      ..writeln(
          '  dartOutput: ${jsonEncode(config.backendTrackMapping.dartOutput)}')
      ..writeln('# 后台埋点事件对应的常量类名。')
      ..writeln(
          '  eventClassName: ${jsonEncode(config.backendTrackMapping.eventClassName)}');

    if (config.endpoints.isEmpty) {
      buffer.writeln('endpoints: []');
    } else {
      buffer.writeln('endpoints:');
      for (final endpoint in config.endpoints) {
        buffer.writeln('  - contract: ${jsonEncode(endpoint.contract)}');
        buffer.writeln('    mappedName: ${jsonEncode(endpoint.mappedName)}');
        _writeStringList(buffer, 'includeRequest', endpoint.includeRequest);
        _writeStringList(buffer, 'excludeRequest', endpoint.excludeRequest);
        _writeStringList(buffer, 'includeResponse', endpoint.includeResponse);
        _writeStringList(buffer, 'excludeResponse', endpoint.excludeResponse);
      }
    }
    if (config.legacySharedAliases.isEmpty) {
      _writeCustomParameters(buffer, config.customParameters);
      buffer.writeln('legacySharedAliases: {}');
    } else {
      _writeCustomParameters(buffer, config.customParameters);
      buffer.writeln('legacySharedAliases:');
      final aliases = config.legacySharedAliases.keys.toList()..sort();
      for (final alias in aliases) {
        buffer.writeln('  ${jsonEncode(alias)}:');
        final values = config.legacySharedAliases[alias]!.toList()..sort();
        for (final value in values) {
          buffer.writeln('    - ${jsonEncode(value)}');
        }
      }
    }
    return buffer.toString();
  }

  List<AppCustomParameterConfig> _parseCustomParameters(
    Object? value,
    String sourceName,
  ) {
    if (value == null) return const <AppCustomParameterConfig>[];
    if (value is! YamlList) {
      throw _failure(
        'app.custom_parameter.invalid',
        'The customParameters field must be a YAML list.',
        sourceName,
        field: 'customParameters',
      );
    }
    final names = <String>{};
    final parameters = <AppCustomParameterConfig>[];
    for (final node in value) {
      if (node is! YamlMap) {
        throw _failure(
          'app.custom_parameter.invalid',
          'Each custom parameter must be a YAML mapping.',
          sourceName,
          field: 'customParameters',
        );
      }
      final standardName = _requireText(
        node['standardName'],
        code: 'app.custom_parameter.name.empty',
        field: 'customParameters.standardName',
        sourceName: sourceName,
      );
      if (!names.add(standardName)) {
        throw _failure(
          'app.custom_parameter.name.duplicate',
          'Each custom parameter standardName must be unique.',
          sourceName,
          field: 'customParameters.standardName',
          value: standardName,
        );
      }
      parameters.add(
        AppCustomParameterConfig(
          standardName: standardName,
          dartType: _requireText(
            node['dartType'],
            code: 'app.custom_parameter.dart_type.empty',
            field: 'customParameters.dartType',
            sourceName: sourceName,
          ),
          description: _requireString(
            node['description'] ?? '',
            code: 'app.custom_parameter.description.invalid',
            field: 'customParameters.description',
            sourceName: sourceName,
          ),
          required: node['required'] == true,
          scope: _parseCustomParameterScope(node['scope'], sourceName),
        ),
      );
    }
    return parameters;
  }

  AppCustomParameterScope _parseCustomParameterScope(
    Object? value,
    String sourceName,
  ) {
    if (value == null) return AppCustomParameterScope.request;
    final text = _requireString(
      value,
      code: 'app.custom_parameter.scope.invalid',
      field: 'customParameters.scope',
      sourceName: sourceName,
    ).trim();
    switch (text) {
      case 'request':
        return AppCustomParameterScope.request;
      case 'response':
        return AppCustomParameterScope.response;
      case 'both':
        return AppCustomParameterScope.both;
    }
    throw _failure(
      'app.custom_parameter.scope.invalid',
      'The customParameters.scope field must be request, response, or both.',
      sourceName,
      field: 'customParameters.scope',
      value: text,
    );
  }

  DartGenerationConfig _parseGeneration(Object? value, String sourceName) {
    if (value is! YamlMap) {
      throw _failure('app.generation.missing',
          'The generation configuration must be a YAML mapping.', sourceName,
          field: 'generation');
    }
    final config = DartGenerationConfig(
      dartOutput: _requireText(value['dartOutput'],
          code: 'app.generation.dart_output.empty',
          field: 'generation.dartOutput',
          sourceName: sourceName),
      classPrefix: _requireText(value['classPrefix'],
          code: 'app.generation.class_prefix.empty',
          field: 'generation.classPrefix',
          sourceName: sourceName),
      classSuffix: _requireText(value['classSuffix'],
          code: 'app.generation.class_suffix.empty',
          field: 'generation.classSuffix',
          sourceName: sourceName),
      mappedNameMember: _requireText(value['mappedNameMember'],
          code: 'app.generation.mapped_name_member.empty',
          field: 'generation.mappedNameMember',
          sourceName: sourceName),
    );
    const DartGenerationConfigValidator()
        .validate(config, sourceName: sourceName);
    return config;
  }

  SensorMappingConfig _parseSensorMapping(Object? value, String sourceName) {
    if (value is! YamlMap) {
      throw _failure(
          'app.sensor_mapping.missing',
          'The sensor mapping configuration must be a YAML mapping.',
          sourceName,
          field: 'sensorMapping');
    }
    return SensorMappingConfig(
      localNamePrefix: _requireText(value['localNamePrefix'],
          code: 'app.sensor_mapping.local_name_prefix.empty',
          field: 'sensorMapping.localNamePrefix',
          sourceName: sourceName),
      dartOutput: _requireText(value['dartOutput'],
          code: 'app.sensor_mapping.dart_output.empty',
          field: 'sensorMapping.dartOutput',
          sourceName: sourceName),
      eventClassName: _requireText(value['eventClassName'],
          code: 'app.sensor_mapping.event_class_name.empty',
          field: 'sensorMapping.eventClassName',
          sourceName: sourceName),
      eventPropertyClassName: _requireText(value['eventPropertyClassName'],
          code: 'app.sensor_mapping.event_property_class_name.empty',
          field: 'sensorMapping.eventPropertyClassName',
          sourceName: sourceName),
      userPropertyClassName: _requireText(value['userPropertyClassName'],
          code: 'app.sensor_mapping.user_property_class_name.empty',
          field: 'sensorMapping.userPropertyClassName',
          sourceName: sourceName),
    );
  }

  BackendTrackMappingConfig _parseBackendTrackMapping(
      Object? value, String sourceName) {
    if (value is! YamlMap) {
      throw _failure(
          'app.backend_track_mapping.missing',
          'The backend tracking mapping configuration must be a YAML mapping.',
          sourceName,
          field: 'backendTrackMapping');
    }
    return BackendTrackMappingConfig(
      localNamePrefix: _requireText(value['localNamePrefix'],
          code: 'app.backend_track_mapping.local_name_prefix.empty',
          field: 'backendTrackMapping.localNamePrefix',
          sourceName: sourceName),
      dartOutput: _requireText(value['dartOutput'],
          code: 'app.backend_track_mapping.dart_output.empty',
          field: 'backendTrackMapping.dartOutput',
          sourceName: sourceName),
      eventClassName: _requireText(value['eventClassName'],
          code: 'app.backend_track_mapping.event_class_name.empty',
          field: 'backendTrackMapping.eventClassName',
          sourceName: sourceName),
    );
  }

  List<AppEndpointConfig> _parseEndpoints(Object? value, String sourceName) {
    if (value is! YamlList) {
      throw _failure('app.schema.unsupported',
          'The app endpoints must be a YAML list.', sourceName);
    }
    final mappedNames = <String>{};
    final endpoints = <AppEndpointConfig>[];
    for (final node in value) {
      if (node is! YamlMap) {
        throw _failure('app.schema.unsupported',
            'Each app endpoint must be a YAML mapping.', sourceName);
      }
      final contract = _requireText(node['contract'],
          code: 'app.endpoint.contract.empty',
          field: 'endpoints.contract',
          sourceName: sourceName);
      final mappedName = _requireText(node['mappedName'],
          code: 'app.endpoint.mapped_name.empty',
          field: 'endpoints.mappedName',
          sourceName: sourceName);
      final includeRequest = _parseOptionalStringSet(
        node['includeRequest'],
        field: 'endpoints.includeRequest',
        sourceName: sourceName,
      );
      final excludeRequest = _parseOptionalStringSet(
        node['excludeRequest'],
        field: 'endpoints.excludeRequest',
        sourceName: sourceName,
      );
      final includeResponse = _parseOptionalStringSet(
        node['includeResponse'],
        field: 'endpoints.includeResponse',
        sourceName: sourceName,
      );
      final excludeResponse = _parseOptionalStringSet(
        node['excludeResponse'],
        field: 'endpoints.excludeResponse',
        sourceName: sourceName,
      );
      _rejectMixedIncludeExclude(
        includeRequest,
        excludeRequest,
        field: 'endpoints.requestFilters',
        sourceName: sourceName,
      );
      _rejectMixedIncludeExclude(
        includeResponse,
        excludeResponse,
        field: 'endpoints.responseFilters',
        sourceName: sourceName,
      );
      if (!mappedNames.add(mappedName)) {
        throw _failure('app.endpoint.mapped_name.duplicate',
            'Each endpoint mappedName must be unique.', sourceName,
            field: 'endpoints.mappedName', value: mappedName);
      }
      endpoints.add(
        AppEndpointConfig(
          contract: contract,
          mappedName: mappedName,
          includeRequest: includeRequest,
          excludeRequest: excludeRequest,
          includeResponse: includeResponse,
          excludeResponse: excludeResponse,
        ),
      );
    }
    return endpoints;
  }

  Set<String> _parseOptionalStringSet(
    Object? value, {
    required String field,
    required String sourceName,
  }) {
    if (value == null) return const <String>{};
    if (value is! YamlList) {
      throw _failure(
        'app.endpoint.filter.invalid',
        'The $field field must be a YAML list.',
        sourceName,
        field: field,
      );
    }
    final values = <String>{};
    for (final item in value) {
      values.add(_requireText(
        item,
        code: 'app.endpoint.filter.empty',
        field: field,
        sourceName: sourceName,
      ));
    }
    return values;
  }

  void _rejectMixedIncludeExclude(
    Set<String> include,
    Set<String> exclude, {
    required String field,
    required String sourceName,
  }) {
    if (include.isEmpty || exclude.isEmpty) return;
    throw _failure(
      'app.endpoint.filter.conflict',
      'Endpoint include and exclude filters cannot both be set.',
      sourceName,
      field: field,
    );
  }

  Map<String, Set<String>> _parseLegacySharedAliases(
      Object? value, String sourceName) {
    if (value is! YamlMap) {
      throw _failure('app.schema.unsupported',
          'The legacy shared aliases must be a YAML mapping.', sourceName);
    }
    final aliases = <String, Set<String>>{};
    for (final entry in value.entries) {
      final alias = _requireText(entry.key,
          code: 'app.legacy_alias.empty',
          field: 'legacySharedAliases',
          sourceName: sourceName);
      if (entry.value is! YamlList) {
        throw _failure('app.schema.unsupported',
            'Each legacy alias group must be a YAML list.', sourceName);
      }
      final names = <String>{};
      for (final name in entry.value as YamlList) {
        names.add(_requireText(name,
            code: 'app.legacy_alias.value.empty',
            field: 'legacySharedAliases.$alias',
            sourceName: sourceName));
      }
      aliases[alias] = names;
    }
    return aliases;
  }

  ToolFailure _failure(String code, String message, String sourceName,
          {String? field, Object? value}) =>
      ToolFailure(
        code: code,
        message: message,
        details: <String, Object?>{
          'sourceName': sourceName,
          if (field != null) 'field': field,
          if (value != null) 'value': value
        },
      );

  String _requireText(Object? value,
      {required String code,
      required String field,
      required String sourceName}) {
    final text =
        _requireString(value, code: code, field: field, sourceName: sourceName);
    if (text.trim().isEmpty) {
      throw _failure(code, 'The $field field must be non-empty.', sourceName,
          field: field);
    }
    return text;
  }

  String _requireString(Object? value,
      {required String code,
      required String field,
      required String sourceName}) {
    if (value is! String) {
      throw _failure(code, 'The $field field must be a string.', sourceName,
          field: field);
    }
    return value;
  }

  void _writeStringList(
    StringBuffer buffer,
    String key,
    Set<String> values,
  ) {
    if (values.isEmpty) return;
    buffer.writeln('    $key:');
    final sorted = values.toList()..sort();
    for (final value in sorted) {
      buffer.writeln('      - ${jsonEncode(value)}');
    }
  }

  void _writeCustomParameters(
    StringBuffer buffer,
    List<AppCustomParameterConfig> parameters,
  ) {
    if (parameters.isEmpty) return;
    buffer.writeln('customParameters:');
    final sorted = parameters.toList()
      ..sort((left, right) => left.standardName.compareTo(right.standardName));
    for (final parameter in sorted) {
      buffer.writeln('  - standardName: ${jsonEncode(parameter.standardName)}');
      buffer.writeln('    dartType: ${jsonEncode(parameter.dartType)}');
      buffer.writeln('    description: ${jsonEncode(parameter.description)}');
      buffer.writeln('    required: ${parameter.required}');
      buffer.writeln(
        '    scope: ${jsonEncode(_customParameterScopeName(parameter.scope))}',
      );
    }
  }

  String _customParameterScopeName(AppCustomParameterScope scope) {
    switch (scope) {
      case AppCustomParameterScope.request:
        return 'request';
      case AppCustomParameterScope.response:
        return 'response';
      case AppCustomParameterScope.both:
        return 'both';
    }
  }
}
