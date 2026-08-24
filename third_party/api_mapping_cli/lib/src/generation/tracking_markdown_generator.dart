import '../model/tracking_mapping.dart';

/// Generates human-reviewable tracking mapping documents.
final class TrackingMarkdownGenerator {
  const TrackingMarkdownGenerator();

  String generateSensor(TrackingMappingPlan plan) {
    final lines = <String>[
      '# 神策属性映射',
      '',
      '## 当前映射',
      '',
      '| 数据类型 | 上报命名 | 本地命名 | 来源 | 引入版本 |',
      '| --- | --- | --- | --- | --- |',
      for (final mapping in plan.sensorMappings)
        _sensorRow(mapping.row.identity, mapping.entry),
      '',
      '## 保留的历史映射',
      '',
      '| 数据类型 | 上报命名 | 本地命名 | 来源 | 引入版本 |',
      '| --- | --- | --- | --- | --- |',
      for (final identity in _orderedSensorHistory(plan))
        _sensorRow(identity, plan.sensorLock.mappings[identity]!),
    ];
    return '${lines.join('\n')}\n';
  }

  String generateBackendTrack(TrackingMappingPlan plan) {
    final lines = <String>[
      '# 后台埋点映射',
      '',
      '## 当前映射',
      '',
      '| 上报事件 ID | 本地命名 | 来源 | 引入版本 |',
      '| --- | --- | --- | --- |',
      for (final mapping in plan.backendTrackMappings)
        _backendRow(mapping.row.reportEventId, mapping.entry),
      '',
      '## 保留的历史映射',
      '',
      '| 上报事件 ID | 本地命名 | 来源 | 引入版本 |',
      '| --- | --- | --- | --- |',
      for (final id in _orderedBackendHistory(plan))
        _backendRow(id, plan.backendTrackLock.events[id]!),
    ];
    return '${lines.join('\n')}\n';
  }

  Iterable<SensorMappingIdentity> _orderedSensorHistory(
    TrackingMappingPlan plan,
  ) {
    final identities = plan.retainedSensorIdentities.toList()
      ..sort((first, second) {
        final type = first.dataType.index.compareTo(second.dataType.index);
        return type != 0 ? type : first.reportName.compareTo(second.reportName);
      });
    return identities;
  }

  Iterable<String> _orderedBackendHistory(TrackingMappingPlan plan) {
    final ids = plan.retainedBackendTrackIds.toList()..sort();
    return ids;
  }

  String _sensorRow(
          SensorMappingIdentity identity, TrackingMappingEntry entry) =>
      '| ${_cell(identity.dataType.label)} '
      '| ${_cell(identity.reportName)} '
      '| ${_cell(entry.localName)} '
      '| ${entry.source.name} '
      '| ${_cell(entry.introducedIn)} |';

  String _backendRow(String id, TrackingMappingEntry entry) => '| ${_cell(id)} '
      '| ${_cell(entry.localName)} '
      '| ${entry.source.name} '
      '| ${_cell(entry.introducedIn)} |';

  String _cell(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('|', r'\|')
      .replaceAll('\r\n', '<br>')
      .replaceAll('\r', '<br>')
      .replaceAll('\n', '<br>');
}
