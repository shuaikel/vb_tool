import 'dart:convert';

import 'package:yaml/yaml.dart';

import '../config/dart_generation_config_validator.dart';
import '../errors/tool_failure.dart';
import '../model/mapping_lock.dart';
import '../model/tracking_mapping.dart';

final class SensorMappingLockCodec {
  const SensorMappingLockCodec();

  SensorMappingLock parse(String yamlText, {required String sourceName}) {
    final document = _root(yamlText, sourceName);
    final entries = <SensorMappingIdentity, TrackingMappingEntry>{};
    final localNames = <String>{};
    final mappings = document['mappings'];
    if (mappings is! YamlList) {
      throw _failure('tracking_lock.schema.unsupported',
          'mappings must be a YAML list.', sourceName);
    }
    for (final value in mappings) {
      if (value is! YamlMap) {
        throw _failure('tracking_lock.schema.unsupported',
            'Every mapping must be a YAML mapping.', sourceName);
      }
      final dataTypeLabel = _text(value['dataType'],
          'tracking_lock.sensor.data_type.invalid', sourceName, 'dataType');
      final dataType = SensorDataType.fromLabel(dataTypeLabel);
      if (dataType == null) {
        throw _failure('tracking_lock.sensor.data_type.invalid',
            'Unsupported sensor data type.', sourceName);
      }
      final identity = SensorMappingIdentity(
        dataType: dataType,
        reportName: _text(value['reportName'],
            'tracking_lock.sensor.report_name.empty', sourceName, 'reportName'),
      );
      if (entries.containsKey(identity)) {
        throw _failure('tracking_lock.sensor.identity.duplicate',
            'Sensor identities must be unique.', sourceName);
      }
      final entry = _entry(value, sourceName, 'tracking_lock.sensor');
      if (!localNames.add(entry.localName)) {
        throw _failure('tracking_lock.local_name.duplicate',
            'Tracking local names must be unique.', sourceName);
      }
      entries[identity] = entry;
    }
    return SensorMappingLock(
      schemaVersion: 1,
      app: _text(document['app'], 'tracking_lock.app.empty', sourceName, 'app'),
      seedFingerprint: _text(
          document['seedFingerprint'],
          'tracking_lock.seed_fingerprint.empty',
          sourceName,
          'seedFingerprint'),
      mappings: entries,
    );
  }

  String encode(SensorMappingLock lock) {
    final buffer = _header(lock.schemaVersion, lock.app, lock.seedFingerprint);
    if (lock.mappings.isEmpty) return '${buffer}mappings: []\n';
    buffer.writeln('mappings:');
    final identities = lock.mappings.keys.toList()
      ..sort((first, second) {
        final byType = first.dataType.index.compareTo(second.dataType.index);
        return byType != 0
            ? byType
            : first.reportName.compareTo(second.reportName);
      });
    for (final identity in identities) {
      final entry = lock.mappings[identity]!;
      buffer.writeln('  - dataType: ${jsonEncode(identity.dataType.label)}');
      buffer.writeln('    reportName: ${jsonEncode(identity.reportName)}');
      _writeEntry(buffer, entry, indent: '    ');
    }
    return buffer.toString();
  }
}

final class BackendTrackMappingLockCodec {
  const BackendTrackMappingLockCodec();

  BackendTrackMappingLock parse(String yamlText, {required String sourceName}) {
    final document = _root(yamlText, sourceName);
    final entries = <String, TrackingMappingEntry>{};
    final localNames = <String>{};
    final events = document['events'];
    if (events is! YamlMap) {
      throw _failure('tracking_lock.schema.unsupported',
          'events must be a YAML mapping.', sourceName);
    }
    for (final event in events.entries) {
      final id = _text(event.key, 'tracking_lock.backend.event_id.invalid',
          sourceName, 'events');
      if (!RegExp(r'^[0-9]+$').hasMatch(id)) {
        throw _failure(
            'tracking_lock.backend.event_id.invalid',
            'Backend event IDs must be non-negative integer digit sequences.',
            sourceName);
      }
      if (event.value is! YamlMap) {
        throw _failure('tracking_lock.schema.unsupported',
            'Every event must be a YAML mapping.', sourceName);
      }
      if (entries.containsKey(id)) {
        throw _failure('tracking_lock.backend.event_id.duplicate',
            'Backend event IDs must be unique.', sourceName);
      }
      final entry =
          _entry(event.value as YamlMap, sourceName, 'tracking_lock.backend');
      if (!localNames.add(entry.localName)) {
        throw _failure('tracking_lock.local_name.duplicate',
            'Tracking local names must be unique.', sourceName);
      }
      entries[id] = entry;
    }
    return BackendTrackMappingLock(
      schemaVersion: 1,
      app: _text(document['app'], 'tracking_lock.app.empty', sourceName, 'app'),
      seedFingerprint: _text(
          document['seedFingerprint'],
          'tracking_lock.seed_fingerprint.empty',
          sourceName,
          'seedFingerprint'),
      events: entries,
    );
  }

  String encode(BackendTrackMappingLock lock) {
    final buffer = _header(lock.schemaVersion, lock.app, lock.seedFingerprint);
    if (lock.events.isEmpty) return '${buffer}events: {}\n';
    buffer.writeln('events:');
    final ids = lock.events.keys.toList()..sort();
    for (final id in ids) {
      buffer.writeln('  ${jsonEncode(id)}:');
      _writeEntry(buffer, lock.events[id]!, indent: '    ');
    }
    return buffer.toString();
  }
}

YamlMap _root(String yamlText, String sourceName) {
  final document = loadYaml(yamlText);
  if (document is! YamlMap ||
      document['schemaVersion'] is! int ||
      document['schemaVersion'] != 1) {
    throw _failure('tracking_lock.schema.unsupported',
        'Only tracking lock schema version 1 is supported.', sourceName);
  }
  return document;
}

StringBuffer _header(int schemaVersion, String app, String seedFingerprint) {
  return StringBuffer()
    ..writeln('schemaVersion: $schemaVersion')
    ..writeln('app: ${jsonEncode(app)}')
    ..writeln('seedFingerprint: ${jsonEncode(seedFingerprint)}');
}

void _writeEntry(StringBuffer buffer, TrackingMappingEntry entry,
    {required String indent}) {
  buffer.writeln('${indent}localName: ${jsonEncode(entry.localName)}');
  buffer.writeln('${indent}introducedIn: ${jsonEncode(entry.introducedIn)}');
  buffer.writeln('${indent}source: ${jsonEncode(entry.source.name)}');
  buffer.writeln('${indent}retained: ${entry.retained}');
}

TrackingMappingEntry _entry(
    YamlMap node, String sourceName, String codePrefix) {
  final sourceValue =
      _text(node['source'], '$codePrefix.source.invalid', sourceName, 'source');
  final source = switch (sourceValue) {
    'imported' => MappingSource.imported,
    'generated' => MappingSource.generated,
    _ => throw _failure('$codePrefix.source.invalid',
        'Tracking source must be imported or generated.', sourceName),
  };
  final retained = node['retained'];
  if (retained is! bool || !retained) {
    throw _failure('$codePrefix.retained.invalid',
        'Tracking entries must be retained.', sourceName);
  }
  final localName = _text(node['localName'], '$codePrefix.local_name.invalid',
      sourceName, 'localName');
  try {
    const DartGenerationConfigValidator().validateIdentifier(localName,
        field: 'localName', sourceName: sourceName);
  } on ToolFailure {
    throw _failure('$codePrefix.local_name.invalid',
        'Tracking local names must be valid Dart identifiers.', sourceName);
  }
  return TrackingMappingEntry(
    localName: localName,
    introducedIn: _text(node['introducedIn'], '$codePrefix.introduced_in.empty',
        sourceName, 'introducedIn'),
    source: source,
    retained: retained,
  );
}

String _text(Object? value, String code, String sourceName, String field) {
  if (value is! String || value.trim().isEmpty) {
    throw _failure(code, 'The $field field must be non-empty.', sourceName);
  }
  return value;
}

ToolFailure _failure(String code, String message, String sourceName) =>
    ToolFailure(
      code: code,
      message: message,
      details: <String, Object?>{'sourceName': sourceName},
    );
