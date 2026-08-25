# Sensor and Backend Tracking Mapping Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extend the existing Dart CLI so one schema-version-1 configuration atomically generates API parameter mappings, Sensors Analytics mappings, backend tracking mappings, populated XLSX imports, and configurable Dart constants.

**Architecture:** Keep the existing `init` / `sync` / `check` workflow and add focused tracking components behind it. A lossless OpenXML adapter reads and patches the supplied XLSX templates, a tracking planner owns append-only names and locks, and the existing atomic artifact bundle writes text and binary outputs in one transaction.

**Tech Stack:** Dart `>=3.3.0 <4.0.0`, `args`, `archive ^4.0.9`, `crypto`, `csv`, `path`, `xml ^6.5.0`, `yaml`, `test`, and `lints`.

## Global Constraints

- The final consumer configuration uses `schemaVersion: 1`; the unreleased schema-version-2 configuration is not supported.
- Sensors Analytics and backend tracking are always configured, synchronized, and checked together.
- One project-level `appKey` is copied to every data row in both generated XLSX workbooks.
- `init` writes an empty `appKey`; `sync` and `check` reject it until the developer fills it.
- A Sensors Analytics mapping identity is the exact, case-sensitive pair `data type + reported name`.
- Supported Sensors Analytics data types are exactly `元事件`, `事件属性`, and `用户属性`.
- Backend reported event IDs are non-negative integer digit sequences and must be handled from their original OpenXML lexical values.
- Sensors Analytics and backend tracking have independent configured local-name prefixes.
- New local names use the configured prefix plus lower Base32 HMAC-SHA256 characters; collisions extend by two characters.
- Existing imported or generated local names are append-only and never change during normal `sync`.
- Sensors Analytics generates three configured constant classes; backend tracking generates one configured constant class.
- Constant member names and constant string values both equal the generated local name.
- Reported names and event IDs may appear in documentation comments and build artifacts, but no runtime reverse mapping is generated.
- The two populated XLSX output paths are fixed at `tool/api_mapping/full_sensor_mapping.xlsx` and `tool/api_mapping/full_backend_track_mapping.xlsx`.
- API, Sensors Analytics, and backend tracking Dart paths are configurable, distinct, project-relative `.dart` files.
- XLSX generation patches only target cells and preserves unrelated workbook parts, styles, validations, relationships, and reported ID cells.
- Equal inputs must produce byte-identical XLSX outputs so `check` can compare bytes.
- Every `sync` is one atomic transaction; a failure in any mapping domain leaves every project file unchanged.

---

## Planned File Map

| Path | Responsibility |
|---|---|
| `pubspec.yaml` | Add the ZIP and XML dependencies compatible with Dart 3.3 |
| `.gitattributes` | Mark bundled XLSX templates as binary |
| `sensor_mapping.xlsx` | Bundled standard Sensors Analytics blank template |
| `backend_track_mapping.xlsx` | Bundled standard backend tracking blank template |
| `lib/src/io/atomic_file_set_writer.dart` | Carry and atomically write both UTF-8 text and binary artifacts |
| `lib/src/model/app_config.dart` | Consolidated schema-1 App, API, sensor, and backend tracking configuration |
| `lib/src/config/app_config_codec.dart` | Parse and emit the commented schema-1 YAML |
| `lib/src/config/tracking_generation_config_validator.dart` | Validate tracking prefixes, class names, and output-path collisions |
| `lib/src/model/generated_output_lock.dart` | Track all three generated Dart paths |
| `lib/src/config/generated_output_lock_codec.dart` | Encode and parse the consolidated output lock |
| `lib/src/xlsx/open_xml_workbook.dart` | Lossless XLSX ZIP/XML reading, sheet selection, cell decoding, and string-cell patching |
| `lib/src/model/tracking_mapping.dart` | Sensor/backend template rows, identities, resolved rows, locks, and plan types |
| `lib/src/xlsx/sensor_mapping_workbook.dart` | Validate and render the Sensors Analytics workbook contract |
| `lib/src/xlsx/backend_track_mapping_workbook.dart` | Validate and render backend tracking IDs without numeric conversion |
| `lib/src/config/tracking_lock_codec.dart` | Deterministic sensor and backend tracking lock YAML |
| `lib/src/mapping/tracking_lock_initializer.dart` | Import existing local names during `init` |
| `lib/src/mapping/tracking_mapping_planner.dart` | Validate locks and append stable new tracking mappings |
| `lib/src/mapping/alias_generator.dart` | Add domain identity and configurable prefix support without changing API aliases |
| `lib/src/generation/tracking_dart_generator.dart` | Generate three sensor classes and one backend class |
| `lib/src/generation/tracking_markdown_generator.dart` | Generate sensor/backend review documents |
| `lib/src/workflow/init_workflow.dart` | Initialize all three locks and the consolidated App config |
| `lib/src/cli/cli_runner.dart` | Resolve bundled/custom XLSX templates and write binary initialization artifacts |
| `lib/src/workflow/sync_workflow.dart` | Build one complete text/binary artifact bundle and validate historical snapshots |
| `lib/src/workflow/check_workflow.dart` | Compare expected text and binary bytes without writes |
| `lib/api_mapping_cli.dart` | Export the new reusable public types |
| `test/support/tracking_fixture.dart` | Shared schema-1 config and temporary consumer-project fixture |
| `test/io/atomic_file_set_writer_test.dart` | Binary staging, conflict, and rollback tests |
| `test/config/app_config_codec_test.dart` | Consolidated schema and validation tests |
| `test/config/generated_output_lock_codec_test.dart` | Three-output lock tests |
| `test/xlsx/open_xml_workbook_test.dart` | OpenXML decoding, patching, preservation, and determinism tests |
| `test/xlsx/sensor_mapping_workbook_test.dart` | Sensor workbook contract tests |
| `test/xlsx/backend_track_mapping_workbook_test.dart` | Backend workbook contract tests |
| `test/config/tracking_lock_codec_test.dart` | Tracking lock round-trip and validation tests |
| `test/mapping/tracking_mapping_planner_test.dart` | Namespaced identity, prefix, collision, and append-only tests |
| `test/generation/tracking_dart_generator_test.dart` | Configured class and constant generation tests |
| `test/generation/tracking_markdown_generator_test.dart` | Review-document tests |
| `test/workflow/init_workflow_test.dart` | Existing XLSX import tests |
| `test/cli/cli_runner_test.dart` | Optional template and default configuration tests |
| `test/workflow/sync_workflow_test.dart` | Unified bundle, history, cleanup, and rollback tests |
| `test/workflow/check_workflow_test.dart` | XLSX and stale-output drift tests |
| `test/integration/lifecycle_test.dart` | Full two-App lifecycle across all mapping domains |
| `README.md` | Installation, configuration, usage, imports, outputs, and Dart examples |
| `CHANGELOG.md` | Pre-adoption schema consolidation and new mapping domains |

---

### Task 1: Make Artifact Bundles Binary-Safe

**Files:**
- Modify: `lib/src/io/atomic_file_set_writer.dart:8-104`
- Modify: `lib/src/workflow/check_workflow.dart:54-92`
- Modify: `test/io/atomic_file_set_writer_test.dart:1-259`
- Modify: `test/workflow/check_workflow_test.dart:1-214`

**Interfaces:**
- Produces: `ArtifactBundle(Map<String, String> textFiles, {Map<String, List<int>> binaryFiles, Set<String> deletePaths})`
- Produces: `ArtifactBundle.files -> Map<String, List<int>>`
- Preserves: `ArtifactBundle.textFiles` for callers that inspect generated text

- [ ] **Step 1: Write a failing binary artifact writer test**

Add a test that writes bytes which cannot round-trip through UTF-8:

```dart
test('writes binary artifacts without UTF-8 conversion', () async {
  final project = await Directory.systemTemp.createTemp('binary_bundle_');
  addTearDown(() => project.delete(recursive: true));
  final bytes = <int>[0x50, 0x4b, 0x03, 0x04, 0xff, 0x00];

  await AtomicFileSetWriter().write(
    project.path,
    ArtifactBundle(
      const <String, String>{'generated/readme.txt': 'text\n'},
      binaryFiles: <String, List<int>>{'generated/output.xlsx': bytes},
    ),
  );

  expect(
    await File('${project.path}/generated/output.xlsx').readAsBytes(),
    bytes,
  );
});
```

Add a second test that puts the same path in `textFiles` and `binaryFiles` and
expects `ToolFailure.code == 'output.path.write_conflict'`.

- [ ] **Step 2: Run the focused test and verify RED**

Run:

```bash
dart test test/io/atomic_file_set_writer_test.dart
```

Expected: compilation fails because `ArtifactBundle` has no `binaryFiles`
argument.

- [ ] **Step 3: Implement one immutable byte map**

Keep the current positional text-map API and add binary support:

```dart
final class ArtifactBundle {
  ArtifactBundle(
    Map<String, String> textFiles, {
    Map<String, List<int>> binaryFiles = const <String, List<int>>{},
    Set<String> deletePaths = const <String>{},
  })  : textFiles = Map<String, String>.unmodifiable(textFiles),
        binaryFiles = Map<String, List<int>>.unmodifiable(
          binaryFiles.map(
            (path, bytes) => MapEntry<String, List<int>>(
              path,
              List<int>.unmodifiable(bytes),
            ),
          ),
        ),
        deletePaths = Set<String>.unmodifiable(deletePaths) {
    final conflicts = textFiles.keys.toSet().intersection(binaryFiles.keys.toSet());
    if (conflicts.isNotEmpty) {
      throw ToolFailure(
        code: 'output.path.write_conflict',
        message: 'An output path cannot be both text and binary.',
        details: <String, Object?>{'paths': conflicts.toList()..sort()},
      );
    }
  }

  final Map<String, String> textFiles;
  final Map<String, List<int>> binaryFiles;
  final Set<String> deletePaths;

  Map<String, List<int>> get files => Map<String, List<int>>.unmodifiable(
        <String, List<int>>{
          for (final entry in textFiles.entries)
            entry.key: List<int>.unmodifiable(utf8.encode(entry.value)),
          for (final entry in binaryFiles.entries)
            entry.key: entry.value,
        },
      );
}
```

Update `AtomicFileSetWriter.write` to sort `bundle.files.keys`, stage the byte
list directly, and check write/delete conflicts against `bundle.files`.

- [ ] **Step 4: Make `check` compare the shared byte map**

Change `CheckWorkflow.run` to use:

```dart
final expectedFiles = result.bundle.files;
for (final path in expectedFiles.keys.toList()..sort()) {
  final file = File(p.join(projectRoot, path));
  if (!await file.exists()) {
    differences.add(FileDifference(path: path, kind: DifferenceKind.missing));
  } else if (!_sameBytes(await file.readAsBytes(), expectedFiles[path]!)) {
    differences.add(FileDifference(path: path, kind: DifferenceKind.changed));
  }
}
```

Keep the existing missing, changed, unexpected, and no-write assertions. The
real binary drift case is added after XLSX outputs enter `SyncWorkflow` in
Task 8.

- [ ] **Step 5: Run focused and existing workflow tests**

Run:

```bash
dart test test/io/atomic_file_set_writer_test.dart test/workflow/check_workflow_test.dart
```

Expected: all tests pass, including existing rollback and modification-time
tests.

- [ ] **Step 6: Commit the binary artifact boundary**

```bash
git add lib/src/io/atomic_file_set_writer.dart lib/src/workflow/check_workflow.dart test/io/atomic_file_set_writer_test.dart test/workflow/check_workflow_test.dart
git commit -m "refactor: support binary generated artifacts"
```

---

### Task 2: Consolidate App Configuration and Output Tracking as Schema 1

**Files:**
- Modify: `lib/src/model/app_config.dart:1-53`
- Modify: `lib/src/config/app_config_codec.dart:1-318`
- Create: `lib/src/config/tracking_generation_config_validator.dart`
- Modify: `lib/src/model/generated_output_lock.dart:1-9`
- Modify: `lib/src/config/generated_output_lock_codec.dart:1-46`
- Modify: `lib/api_mapping_cli.dart:1-26`
- Modify: `test/config/app_config_codec_test.dart:1-335`
- Modify: `test/config/generated_output_lock_codec_test.dart:1-45`
- Create: `test/config/tracking_generation_config_validator_test.dart`

**Interfaces:**
- Produces: `SensorMappingConfig`
- Produces: `BackendTrackMappingConfig`
- Extends: `AppConfig` with `appKey`, `sensorMapping`, and `backendTrackMapping`
- Produces: `TrackingGenerationConfigValidator.validate(AppConfig, {required String sourceName})`
- Replaces: `GeneratedOutputLock.dartOutput` with `apiDartOutput`, `sensorDartOutput`, and `backendTrackDartOutput`

- [ ] **Step 1: Write failing schema-1 round-trip tests**

Use one complete literal config:

```dart
const yaml = '''
schemaVersion: 1
app: "sample"
appVersion: "1.0.0"
appKey: ""
namingSeed: "fixed-seed"
template: "tool/api_mapping/parameter_template.csv"
generation:
  dartOutput: "lib/generated/api.g.dart"
  classPrefix: "Sample"
  classSuffix: "Parameters"
  mappedNameMember: "apiName"
sensorMapping:
  localNamePrefix: "s_"
  dartOutput: "lib/generated/sensor.g.dart"
  eventClassName: "SampleSensorEvents"
  eventPropertyClassName: "SampleSensorEventProperties"
  userPropertyClassName: "SampleSensorUserProperties"
backendTrackMapping:
  localNamePrefix: "t_"
  dartOutput: "lib/generated/backend_track.g.dart"
  eventClassName: "SampleBackendTrackEvents"
endpoints: []
legacySharedAliases: {}
''';
```

Assert all fields, assert `appKey` is allowed to be empty during parsing, encode
then parse again, and assert the encoded text contains the Chinese comments
for `appKey`, both prefixes, both Dart paths, and all class-name fields.

Add rejection tests for:

- schema version 2 (`app.schema.unsupported`);
- missing sensor or backend section;
- duplicate tracking class names;
- equal API and sensor output paths;
- prefix `9bad`;
- class name `class`.

- [ ] **Step 2: Run configuration tests and verify RED**

Run:

```bash
dart test test/config/app_config_codec_test.dart test/config/tracking_generation_config_validator_test.dart
```

Expected: schema 1 is rejected by the existing codec and the tracking types do
not exist.

- [ ] **Step 3: Add exact configuration models**

Add:

```dart
final class SensorMappingConfig {
  const SensorMappingConfig({
    required this.localNamePrefix,
    required this.dartOutput,
    required this.eventClassName,
    required this.eventPropertyClassName,
    required this.userPropertyClassName,
  });

  final String localNamePrefix;
  final String dartOutput;
  final String eventClassName;
  final String eventPropertyClassName;
  final String userPropertyClassName;
}

final class BackendTrackMappingConfig {
  const BackendTrackMappingConfig({
    required this.localNamePrefix,
    required this.dartOutput,
    required this.eventClassName,
  });

  final String localNamePrefix;
  final String dartOutput;
  final String eventClassName;
}
```

Add `String appKey`, `SensorMappingConfig sensorMapping`, and
`BackendTrackMappingConfig backendTrackMapping` as required `AppConfig`
constructor fields.

- [ ] **Step 4: Implement tracking generation validation**

Expose a reusable public identifier check from
`DartGenerationConfigValidator`:

```dart
void validateIdentifier(
  String value, {
  required String field,
  required String sourceName,
});
```

Implement `TrackingGenerationConfigValidator.validate` to:

- validate `${localNamePrefix}a` as a Dart identifier;
- validate all four tracking class names;
- require the four tracking class names to be unique;
- validate both tracking `.dart` paths;
- normalize and require API, sensor, and backend Dart paths to be distinct.

Use stable codes:

```text
app.tracking.prefix.invalid
app.tracking.class_name.duplicate
app.tracking.dart_output.duplicate
```

- [ ] **Step 5: Rewrite codec parsing and commented encoding**

`AppConfigCodec` accepts only integer schema version 1. Parse `appKey` as a
string which may be empty; keep non-empty validation for all other required
fields. Parse both tracking mappings, call both generation validators, and
emit the exact field order shown in Step 1 with Chinese comments.

The encoder must remain deterministic: endpoint and legacy alias ordering
stays unchanged and comments are fixed string literals.

- [ ] **Step 6: Write failing three-output lock tests**

Construct:

```dart
const lock = GeneratedOutputLock(
  schemaVersion: 1,
  apiDartOutput: 'lib/generated/api.g.dart',
  sensorDartOutput: 'lib/generated/sensor.g.dart',
  backendTrackDartOutput: 'lib/generated/backend.g.dart',
);
```

Assert round-trip and rejection of a missing `outputs.sensor` or an escaping
path.

- [ ] **Step 7: Implement the consolidated output lock**

Use this YAML:

```yaml
schemaVersion: 1
outputs:
  api: "lib/generated/api.g.dart"
  sensor: "lib/generated/sensor.g.dart"
  backendTrack: "lib/generated/backend.g.dart"
```

Validate all paths with `DartGenerationConfigValidator.validateOutputPath`.
Reject duplicate normalized paths with
`generated_output_lock.path.duplicate`.

- [ ] **Step 8: Run focused tests and analysis**

Run:

```bash
dart test test/config/app_config_codec_test.dart test/config/generated_output_lock_codec_test.dart test/config/tracking_generation_config_validator_test.dart
dart analyze
```

Expected: all focused tests pass and analysis reports no issues.

- [ ] **Step 9: Commit the consolidated schema**

```bash
git add lib/src/model/app_config.dart lib/src/config/app_config_codec.dart lib/src/config/dart_generation_config_validator.dart lib/src/config/tracking_generation_config_validator.dart lib/src/model/generated_output_lock.dart lib/src/config/generated_output_lock_codec.dart lib/api_mapping_cli.dart test/config/app_config_codec_test.dart test/config/generated_output_lock_codec_test.dart test/config/tracking_generation_config_validator_test.dart
git commit -m "feat: define consolidated tracking configuration"
```

---

### Task 3: Build the Lossless OpenXML Workbook Adapter

**Files:**
- Modify: `pubspec.yaml:9-18`
- Modify: `.gitattributes:1-2`
- Modify: `.gitignore:1-7`
- Add: `sensor_mapping.xlsx`
- Add: `backend_track_mapping.xlsx`
- Create: `lib/src/xlsx/open_xml_workbook.dart`
- Create: `test/xlsx/open_xml_workbook_test.dart`

**Interfaces:**
- Produces: `OpenXmlWorkbook.parse(List<int> bytes, {required String sourceName})`
- Produces: `OpenXmlSheet selectSingleSheetByHeaders(List<String> headers)`
- Produces: `List<int> writeStrings(OpenXmlSheet sheet, Map<String, String> values)`
- Produces: `OpenXmlCellValue.text`, `OpenXmlCellValue.lexicalValue`, and `OpenXmlCellValue.type`

- [ ] **Step 1: Add compatible ZIP/XML dependencies and binary attributes**

Add:

```yaml
dependencies:
  archive: ^4.0.9
  xml: ^6.5.0
```

Keep the existing dependencies. Add:

```gitattributes
*.xlsx binary
```

Because this repository is a reusable package and currently does not track a
resolution lock, add:

```gitignore
pubspec.lock
```

Stage the two user-supplied standard templates at their current repository-root
paths; do not rewrite them.

Run:

```bash
dart pub get
```

Expected: dependency resolution succeeds under the existing Dart SDK range.

- [ ] **Step 2: Write failing real-template decoding tests**

Tests must assert:

```dart
final sensor = OpenXmlWorkbook.parse(
  File('sensor_mapping.xlsx').readAsBytesSync(),
  sourceName: 'sensor_mapping.xlsx',
);
final sheet = sensor.selectSingleSheetByHeaders(
  const <String>['应用appkey', '数据类型', '本地命名', '上报命名'],
);

expect(sheet.name, 'Sheet1');
expect(sheet.rows.length, 110);
expect(sheet.cell('B2').text, '元事件');
expect(sheet.cell('D2').text, 'Attribution');
```

For the backend template assert:

```dart
expect(sheet.cell('C2').lexicalValue, '9000000135');
expect(sheet.cell('C2').type, OpenXmlCellType.number);
```

Add corrupt ZIP, missing relationship, zero matching sheet, and two matching
sheet cases with stable `xlsx.*` error codes.

- [ ] **Step 3: Run decoding tests and verify RED**

Run:

```bash
dart test test/xlsx/open_xml_workbook_test.dart
```

Expected: compilation fails because the OpenXML adapter does not exist.

- [ ] **Step 4: Implement ZIP and workbook relationship loading**

`OpenXmlWorkbook.parse` must:

1. decode the ZIP;
2. copy every archive entry into an ordered in-memory package map;
3. parse `xl/workbook.xml`;
4. parse `xl/_rels/workbook.xml.rels`;
5. resolve each worksheet relationship target under `xl/`;
6. parse `xl/sharedStrings.xml` when present;
7. retain original bytes for every unmodified package entry.

Resolve XML elements by namespace URI plus local name, not by a hard-coded
prefix. Convert parser and relationship failures to `ToolFailure` codes:

```text
xlsx.archive.invalid
xlsx.workbook.missing
xlsx.relationships.missing
xlsx.worksheet.missing
xlsx.shared_string.invalid
```

- [ ] **Step 5: Implement exact cell decoding and header selection**

Support cell types:

- shared string (`t="s"`);
- inline string (`t="inlineStr"`);
- string (`t="str"`);
- numeric/default.

`text` is the decoded user-facing value. `lexicalValue` is the untouched `<v>`
text for numeric/default cells. `selectSingleSheetByHeaders` examines row 1,
maps exact header strings to columns, and rejects zero or multiple matching
worksheets with:

```text
xlsx.sheet.headers.missing
xlsx.sheet.headers.ambiguous
```

- [ ] **Step 6: Write failing string patch and preservation tests**

Patch absent cells in the supplied templates:

```dart
final rendered = workbook.writeStrings(
  sheet,
  const <String, String>{
    'A2': 'sample-app-key',
    'C2': 's_example',
  },
);
final reparsed = OpenXmlWorkbook.parse(rendered, sourceName: 'rendered.xlsx');
final renderedSheet = reparsed.selectSingleSheetByHeaders(sensorHeaders);

expect(renderedSheet.cell('A2').text, 'sample-app-key');
expect(renderedSheet.cell('C2').text, 's_example');
expect(renderedSheet.cell('D2').text, 'Attribution');
```

Also assert:

- repeated rendering returns the same byte list;
- `xl/sharedStrings.xml`, styles, table definitions, validation relationships,
  and every non-target worksheet entry have identical uncompressed contents;
- backend `C2` retains the lexical value `9000000135`.

- [ ] **Step 7: Implement deterministic string-cell insertion**

For each target address:

1. find the existing row element;
2. replace or insert the cell in column order;
3. derive the style from the existing cell or the matching `<col style>`;
4. write `t="inlineStr"` with escaped `<is><t>` content;
5. set `xml:space="preserve"` when the string begins or ends with whitespace;
6. leave dimensions, tables, validations, formulas, and non-target cells
   untouched.

Rebuild the ZIP in the original entry order. Give every emitted archive entry
the same fixed timestamp and permissions so equal package contents produce
equal bytes.

- [ ] **Step 8: Run OpenXML tests twice**

Run:

```bash
dart test test/xlsx/open_xml_workbook_test.dart
dart test test/xlsx/open_xml_workbook_test.dart
```

Expected: both runs pass; the determinism assertion compares byte lists inside
each run.

- [ ] **Step 9: Commit the OpenXML foundation and templates**

```bash
git add pubspec.yaml .gitattributes .gitignore sensor_mapping.xlsx backend_track_mapping.xlsx lib/src/xlsx/open_xml_workbook.dart test/xlsx/open_xml_workbook_test.dart
git commit -m "feat: add lossless xlsx mapping adapter"
```

---

### Task 4: Implement Sensor and Backend Workbook Contracts

**Files:**
- Create: `lib/src/model/tracking_mapping.dart`
- Create: `lib/src/xlsx/sensor_mapping_workbook.dart`
- Create: `lib/src/xlsx/backend_track_mapping_workbook.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/xlsx/sensor_mapping_workbook_test.dart`
- Create: `test/xlsx/backend_track_mapping_workbook_test.dart`

**Interfaces:**
- Produces: `SensorDataType`, `SensorMappingIdentity`, `SensorTemplateRow`, and `BackendTrackTemplateRow`
- Produces: `SensorMappingWorkbook.parse(List<int>, {required String sourceName})`
- Produces: `SensorMappingWorkbook.render({required String appKey, required Map<SensorMappingIdentity, String> localNames})`
- Produces: `BackendTrackMappingWorkbook.parse(List<int>, {required String sourceName})`
- Produces: `BackendTrackMappingWorkbook.render({required String appKey, required Map<String, String> localNames})`

- [ ] **Step 1: Write failing sensor contract tests**

Against `sensor_mapping.xlsx`, assert:

```dart
final workbook = SensorMappingWorkbook.parse(
  File('sensor_mapping.xlsx').readAsBytesSync(),
  sourceName: 'sensor_mapping.xlsx',
);

expect(workbook.rows.length, 109);
expect(
  workbook.rows.where((row) => row.dataType == SensorDataType.event).length,
  20,
);
expect(
  workbook.rows
      .where((row) => row.dataType == SensorDataType.eventProperty)
      .length,
  56,
);
expect(
  workbook.rows
      .where((row) => row.dataType == SensorDataType.userProperty)
      .length,
  33,
);
```

Find both `app_id` rows and assert their `SensorMappingIdentity` values are not
equal. Add fixtures that reject unknown data type, blank reported name,
duplicate identity, two App keys, duplicate imported local name, and imported
local name with surrounding whitespace.

- [ ] **Step 2: Run sensor tests and verify RED**

Run:

```bash
dart test test/xlsx/sensor_mapping_workbook_test.dart
```

Expected: compilation fails because the sensor workbook types do not exist.

- [ ] **Step 3: Implement sensor row parsing**

Use:

```dart
enum SensorDataType {
  event('元事件'),
  eventProperty('事件属性'),
  userProperty('用户属性');

  const SensorDataType(this.label);
  final String label;
}

final class SensorMappingIdentity {
  const SensorMappingIdentity({
    required this.dataType,
    required this.reportName,
  });

  final SensorDataType dataType;
  final String reportName;

  String get hashMessage => 'sensor:${dataType.label}:$reportName';
}
```

Implement value equality and `hashCode`. Parse the exact headers, skip no data
rows, and retain `rowNumber`, optional imported App key, and optional imported
local name. Use stable `sensor_workbook.*` failures.

- [ ] **Step 4: Write and pass sensor rendering tests**

Build a `localNames` map for all 109 identities, render with
`appKey: 'sample-key'`, reparse, and assert every row has that App key and its
expected local name. Compare every `数据类型` and `上报命名` cell before and
after.

Run:

```bash
dart test test/xlsx/sensor_mapping_workbook_test.dart
```

Expected: all sensor tests pass.

- [ ] **Step 5: Write failing backend contract tests**

Assert the bundled IDs are exactly:

```dart
expect(
  workbook.rows.map((row) => row.reportEventId),
  <String>['9000000135', '9000000136', '2000000009', '2000000008'],
);
```

Add rejection tests for blank, negative, fractional, exponent, duplicate ID,
two App keys, duplicate imported local name, and whitespace around an imported
local name.

- [ ] **Step 6: Implement backend parsing and rendering**

Use:

```dart
final class BackendTrackTemplateRow {
  const BackendTrackTemplateRow({
    required this.rowNumber,
    required this.importedAppKey,
    required this.importedLocalName,
    required this.reportEventId,
  });

  final int rowNumber;
  final String? importedAppKey;
  final String? importedLocalName;
  final String reportEventId;

  String get hashMessage => 'backend-track:$reportEventId';
}
```

Validate `RegExp(r'^[0-9]+$')` against the OpenXML lexical value. Rendering
updates only columns A and B. Reparse and assert column C remains a numeric cell
with its original lexical value.

- [ ] **Step 7: Run both workbook suites**

```bash
dart test test/xlsx/sensor_mapping_workbook_test.dart test/xlsx/backend_track_mapping_workbook_test.dart
```

Expected: all tests pass.

- [ ] **Step 8: Commit workbook-domain behavior**

```bash
git add lib/src/model/tracking_mapping.dart lib/src/xlsx/sensor_mapping_workbook.dart lib/src/xlsx/backend_track_mapping_workbook.dart lib/api_mapping_cli.dart test/xlsx/sensor_mapping_workbook_test.dart test/xlsx/backend_track_mapping_workbook_test.dart
git commit -m "feat: validate tracking workbook contracts"
```

---

### Task 5: Add Tracking Locks and Stable Planning

**Files:**
- Modify: `lib/src/model/tracking_mapping.dart`
- Create: `lib/src/config/tracking_lock_codec.dart`
- Create: `lib/src/mapping/tracking_lock_initializer.dart`
- Create: `lib/src/mapping/tracking_mapping_planner.dart`
- Modify: `lib/src/mapping/alias_generator.dart:1-39`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/config/tracking_lock_codec_test.dart`
- Create: `test/mapping/tracking_mapping_planner_test.dart`

**Interfaces:**
- Produces: `TrackingMappingEntry`, `SensorMappingLock`, `BackendTrackMappingLock`, and `TrackingMappingPlan`
- Produces: `SensorMappingLockCodec` and `BackendTrackMappingLockCodec`
- Produces: `TrackingLockInitializer.sensor({required String app, required String appVersion, required String namingSeed, required List<SensorTemplateRow> rows})`
- Produces: `TrackingLockInitializer.backendTrack({required String app, required String appVersion, required String namingSeed, required List<BackendTrackTemplateRow> rows})`
- Produces: `TrackingMappingPlanner.plan({required AppConfig config, required List<SensorTemplateRow> sensorRows, required List<BackendTrackTemplateRow> backendTrackRows, required SensorMappingLock sensorLock, required BackendTrackMappingLock backendTrackLock})`
- Produces: `AliasGenerator.generateWithPrefix({required String seed, required String identity, required String prefix, required Set<String> reserved})`

- [ ] **Step 1: Write failing lock round-trip tests**

Use this sensor lock shape:

```yaml
schemaVersion: 1
app: "sample"
seedFingerprint: "sha256:example"
mappings:
  - dataType: "事件属性"
    reportName: "app_id"
    localName: "s_example"
    introducedIn: "1.0.0"
    source: "imported"
    retained: true
```

Use this backend lock shape:

```yaml
schemaVersion: 1
app: "sample"
seedFingerprint: "sha256:example"
events:
  "9000000135":
    localName: "t_example"
    introducedIn: "1.0.0"
    source: "generated"
    retained: true
```

Assert deterministic encode order, round-trip equality, duplicate identity
rejection, duplicate local-name rejection, invalid source rejection, and
malformed event ID rejection.

- [ ] **Step 2: Run lock tests and verify RED**

```bash
dart test test/config/tracking_lock_codec_test.dart
```

Expected: the tracking lock types and codecs do not exist.

- [ ] **Step 3: Implement immutable locks and codecs**

Use the existing `MappingSource` enum for `imported` and `generated`. Copy all
maps into unmodifiable maps. Sensor encoding sorts by data-type enum order and
then report name; backend encoding sorts event IDs lexically. Validate:

- schema version 1;
- non-empty App and seed fingerprint;
- exact sensor data type labels;
- valid local Dart identifiers;
- unique identities and local names;
- `retained == true`.

Use these plan-facing value types:

```dart
final class TrackingMappingEntry {
  const TrackingMappingEntry({
    required this.localName,
    required this.introducedIn,
    required this.source,
    required this.retained,
  });

  final String localName;
  final String introducedIn;
  final MappingSource source;
  final bool retained;
}

final class ResolvedSensorMapping {
  const ResolvedSensorMapping({
    required this.row,
    required this.entry,
  });

  final SensorTemplateRow row;
  final TrackingMappingEntry entry;
}

final class ResolvedBackendTrackMapping {
  const ResolvedBackendTrackMapping({
    required this.row,
    required this.entry,
  });

  final BackendTrackTemplateRow row;
  final TrackingMappingEntry entry;
}

final class TrackingMappingPlan {
  TrackingMappingPlan({
    required this.sensorLock,
    required this.backendTrackLock,
    required List<ResolvedSensorMapping> sensorMappings,
    required List<ResolvedBackendTrackMapping> backendTrackMappings,
    required Set<SensorMappingIdentity> newSensorIdentities,
    required Set<String> newBackendTrackIds,
    required Set<SensorMappingIdentity> retainedSensorIdentities,
    required Set<String> retainedBackendTrackIds,
  })  : sensorMappings = List<ResolvedSensorMapping>.unmodifiable(sensorMappings),
        backendTrackMappings =
            List<ResolvedBackendTrackMapping>.unmodifiable(backendTrackMappings),
        newSensorIdentities =
            Set<SensorMappingIdentity>.unmodifiable(newSensorIdentities),
        newBackendTrackIds = Set<String>.unmodifiable(newBackendTrackIds),
        retainedSensorIdentities =
            Set<SensorMappingIdentity>.unmodifiable(retainedSensorIdentities),
        retainedBackendTrackIds =
            Set<String>.unmodifiable(retainedBackendTrackIds);

  final SensorMappingLock sensorLock;
  final BackendTrackMappingLock backendTrackLock;
  final List<ResolvedSensorMapping> sensorMappings;
  final List<ResolvedBackendTrackMapping> backendTrackMappings;
  final Set<SensorMappingIdentity> newSensorIdentities;
  final Set<String> newBackendTrackIds;
  final Set<SensorMappingIdentity> retainedSensorIdentities;
  final Set<String> retainedBackendTrackIds;
}
```

- [ ] **Step 4: Write failing initialization and planning tests**

Cover:

1. initialization imports only non-empty template local names;
2. event-property `app_id` and user-property `app_id` get different new names;
3. repeated planning with the same seed and lock is stable;
4. sensor names use `sensorMapping.localNamePrefix`;
5. backend names use `backendTrackMapping.localNamePrefix`;
6. changing prefixes retains locked names and affects only a new row;
7. seed fingerprint mismatch fails;
8. lock App mismatch fails;
9. a locked identity missing from the template fails;
10. a template imported name that disagrees with its lock fails;
11. a non-empty imported template App key that differs from config fails.

Use literal expected identities and assert behavior, not source text.

- [ ] **Step 5: Extend the alias generator without changing API aliases**

Implement:

```dart
String generateWithPrefix({
  required String seed,
  required String identity,
  required String prefix,
  required Set<String> reserved,
}) {
  final digest = Hmac(sha256, utf8.encode(seed)).convert(utf8.encode(identity));
  final encodedDigest = base32Encode(digest.bytes);
  for (var length = 12; length <= encodedDigest.length; length += 2) {
    final candidate = '$prefix${encodedDigest.substring(0, length)}';
    if (!reserved.contains(candidate)) {
      return candidate;
    }
  }
  throw StateError('No available alias remains for identity "$identity".');
}
```

Keep `generate({standardName})` as a delegating compatibility API with
`prefix: 'p_'` and `identity: standardName`; all existing API alias golden
tests must remain unchanged.

- [ ] **Step 6: Implement import-only initialization**

`TrackingLockInitializer` creates empty-or-imported locks. It does not generate
names for blank rows during `init`. Every imported local name records:

```dart
TrackingMappingEntry(
  localName: importedName,
  introducedIn: appVersion,
  source: MappingSource.imported,
  retained: true,
);
```

- [ ] **Step 7: Implement append-only planning**

`TrackingMappingPlanner.plan` consumes the full `AppConfig`, parsed workbook
rows, and both locks. It:

- validates App and seed fingerprints;
- validates configured App key and imported App keys;
- requires every locked identity to remain in its template;
- requires imported template local names to equal their lock entries;
- reserves every locked local name;
- generates missing names with the namespaced `hashMessage`;
- returns resolved rows in template order;
- records new and retained identities for reporting.

Use `app.app_key.empty`, `tracking.app_key.mismatch`,
`tracking_lock.app.mismatch`, `tracking_lock.seed.changed`,
`tracking_history.missing`, and `tracking_history.mutation`.

- [ ] **Step 8: Run planner and existing alias tests**

```bash
dart test test/config/tracking_lock_codec_test.dart test/mapping/tracking_mapping_planner_test.dart test/mapping/alias_generator_test.dart test/mapping/mapping_planner_test.dart
```

Expected: all tests pass and existing API aliases remain byte-for-byte stable.

- [ ] **Step 9: Commit tracking state management**

```bash
git add lib/src/model/tracking_mapping.dart lib/src/config/tracking_lock_codec.dart lib/src/mapping/tracking_lock_initializer.dart lib/src/mapping/tracking_mapping_planner.dart lib/src/mapping/alias_generator.dart lib/api_mapping_cli.dart test/config/tracking_lock_codec_test.dart test/mapping/tracking_mapping_planner_test.dart test/mapping/alias_generator_test.dart
git commit -m "feat: plan append-only tracking mappings"
```

---

### Task 6: Generate Tracking Dart Constants and Review Documents

**Files:**
- Create: `lib/src/generation/tracking_dart_generator.dart`
- Create: `lib/src/generation/tracking_markdown_generator.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/generation/tracking_dart_generator_test.dart`
- Create: `test/generation/tracking_markdown_generator_test.dart`
- Create: `test/goldens/sensor_mapping.g.dart`
- Create: `test/goldens/backend_track_mapping.g.dart`
- Create: `test/goldens/generated_sensor_docs.md`
- Create: `test/goldens/generated_backend_track_docs.md`

**Interfaces:**
- Produces: `TrackingDartGenerator.generateSensor(TrackingMappingPlan plan, SensorMappingConfig config)`
- Produces: `TrackingDartGenerator.generateBackendTrack(TrackingMappingPlan plan, BackendTrackMappingConfig config)`
- Produces: `TrackingMarkdownGenerator.generateSensor(TrackingMappingPlan plan)`
- Produces: `TrackingMarkdownGenerator.generateBackendTrack(TrackingMappingPlan plan)`

- [ ] **Step 1: Write failing Dart golden tests**

Build a literal plan containing:

- one sensor event;
- event-property `app_id`;
- user-property `app_id`;
- one backend event ID.

Assert exact golden output with:

```dart
abstract final class SampleSensorEvents {
  /// 数据类型：元事件。
  /// 神策上报命名：Attribution。
  static const String s_event = 's_event';
}
```

Also assert the configured event-property, user-property, and backend class
names, correct template ordering, generated ownership marker, Dart string
escaping, and documentation escaping of newlines and `*/`.

- [ ] **Step 2: Run Dart generator tests and verify RED**

```bash
dart test test/generation/tracking_dart_generator_test.dart
```

Expected: compilation fails because `TrackingDartGenerator` does not exist.

- [ ] **Step 3: Implement the Dart generator**

Generate:

```text
// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated by api_mapping_cli.
```

Group resolved sensor rows by `SensorDataType` while retaining template order.
Emit empty configured classes when a group has no rows, so the configured API
shape is stable. Use the local name as both identifier and escaped string
literal. Reported values are emitted only in `///` comments.

- [ ] **Step 4: Write failing Markdown golden tests**

The sensor document must contain columns:

```text
数据类型 | 上报命名 | 本地命名 | 来源 | 引入版本
```

The backend document must contain:

```text
上报事件 ID | 本地命名 | 来源 | 引入版本
```

Assert exact golden output and Markdown escaping for pipe, backslash, and
newline characters.

- [ ] **Step 5: Implement review-document generation**

Use one row per active template identity in template order, followed by a
retained-history section. Do not emit runtime code or reverse-map snippets.

- [ ] **Step 6: Run generation suites and Dart formatting**

```bash
dart test test/generation/tracking_dart_generator_test.dart test/generation/tracking_markdown_generator_test.dart
dart format --output=none --set-exit-if-changed lib test
```

Expected: tests pass and formatter exits 0.

- [ ] **Step 7: Commit generated APIs and docs**

```bash
git add lib/src/generation/tracking_dart_generator.dart lib/src/generation/tracking_markdown_generator.dart lib/api_mapping_cli.dart test/generation/tracking_dart_generator_test.dart test/generation/tracking_markdown_generator_test.dart test/goldens/sensor_mapping.g.dart test/goldens/backend_track_mapping.g.dart test/goldens/generated_sensor_docs.md test/goldens/generated_backend_track_docs.md
git commit -m "feat: generate tracking constants and docs"
```

---

### Task 7: Extend Initialization and CLI Template Import

**Files:**
- Modify: `lib/src/workflow/init_workflow.dart:1-131`
- Modify: `lib/src/cli/cli_runner.dart:1-298`
- Modify: `lib/api_mapping_cli.dart`
- Modify: `test/workflow/init_workflow_test.dart:1-81`
- Modify: `test/cli/cli_runner_test.dart:1-285`

**Interfaces:**
- Extends: `InitRequest` with both template byte lists and both tracking configs
- Extends: `InitArtifacts` with `sensorLock` and `backendTrackLock`
- Adds CLI options: `--sensor-template` and `--backend-track-template`
- Adds injectable resolvers: `DefaultSensorTemplatePathResolver` and `DefaultBackendTrackTemplatePathResolver`

- [ ] **Step 1: Write failing initialization tests**

Construct `InitRequest` with the bundled workbook bytes and assert:

```dart
expect(artifacts.config.schemaVersion, 1);
expect(artifacts.config.appKey, isEmpty);
expect(artifacts.sensorLock.mappings, isEmpty);
expect(artifacts.backendTrackLock.events, isEmpty);
expect(artifacts.reportMarkdown, contains('Sensors Analytics'));
expect(artifacts.reportMarkdown, contains('Backend tracking'));
```

Create populated copies through the workbook renderers, pass them to `init`,
and assert all imported local names are in their locks with
`MappingSource.imported`. Assert inconsistent imported App keys fail before an
artifact is returned, including a sensor template and backend template that
each contain one valid but different App key.

- [ ] **Step 2: Run workflow tests and verify RED**

```bash
dart test test/workflow/init_workflow_test.dart
```

Expected: `InitRequest` has no XLSX or tracking configuration fields.

- [ ] **Step 3: Implement unified initialization planning**

Add required request fields:

```dart
final List<int> sensorTemplateBytes;
final List<int> backendTrackTemplateBytes;
final SensorMappingConfig sensorMapping;
final BackendTrackMappingConfig backendTrackMapping;
```

Parse both workbooks, initialize both tracking locks, create schema-1
`AppConfig(appKey: '')`, and add imported counts and detected App-key guidance
to `init_report.md`.

- [ ] **Step 4: Write failing CLI default-template tests**

Inject temporary files through the two new resolver callbacks. Run `init`
without custom XLSX arguments and assert:

- copied template bytes equal resolver source bytes;
- both lock files exist;
- `app_contract.yaml` contains the default prefixes, paths, class names, and
  Chinese comments;
- default class names are derived from `--class-prefix AiListen`;
- no generated full XLSX or Dart file exists before `sync`.

- [ ] **Step 5: Write failing CLI custom-template tests**

Run:

```bash
dart run api_mapping_cli init \
  --app sample \
  --version 1.0.0 \
  --dart-output lib/generated/api.g.dart \
  --class-prefix Sample \
  --class-suffix Parameters \
  --mapped-name-member apiName \
  --sensor-template custom_sensor.xlsx \
  --backend-track-template custom_backend.xlsx
```

Assert exact custom bytes are copied and imported names appear in the locks.
Assert each relative path is resolved against the project root.

- [ ] **Step 6: Implement CLI options and bundled resolvers**

Add parser options:

```dart
..addOption('sensor-template')
..addOption('backend-track-template')
```

Use default tracking configuration:

```dart
SensorMappingConfig(
  localNamePrefix: 's_',
  dartOutput: 'lib/api_mapping/generated/sensor_mapping.g.dart',
  eventClassName: '${generation.classPrefix}SensorEvents',
  eventPropertyClassName: '${generation.classPrefix}SensorEventProperties',
  userPropertyClassName: '${generation.classPrefix}SensorUserProperties',
)
```

and:

```dart
BackendTrackMappingConfig(
  localNamePrefix: 't_',
  dartOutput: 'lib/api_mapping/generated/backend_track_mapping.g.dart',
  eventClassName: '${generation.classPrefix}BackendTrackEvents',
)
```

Resolve bundled files from the package root with the same
`Isolate.resolvePackageUri` boundary used for `legacy_mapping.csv`.

- [ ] **Step 7: Write one text/binary initialization bundle**

The bundle contains:

```text
tool/api_mapping/app_contract.yaml
tool/api_mapping/parameter_alias.lock.yaml
tool/api_mapping/sensor_mapping.lock.yaml
tool/api_mapping/backend_track_mapping.lock.yaml
tool/api_mapping/parameter_template.csv
tool/api_mapping/sensor_mapping_template.xlsx
tool/api_mapping/backend_track_mapping_template.xlsx
tool/api_mapping/init_report.md
```

The two XLSX paths go in `binaryFiles`; all other paths go in `textFiles`.

- [ ] **Step 8: Run CLI and initialization suites**

```bash
dart test test/workflow/init_workflow_test.dart test/cli/cli_runner_test.dart
```

Expected: all tests pass, including required existing API generation options.

- [ ] **Step 9: Commit initialization support**

```bash
git add lib/src/workflow/init_workflow.dart lib/src/cli/cli_runner.dart lib/api_mapping_cli.dart test/workflow/init_workflow_test.dart test/cli/cli_runner_test.dart
git commit -m "feat: initialize tracking mapping templates"
```

---

### Task 8: Integrate Unified Sync, Historical Validation, Cleanup, and Check

**Files:**
- Modify: `lib/src/workflow/sync_workflow.dart:1-362`
- Modify: `lib/src/workflow/check_workflow.dart:1-149`
- Modify: `test/workflow/sync_workflow_test.dart:1-500`
- Modify: `test/workflow/check_workflow_test.dart:1-270`
- Create: `test/support/tracking_fixture.dart`

**Interfaces:**
- Extends: `SyncResult` with `MappingPlan apiPlan` and `TrackingMappingPlan trackingPlan`
- Keeps: `SyncWorkflow.build(SyncRequest) -> Future<SyncResult>`
- Keeps: `SyncWorkflow.sync(SyncRequest) -> Future<SyncResult>`
- Keeps: `CheckWorkflow.run(CheckRequest) -> Future<CheckResult>`

- [ ] **Step 1: Extract a complete reusable consumer fixture**

Create `test/support/tracking_fixture.dart` with:

```dart
Future<void> writeTrackingConsumerProject(
  Directory project, {
  String app = 'sample',
  String appKey = 'sample-app-key',
  String seed = 'fixed-seed',
  String apiDartOutput = 'lib/generated/sample_api.g.dart',
  String sensorDartOutput = 'lib/generated/sample_sensor.g.dart',
  String backendDartOutput = 'lib/generated/sample_backend.g.dart',
});
```

It writes schema-1 config, API lock/template/contract, empty sensor/backend
locks, and copies the two bundled XLSX templates. Update the existing workflow
tests to use this helper before adding new expectations.

- [ ] **Step 2: Write a failing complete-bundle test**

Assert `build` returns these text paths:

```text
tool/api_mapping/parameter_alias.lock.yaml
tool/api_mapping/sensor_mapping.lock.yaml
tool/api_mapping/backend_track_mapping.lock.yaml
tool/api_mapping/generated_docs.md
tool/api_mapping/generated_sensor_docs.md
tool/api_mapping/generated_backend_track_docs.md
tool/api_mapping/full_parameter_mapping.csv
tool/api_mapping/change_report.md
tool/api_mapping/generated_output.lock.yaml
<configured API Dart output>
<configured sensor Dart output>
<configured backend Dart output>
```

Assert these binary paths:

```text
tool/api_mapping/full_sensor_mapping.xlsx
tool/api_mapping/full_backend_track_mapping.xlsx
```

Build twice and compare `bundle.files` for byte equality. Confirm project files
remain unchanged after `build`.

- [ ] **Step 3: Run sync tests and verify RED**

```bash
dart test test/workflow/sync_workflow_test.dart
```

Expected: only API artifacts are currently produced.

- [ ] **Step 4: Implement tracking build composition**

Inside `SyncWorkflow.build`:

1. parse schema-1 config;
2. validate all three configured output destinations;
3. parse API, sensor, and backend locks;
4. parse both project XLSX templates;
5. create API and tracking plans;
6. render both fixed XLSX outputs;
7. generate both tracking Dart files and Markdown files;
8. encode the three-output lock;
9. extend the change report with new/retained tracking sections;
10. return one `ArtifactBundle`.

Do not call the writer from `build`.

- [ ] **Step 5: Write and pass App-key and history tests**

Add tests that assert:

- empty config App key fails with `app.app_key.empty` and zero writer calls;
- imported template App-key mismatch fails with zero writer calls;
- deleting a locked sensor row from the template fails;
- changing a lock local name after a successful sync is rejected by comparing
  the previous full XLSX snapshot;
- changing a backend lock local name is rejected the same way;
- changing a prefix retains prior lock names and generates only new identities.

Extend `_validateHistoricalMappings` to parse existing full sensor/backend
workbooks when present and require every non-empty local name to match the
planned lock.

- [ ] **Step 6: Write failing three-path cleanup tests**

After a successful sync, change sensor and backend Dart paths. Assert:

- old managed files are deleted;
- new files exist;
- API output is untouched;
- output lock contains all three new paths.

Write an unmarked business file into a previous tracked sensor path and assert
`generated_output_lock.target.unmanaged` with no file changes.

- [ ] **Step 7: Generalize safe generated-output cleanup**

Resolve previous output paths as a keyed map:

```dart
<String, String>{
  'api': lock.apiDartOutput,
  'sensor': lock.sensorDartOutput,
  'backendTrack': lock.backendTrackDartOutput,
}
```

For each changed path, require the two-line generator marker before adding it
to `deletePaths`. Validate every previous and new path before staging. Do not
retain the unreleased single-`dartOutput` lock migration branch.

- [ ] **Step 8: Write failing XLSX drift tests**

After sync:

- change one local-name cell in full sensor XLSX;
- delete full backend XLSX;
- change the sensor Dart output path without sync.

Assert `check` reports respectively `changed`, `missing`, and the previous
tracked Dart path as `unexpected`. Assert `check` does not modify bytes or
modification times for any text or binary output.

- [ ] **Step 9: Make `check` cover the complete bundle**

Because Task 1 moved comparison to `bundle.files`, no file-type branch is
needed. Update expected path lists and verify `deletePaths` handles all stale
tracked Dart outputs.

- [ ] **Step 10: Run workflow, atomicity, and output-lock suites**

```bash
dart test test/workflow/sync_workflow_test.dart test/workflow/check_workflow_test.dart test/io/atomic_file_set_writer_test.dart test/config/generated_output_lock_codec_test.dart
```

Expected: all tests pass with byte-identical repeated builds.

- [ ] **Step 11: Commit unified synchronization**

```bash
git add lib/src/workflow/sync_workflow.dart lib/src/workflow/check_workflow.dart test/support/tracking_fixture.dart test/workflow/sync_workflow_test.dart test/workflow/check_workflow_test.dart
git commit -m "feat: synchronize all mapping domains atomically"
```

---

### Task 9: Complete Lifecycle Fixtures, Documentation, and Verification

**Files:**
- Modify: `test/integration/lifecycle_test.dart:1-376`
- Modify: `test/fixtures/consumer_app_a/tool/api_mapping/app_contract.yaml`
- Modify: `test/fixtures/consumer_app_a/tool/api_mapping/change_report.md`
- Modify: `test/fixtures/consumer_app_a/tool/api_mapping/generated_output.lock.yaml`
- Modify: `test/fixtures/consumer_app_a/tool/api_mapping/init_report.md`
- Modify: `test/fixtures/consumer_app_a/lib/generated/api_parameters.g.dart`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/sensor_mapping_template.xlsx`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/backend_track_mapping_template.xlsx`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/sensor_mapping.lock.yaml`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/backend_track_mapping.lock.yaml`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/full_sensor_mapping.xlsx`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/full_backend_track_mapping.xlsx`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/generated_sensor_docs.md`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/generated_backend_track_docs.md`
- Create: `test/fixtures/consumer_app_a/lib/generated/sensor_mapping.g.dart`
- Create: `test/fixtures/consumer_app_a/lib/generated/backend_track_mapping.g.dart`
- Modify: `test/fixtures/consumer_app_b/tool/api_mapping/app_contract.yaml`
- Modify: `test/fixtures/consumer_app_b/tool/api_mapping/change_report.md`
- Modify: `test/fixtures/consumer_app_b/tool/api_mapping/generated_output.lock.yaml`
- Modify: `test/fixtures/consumer_app_b/tool/api_mapping/init_report.md`
- Modify: `test/fixtures/consumer_app_b/lib/generated/api_parameters.g.dart`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/sensor_mapping_template.xlsx`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/backend_track_mapping_template.xlsx`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/sensor_mapping.lock.yaml`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/backend_track_mapping.lock.yaml`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/full_sensor_mapping.xlsx`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/full_backend_track_mapping.xlsx`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/generated_sensor_docs.md`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/generated_backend_track_docs.md`
- Create: `test/fixtures/consumer_app_b/lib/generated/sensor_mapping.g.dart`
- Create: `test/fixtures/consumer_app_b/lib/generated/backend_track_mapping.g.dart`
- Modify: `README.md:1-165`
- Modify: `CHANGELOG.md:1-18`

**Interfaces:**
- Verifies the public CLI and generated file contract end to end
- Documents the final schema-version-1 workflow

- [ ] **Step 1: Write a failing three-domain lifecycle test**

The lifecycle must:

1. initialize App A and App B from the bundled blank templates;
2. fill different App keys and retain different generated seeds;
3. configure one API endpoint;
4. run `sync`;
5. run `check` and assert clean;
6. assert both Apps have 109 sensor mappings and 4 backend mappings;
7. assert equal sensor identities have different local names across Apps;
8. assert event-property and user-property `app_id` differ within one App;
9. add one new sensor row and one new backend row to both project templates;
10. update `appVersion`;
11. run `sync` again;
12. assert every old mapping is unchanged and only the new rows are appended to
    the locks;
13. assert both generated XLSX files contain one consistent App key per App.

- [ ] **Step 2: Run lifecycle test and verify RED**

```bash
dart test test/integration/lifecycle_test.dart
```

Expected: current fixtures and lifecycle only cover API parameter mapping.

- [ ] **Step 3: Update consumer fixtures and all schema literals**

Convert every fixture and test literal to the confirmed schema-1 shape. Add:

```text
sensor_mapping_template.xlsx
backend_track_mapping_template.xlsx
sensor_mapping.lock.yaml
backend_track_mapping.lock.yaml
full_sensor_mapping.xlsx
full_backend_track_mapping.xlsx
generated_sensor_docs.md
generated_backend_track_docs.md
configured sensor Dart file
configured backend Dart file
```

Update `generated_output.lock.yaml` to the three-path mapping. Generate fixture
outputs through `SyncWorkflow`; do not hand-edit binary XLSX outputs.

- [ ] **Step 4: Run the full test suite once and fix only test-contract drift**

```bash
dart test
```

Expected before fixture updates are complete: failures identify remaining
schema-2 or single-output expectations. Update those exact tests/goldens, then
rerun until all tests pass.

- [ ] **Step 5: Rewrite README workflow and examples**

Document:

- both optional XLSX import arguments;
- the commented schema-1 YAML;
- the mandatory manual App-key edit;
- independent prefixes;
- configurable Dart paths and four class names;
- fixed populated XLSX paths;
- generated lock/docs/output files;
- constant usage examples for sensor event, event property, user property, and
  backend tracking event;
- append-only template updates;
- backend import steps;
- `sync` and read-only `check`;
- common App-key, header, output-path, and history failures.

- [ ] **Step 6: Update the changelog**

Replace the unreleased schema-2 wording with:

- consolidated pre-adoption schema version 1;
- Sensors Analytics and backend tracking XLSX mapping;
- configurable tracking Dart constants;
- append-only tracking locks;
- deterministic binary output and unified drift checking.

- [ ] **Step 7: Run the fresh completion gate**

Run:

```bash
dart format --output=none --set-exit-if-changed bin lib test
dart analyze
dart test
git diff --check
git status --short
```

Expected:

- formatter exits 0;
- analyzer reports `No issues found!`;
- the full test suite reports zero failures;
- diff check prints nothing;
- status lists only intended implementation, template, fixture, documentation,
  and generated changes.

- [ ] **Step 8: Generate and visually verify real XLSX outputs**

Create a temporary consumer project through the real CLI, fill its App key, run
`sync`, then inspect:

```text
tool/api_mapping/full_sensor_mapping.xlsx
tool/api_mapping/full_backend_track_mapping.xlsx
```

Using the workspace-provided spreadsheet runtime:

- inspect all populated rows and the exact target columns;
- scan formulas for `#REF!`, `#DIV/0!`, `#VALUE!`, `#NAME?`, and `#N/A`;
- render every worksheet;
- visually confirm headers, dropdown indicators, widths, reported names, and
  backend event IDs match the source templates;
- confirm no values are clipped and all App-key/local-name cells are populated.

Fix any discovered workbook defect with a failing Dart test before changing
production code, then repeat the full completion gate.

- [ ] **Step 9: Commit lifecycle and documentation**

```bash
git add test README.md CHANGELOG.md
git commit -m "docs: complete tracking mapping workflow"
```

- [ ] **Step 10: Verify the committed tree**

Run:

```bash
dart format --output=none --set-exit-if-changed bin lib test
dart analyze
dart test
git status --short
git log -9 --oneline
```

Expected: all commands succeed, the worktree is clean, and the nine feature
commits are visible in task order.
