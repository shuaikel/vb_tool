import '../model/mapping_lock.dart';
import '../model/mapping_plan.dart';
import 'dart_field_name_resolver.dart';

final class MarkdownGenerator {
  const MarkdownGenerator();

  String generate(MappingPlan plan) {
    final lines = <String>[
      '# App 参数映射',
      '',
      '## 警告',
      '',
      if (plan.warnings.isEmpty)
        '- 无。'
      else ...[
        for (final warning in plan.warnings) '- ${_cell(warning)}',
      ],
      '',
      '## 当前接口映射',
    ];

    for (final endpoint in plan.endpoints) {
      lines
        ..add('')
        ..add('### ${_cell(endpoint.mappedName)}');
      if (endpoint.responseDartType != null) {
        lines
          ..add('')
          ..add('#### 请求参数');
      }
      lines
        ..add('')
        ..add('| 接口映射名 | Dart 字段 | 网络参数 | 标准参数 | Dart 类型 | 必传 | 说明 |')
        ..add('| --- | --- | --- | --- | --- | --- | --- |');
      final orderedParameters = <ResolvedParameter>[
        ...endpoint.parameters.where((parameter) => parameter.required),
        ...endpoint.parameters.where((parameter) => !parameter.required),
      ];
      final fields = const DartFieldNameResolver().resolve(orderedParameters);
      for (final field in fields) {
        final parameter = field.parameter;
        final dartType =
            !parameter.required && !parameter.dartType.endsWith('?')
                ? '${parameter.dartType}?'
                : parameter.dartType;
        lines.add(
          '| ${_cell(endpoint.mappedName)} '
          '| ${_cell(field.name)} '
          '| ${_cell(parameter.wireName)} '
          '| ${_cell(parameter.standardName)} '
          '| ${_cell(dartType)} '
          '| ${parameter.required ? '是' : '否'} '
          '| ${_cell(parameter.description)} |',
        );
      }
      if (endpoint.responseDartType != null) {
        lines
          ..add('')
          ..add('#### 响应参数')
          ..add('')
          ..add('响应根类型：`${_cell(endpoint.responseDartType!)}`。')
          ..add('')
          ..add('| 接口映射名 | Dart 常量 | 网络参数 | 标准参数 | Dart 类型 | 必传 | 说明 |')
          ..add('| --- | --- | --- | --- | --- | --- | --- |');
        final responseFields = const DartFieldNameResolver().resolve(
          endpoint.responseParameters,
          reservedNames: const <String>{'responseDartType'},
        );
        for (final field in responseFields) {
          final parameter = field.parameter;
          lines.add(
            '| ${_cell(endpoint.mappedName)} '
            '| ${_cell(field.name)} '
            '| ${_cell(parameter.wireName)} '
            '| ${_cell(parameter.standardName)} '
            '| ${_cell(parameter.dartType)} '
            '| 否 '
            '| ${_cell(parameter.description)} |',
          );
        }
      }
    }

    lines
      ..add('')
      ..add('## 保留的历史映射')
      ..add('')
      ..add('| 标准参数 | 网络参数 | 来源 | 引入版本 |')
      ..add('| --- | --- | --- | --- |');
    for (final standardName in plan.retainedStandardNames) {
      final entry = plan.lock.parameters[standardName];
      if (entry == null) {
        continue;
      }
      lines.add(_retainedRow(standardName, entry));
    }

    return '${lines.join('\n')}\n';
  }

  String _retainedRow(String standardName, MappingEntry entry) {
    return '| ${_cell(standardName)} '
        '| ${_cell(entry.wireName)} '
        '| ${entry.source.name} '
        '| ${_cell(entry.introducedIn)} |';
  }

  String _cell(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll('|', r'\|')
        .replaceAll('\r\n', '<br>')
        .replaceAll('\r', '<br>')
        .replaceAll('\n', '<br>');
  }
}
