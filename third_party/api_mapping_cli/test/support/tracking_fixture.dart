import 'dart:io';

/// Writes a complete schema-1 consumer project used by workflow tests.
Future<void> writeTrackingConsumerProject(
  Directory project, {
  String app = 'sample',
  String appKey = 'sample-app-key',
  String seed = 'fixed-seed',
  String apiDartOutput = 'lib/generated/sample_api.g.dart',
  String sensorDartOutput = 'lib/generated/sample_sensor.g.dart',
  String backendDartOutput = 'lib/generated/sample_backend.g.dart',
}) async {
  final mapping = Directory('${project.path}/tool/api_mapping');
  await Directory('${mapping.path}/contracts').create(recursive: true);
  await File('${mapping.path}/app_contract.yaml')
      .writeAsString('''schemaVersion: 1
app: "$app"
appVersion: "1.0.0"
appKey: "$appKey"
namingSeed: "$seed"
template: "tool/api_mapping/parameter_template.csv"
generation:
  dartOutput: "$apiDartOutput"
  classPrefix: "Sample"
  classSuffix: "RequestParameters"
  mappedNameMember: "apiName"
sensorMapping:
  localNamePrefix: "s_"
  dartOutput: "$sensorDartOutput"
  eventClassName: "SampleSensorEvents"
  eventPropertyClassName: "SampleSensorEventProperties"
  userPropertyClassName: "SampleSensorUserProperties"
backendTrackMapping:
  localNamePrefix: "t_"
  dartOutput: "$backendDartOutput"
  eventClassName: "SampleBackendTrackEvents"
endpoints:
  - contract: "login.yaml"
    mappedName: "login"
legacySharedAliases: {}
''');
  await File('${mapping.path}/parameter_alias.lock.yaml')
      .writeAsString('''schemaVersion: 1
app: "$app"
seedFingerprint: "sha256:a76adeebd4a238b42161a8d8b52b8978df81fc96c50dc76ef302a9f7476df431"
parameters:
  "deviceId":
    wireName: "la_device_id"
    introducedIn: "1.0.0"
    source: "imported"
    retained: true
''');
  await File('${mapping.path}/sensor_mapping.lock.yaml')
      .writeAsString('''schemaVersion: 1
app: "$app"
seedFingerprint: "sha256:a76adeebd4a238b42161a8d8b52b8978df81fc96c50dc76ef302a9f7476df431"
mappings: []
''');
  await File('${mapping.path}/backend_track_mapping.lock.yaml')
      .writeAsString('''schemaVersion: 1
app: "$app"
seedFingerprint: "sha256:a76adeebd4a238b42161a8d8b52b8978df81fc96c50dc76ef302a9f7476df431"
events: {}
''');
  await File('${mapping.path}/parameter_template.csv')
      .writeAsString('标准字段英文名称,映射字段名\ndeviceId,la_device_id\ntoken,\n');
  await File('${mapping.path}/contracts/login.yaml')
      .writeAsString('''schemaVersion: 1
endpoint: "login"
description: "Login endpoint"
verified: true
parameters:
  - standardName: "deviceId"
    dartType: "String"
    required: true
    description: "Device identifier"
    verified: true
  - standardName: "token"
    dartType: "String"
    required: false
    description: "Session token"
    verified: true
''');
  await File('sensor_mapping.xlsx')
      .copy('${mapping.path}/sensor_mapping_template.xlsx');
  await File('backend_track_mapping.xlsx')
      .copy('${mapping.path}/backend_track_mapping_template.xlsx');
}
