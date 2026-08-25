import '../errors/tool_failure.dart';
import '../model/app_config.dart';
import '../model/endpoint_contract.dart';
import '../model/mapping_lock.dart';
import '../model/mapping_plan.dart';
import 'alias_generator.dart';

final class MappingPlanner {
  const MappingPlanner();

  MappingPlan plan({
    required AppConfig config,
    required Map<String, EndpointContract> contracts,
    required MappingLock lock,
  }) {
    _validateLock(config, lock);
    final legacySeedMode = _usesLegacySeedMode(config, lock);
    final warnings = _validateHistoricalWireNames(config, lock);
    final plannedEntries = <String, MappingEntry>{...lock.parameters};
    final reserved = <String>{
      for (final entry in lock.parameters.values) entry.wireName,
    };
    final currentStandardNames = <String>{};
    final newStandardNames = <String>[];
    final resolvedEndpoints = <ResolvedEndpoint>[];
    final requestCustomParameters = _customParametersForDirection(
      config.customParameters,
      response: false,
    );
    final responseCustomParameters = _customParametersForDirection(
      config.customParameters,
      response: true,
    );

    List<ResolvedParameter> resolveParameters(
      String contractName,
      List<ParameterContract> source,
    ) {
      final resolved = <ResolvedParameter>[];
      for (final parameter in source) {
        if (!parameter.verified) {
          throw _failure(
            'mapping_contract.parameter.unverified',
            'Parameter ${parameter.standardName} is not verified.',
            <String, Object?>{
              'contract': contractName,
              'standardName': parameter.standardName,
            },
          );
        }

        currentStandardNames.add(parameter.standardName);
        var entry = plannedEntries[parameter.standardName];
        if (entry == null) {
          final wireName = legacySeedMode && _usesLegacyAliasFormat(lock)
              ? const AliasGenerator().generateLegacy(
                  seed: config.namingSeed,
                  standardName: parameter.standardName,
                  reserved: reserved,
                )
              : const AliasGenerator().generate(
                  seed: config.namingSeed,
                  appKey: legacySeedMode ? '' : config.appKey,
                  standardName: parameter.standardName,
                  reserved: reserved,
                );
          entry = MappingEntry(
            wireName: wireName,
            introducedIn: config.appVersion,
            source: MappingSource.generated,
            retained: true,
          );
          plannedEntries[parameter.standardName] = entry;
          reserved.add(wireName);
          newStandardNames.add(parameter.standardName);
        }

        resolved.add(
          ResolvedParameter(
            standardName: parameter.standardName,
            wireName: entry.wireName,
            dartType: parameter.dartType,
            required: parameter.required,
            description: parameter.description,
          ),
        );
      }
      return resolved;
    }

    for (final endpointConfig in config.endpoints) {
      final contract = contracts[endpointConfig.contract];
      if (contract == null) {
        throw _failure(
          'mapping_contract.missing',
          'No endpoint contract was provided for ${endpointConfig.contract}.',
          <String, Object?>{'contract': endpointConfig.contract},
        );
      }
      if (!contract.verified) {
        throw _failure(
          'mapping_contract.unverified',
          'Endpoint contract ${endpointConfig.contract} is not verified.',
          <String, Object?>{'contract': endpointConfig.contract},
        );
      }

      final parameters = resolveParameters(
        endpointConfig.contract,
        _filteredParameters(
          contractName: endpointConfig.contract,
          direction: 'request',
          source: contract.parameters,
          customParameters: requestCustomParameters,
          include: endpointConfig.includeRequest,
          exclude: endpointConfig.excludeRequest,
        ),
      );
      final response = contract.response;
      final responseSource =
          response?.parameters ?? const <ParameterContract>[];
      final filteredResponseParameters = _filteredParameters(
        contractName: endpointConfig.contract,
        direction: 'response',
        source: responseSource,
        customParameters: responseCustomParameters,
        include: endpointConfig.includeResponse,
        exclude: endpointConfig.excludeResponse,
      );
      final responseParameters = filteredResponseParameters.isEmpty
          ? const <ResolvedParameter>[]
          : resolveParameters(
              endpointConfig.contract,
              filteredResponseParameters,
            );
      resolvedEndpoints.add(
        ResolvedEndpoint(
          contract: endpointConfig.contract,
          mappedName: endpointConfig.mappedName,
          parameters: List<ResolvedParameter>.unmodifiable(parameters),
          responseDartType: response?.dartType,
          responseParameters:
              List<ResolvedParameter>.unmodifiable(responseParameters),
        ),
      );
    }

    return MappingPlan(
      lock: MappingLock(
        schemaVersion: lock.schemaVersion,
        app: lock.app,
        seedFingerprint: const AliasGenerator().seedFingerprint(
          config.namingSeed,
          appKey: legacySeedMode ? '' : config.appKey,
        ),
        parameters: plannedEntries,
      ),
      endpoints: List<ResolvedEndpoint>.unmodifiable(resolvedEndpoints),
      newStandardNames: List<String>.unmodifiable(newStandardNames),
      retainedStandardNames: List<String>.unmodifiable(
        lock.parameters.keys.where(
            (standardName) => !currentStandardNames.contains(standardName)),
      ),
      warnings: List<String>.unmodifiable(warnings),
    );
  }

  Map<String, ParameterContract> _customParametersForDirection(
    List<AppCustomParameterConfig> parameters, {
    required bool response,
  }) {
    return <String, ParameterContract>{
      for (final parameter in parameters)
        if (_customParameterMatchesDirection(parameter.scope,
            response: response))
          parameter.standardName: ParameterContract(
            standardName: parameter.standardName,
            dartType: parameter.dartType,
            required: parameter.required,
            description: parameter.description,
            verified: true,
          ),
    };
  }

  bool _customParameterMatchesDirection(
    AppCustomParameterScope scope, {
    required bool response,
  }) {
    switch (scope) {
      case AppCustomParameterScope.request:
        return !response;
      case AppCustomParameterScope.response:
        return response;
      case AppCustomParameterScope.both:
        return true;
    }
  }

  List<ParameterContract> _filteredParameters({
    required String contractName,
    required String direction,
    required List<ParameterContract> source,
    required Map<String, ParameterContract> customParameters,
    required Set<String> include,
    required Set<String> exclude,
  }) {
    final known = source.map((parameter) => parameter.standardName).toSet();
    known.addAll(customParameters.keys);
    final requested = include.isNotEmpty ? include : exclude;
    final unknown = requested.difference(known).toList()..sort();
    if (unknown.isNotEmpty) {
      throw _failure(
        'app.endpoint.filter.unknown_parameter',
        'Endpoint filter references parameters that do not exist in the contract.',
        <String, Object?>{
          'contract': contractName,
          'direction': direction,
          'parameters': unknown,
        },
      );
    }
    if (include.isNotEmpty) {
      final parameters = source
          .where((parameter) => include.contains(parameter.standardName))
          .toList();
      for (final parameter in customParameters.values) {
        if (include.contains(parameter.standardName) &&
            !parameters
                .any((item) => item.standardName == parameter.standardName)) {
          parameters.add(parameter);
        }
      }
      return parameters;
    }
    if (exclude.isNotEmpty) {
      return source
          .where((parameter) => !exclude.contains(parameter.standardName))
          .toList(growable: false);
    }
    return source;
  }

  void _validateLock(AppConfig config, MappingLock lock) {
    if (lock.app != config.app) {
      throw _failure(
        'mapping_lock.app.mismatch',
        'The mapping lock belongs to a different App.',
        <String, Object?>{'configApp': config.app, 'lockApp': lock.app},
      );
    }
    const aliases = AliasGenerator();
    final expectedFingerprint = aliases.seedFingerprint(
      config.namingSeed,
      appKey: config.appKey,
    );
    final legacyFingerprint = aliases.seedFingerprint(config.namingSeed);
    if (lock.seedFingerprint != expectedFingerprint &&
        lock.seedFingerprint != legacyFingerprint) {
      throw _failure(
        'mapping_lock.seed.changed',
        'The naming seed does not match the mapping lock fingerprint.',
        <String, Object?>{
          'expectedFingerprint': expectedFingerprint,
          'lockFingerprint': lock.seedFingerprint,
        },
      );
    }
  }

  bool _usesLegacySeedMode(AppConfig config, MappingLock lock) {
    if (config.appKey.trim().isEmpty) {
      return true;
    }
    return lock.seedFingerprint ==
        const AliasGenerator().seedFingerprint(config.namingSeed);
  }

  bool _usesLegacyAliasFormat(MappingLock lock) {
    return lock.parameters.values.any(
      (entry) => RegExp(r'^p_[a-z2-7]{12,64}$').hasMatch(entry.wireName),
    );
  }

  List<String> _validateHistoricalWireNames(
      AppConfig config, MappingLock lock) {
    final namesByWireName = <String, Set<String>>{};
    for (final entry in lock.parameters.entries) {
      namesByWireName.putIfAbsent(entry.value.wireName, () => <String>{}).add(
            entry.key,
          );
    }

    final warnings = <String>[];
    for (final entry in namesByWireName.entries) {
      if (entry.value.length < 2) {
        continue;
      }
      final approvedNames = config.legacySharedAliases[entry.key];
      if (approvedNames == null || !_sameNames(approvedNames, entry.value)) {
        throw _failure(
          'mapping_lock.wire_name.duplicate',
          'Wire alias ${entry.key} is assigned to multiple standard names.',
          <String, Object?>{
            'wireName': entry.key,
            'standardNames': entry.value.toList(),
          },
        );
      }
      final standardNames = entry.value.toList()..sort();
      warnings.add(
        'Approved legacy shared alias ${entry.key}: ${standardNames.join(', ')}.',
      );
    }
    return warnings;
  }

  bool _sameNames(Set<String> first, Set<String> second) {
    return first.length == second.length && first.containsAll(second);
  }

  ToolFailure _failure(
    String code,
    String message,
    Map<String, Object?> details,
  ) {
    return ToolFailure(code: code, message: message, details: details);
  }
}
