import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('tracking lock codecs', () {
    test('sensor round trips in deterministic type and report order', () {
      final lock = SensorMappingLock(
        schemaVersion: 1,
        app: 'sample',
        seedFingerprint: 'sha256:example',
        mappings: <SensorMappingIdentity, TrackingMappingEntry>{
          const SensorMappingIdentity(
              dataType: SensorDataType.userProperty,
              reportName: 'app_id'): _entry('s_user'),
          const SensorMappingIdentity(
              dataType: SensorDataType.event,
              reportName: 'launch'): _entry('s_event'),
        },
      );
      const codec = SensorMappingLockCodec();
      final text = codec.encode(lock);
      final decoded = codec.parse(text, sourceName: 'lock');
      expect(decoded.mappings.keys.first.dataType, SensorDataType.event);
      expect(decoded.mappings.length, 2);
      expect(text, codec.encode(decoded));
    });

    test('backend round trips and sorts lexical event IDs', () {
      final lock = BackendTrackMappingLock(
        schemaVersion: 1,
        app: 'sample',
        seedFingerprint: 'sha256:example',
        events: <String, TrackingMappingEntry>{
          '9': _entry('t_nine'),
          '10': _entry('t_ten')
        },
      );
      const codec = BackendTrackMappingLockCodec();
      final text = codec.encode(lock);
      expect(text.indexOf('"10"'), lessThan(text.indexOf('"9"')));
      expect(codec.parse(text, sourceName: 'lock').events, hasLength(2));
    });

    test('rejects invalid source and malformed backend ID', () {
      const sensor = SensorMappingLockCodec();
      expect(
        () => sensor.parse('''schemaVersion: 1
app: "sample"
seedFingerprint: "sha256:x"
mappings:
  - dataType: "元事件"
    reportName: "x"
    localName: "s_x"
    introducedIn: "1"
    source: "wrong"
    retained: true
''', sourceName: 'lock'),
        throwsA(isA<ToolFailure>().having((error) => error.code, 'code',
            'tracking_lock.sensor.source.invalid')),
      );
      const backend = BackendTrackMappingLockCodec();
      expect(
        () => backend.parse('''schemaVersion: 1
app: "sample"
seedFingerprint: "sha256:x"
events:
  "1e3": {localName: "t_x", introducedIn: "1", source: "generated", retained: true}
''', sourceName: 'lock'),
        throwsA(isA<ToolFailure>().having((error) => error.code, 'code',
            'tracking_lock.backend.event_id.invalid')),
      );
    });
  });
}

TrackingMappingEntry _entry(String localName) => TrackingMappingEntry(
      localName: localName,
      introducedIn: '1.0.0',
      source: MappingSource.generated,
      retained: true,
    );
