# Sensor and Backend Tracking Mapping Design

## Status

- Date: 2026-07-30
- Status: Approved in conversation
- Target: Consolidated schema version 1 before the first consumer App adopts the tool

## Goal

Extend `api_mapping_cli` so one `init` / `sync` / `check` workflow manages
three App-specific mapping domains:

1. backend API endpoint parameters;
2. Sensors Analytics events and properties;
3. backend tracking event IDs.

The new tracking domains must generate stable local names, populated Excel
workbooks for backend import, configurable Dart constant files, review
documentation, append-only locks, and drift checks.

## Confirmed Product Decisions

1. Sensors Analytics and backend tracking mapping are enabled together.
2. One project-level `appKey` is shared by both generated Excel workbooks.
3. `init` writes an empty `appKey`; the developer fills it in manually before
   the first `sync`.
4. Sensors Analytics identity is the exact pair `data type + reported name`.
   The same reported name in two data types receives two different local names.
5. Sensors Analytics and backend tracking use independently configured local
   name prefixes.
6. The generated Dart file path and every generated tracking constant class
   name are configurable.
7. Sensors Analytics generates three constant classes: events, event
   properties, and user properties.
8. Backend tracking generates one event constant class.
9. The populated Excel output paths are fixed.
10. Existing populated Excel workbooks can be imported during initialization.
11. The final pre-adoption configuration uses `schemaVersion: 1`. The current,
    unreleased schema version 2 shape is not retained as a compatibility mode.
12. Generated YAML includes Chinese comments explaining the purpose and
    constraints of each new field.

## User Workflow

### Initialization

The existing command remains the entry point:

```bash
dart run api_mapping_cli init \
  --app ai_listen \
  --version 1.0.0 \
  --dart-output lib/api_mapping/generated/endpoint_parameters.g.dart \
  --class-prefix AiListen \
  --class-suffix Parameters \
  --mapped-name-member mappedName
```

Two optional arguments import existing populated workbooks:

```bash
--sensor-template existing_sensor_mapping.xlsx
--backend-track-template existing_backend_track_mapping.xlsx
```

When omitted, the command uses the bundled standard blank workbooks. The two
options are independent only as import sources; both tracking mapping domains
are always configured and generated together.

`init` copies the selected templates into the consumer project:

```text
tool/api_mapping/sensor_mapping_template.xlsx
tool/api_mapping/backend_track_mapping_template.xlsx
```

It imports every existing local name into the appropriate lock. It writes an
empty project-level `appKey` even if an imported workbook contains an App key,
because the developer must make the configuration choice explicitly. A
non-empty imported App key is retained in the copied template and later
validated against the configured value.

### Configuration

`init` writes a commented configuration with this logical shape:

```yaml
schemaVersion: 1
app: "ai_listen"
appVersion: "1.0.0"

# 同一项目的应用 appKey；神策和后台埋点共用。
# init 后必须由开发者填写，不能为空。
appKey: ""

namingSeed: "..."
template: "tool/api_mapping/parameter_template.csv"

generation:
  dartOutput: "lib/api_mapping/generated/endpoint_parameters.g.dart"
  classPrefix: "AiListen"
  classSuffix: "Parameters"
  mappedNameMember: "mappedName"

sensorMapping:
  # 自动生成的神策本地命名前缀，必须能组成合法 Dart 标识符。
  localNamePrefix: "s_"
  # 神策常量类的生成文件位置。
  dartOutput: "lib/api_mapping/generated/sensor_mapping.g.dart"
  # 元事件、事件属性和用户属性对应的常量类名。
  eventClassName: "AiListenSensorEvents"
  eventPropertyClassName: "AiListenSensorEventProperties"
  userPropertyClassName: "AiListenSensorUserProperties"

backendTrackMapping:
  # 自动生成的后台埋点本地命名前缀。
  localNamePrefix: "t_"
  # 后台埋点常量类的生成文件位置。
  dartOutput: "lib/api_mapping/generated/backend_track_mapping.g.dart"
  # 后台埋点事件常量类名。
  eventClassName: "AiListenBackendTrackEvents"

endpoints: []
legacySharedAliases: {}
```

The default tracking class names are derived from the existing
`--class-prefix`. The developer can edit every new prefix, output path, and
class name after initialization.

### Synchronization and Checking

The commands remain:

```bash
dart run api_mapping_cli sync
dart run api_mapping_cli check
```

`sync` treats API, Sensors Analytics, and backend tracking output as one
transaction. It parses, plans, validates, and generates all artifacts in
memory before replacing any project file. A failure in any domain leaves all
project files unchanged.

`check` is read-only. It rebuilds every expected artifact and reports missing,
changed, or unexpected tracked outputs across all three domains.

## Input Workbook Contracts

### Sensors Analytics

The parser selects the only worksheet whose first row contains all of these
exact headers. Zero matching worksheets or more than one matching worksheet is
an error:

```text
应用appkey
数据类型
本地命名
上报命名
```

The supported data types are exactly:

```text
元事件
事件属性
用户属性
```

Each data row must have a non-empty supported data type and a non-empty
reported name. The identity key is the exact, case-sensitive pair:

```text
<数据类型> + <上报命名>
```

For example, these are distinct:

```text
事件属性 + app_id
用户属性 + app_id
```

### Backend Tracking

The parser selects the only worksheet whose first row contains all of these
exact headers. Zero matching worksheets or more than one matching worksheet is
an error:

```text
应用appkey
事件id-本地命名
事件id-上报命名
```

Each reported event ID must be a non-empty integer digit sequence. The parser
uses the original OpenXML cell representation so a valid large integer is not
first converted through a floating-point value. Fractional values, negative
values, exponent notation, and duplicate IDs are rejected.

### Shared App Key Rules

Blank App key cells are allowed in blank templates. If an imported workbook
contains non-empty App key cells, all non-empty values within that workbook
must be identical.

Before `sync` or `check` can build tracking output:

- configuration `appKey` must be non-empty;
- a non-empty App key retained in either imported template must equal the
  configured value;
- both generated workbooks receive the same configured `appKey` in every data
  row.

## Stable Local Name Generation

The existing App `namingSeed` remains the only secret input to deterministic
name generation. Each domain uses a namespaced identity message.

Sensors Analytics messages:

```text
sensor:元事件:Attribution
sensor:事件属性:app_id
sensor:用户属性:app_id
```

Backend tracking messages:

```text
backend-track:9000000135
```

The candidate local name is:

```text
<configured prefix> +
lowerBase32(HMAC-SHA256(namingSeed, namespaced identity))[0:12]
```

If the candidate collides with another local name in the same mapping domain,
the generator extends the digest by two characters until the name is unique.
If no candidate remains, synchronization fails.

Sensors Analytics local names are unique across all three Sensors Analytics
data types. Backend tracking local names are unique across all backend event
IDs. Cross-domain equality does not affect backend semantics, but the
namespaced message ensures independently generated suffixes.

The complete generated local name must be a legal, non-keyword Dart
identifier. The configured prefix must be non-empty and must allow every
generated name to satisfy that requirement.

## Append-Only Locks

Two generated locks are committed with the consumer project:

```text
tool/api_mapping/sensor_mapping.lock.yaml
tool/api_mapping/backend_track_mapping.lock.yaml
```

Each lock records:

- schema version;
- App identity;
- naming seed fingerprint;
- exact mapping identity fields;
- local name;
- introduction version;
- source (`imported` or `generated`);
- retained status.

Normal `sync` is append-only:

- an existing local name never changes when the prefix or algorithm changes;
- an existing local name cannot be assigned to a second identity;
- an identity cannot be removed from the project template;
- a newly added template row receives a new generated lock entry;
- imported local names with leading or trailing whitespace are rejected;
  every accepted imported value is preserved byte-for-byte;
- duplicate imported local names are rejected.

The project template remains the complete row inventory. If a locked identity
is missing from the template, generation fails instead of silently dropping or
reconstructing the row.

## Generated Excel Workbooks

The fixed outputs are:

```text
tool/api_mapping/full_sensor_mapping.xlsx
tool/api_mapping/full_backend_track_mapping.xlsx
```

Generation uses the project template as the physical workbook base.

For Sensors Analytics it replaces only:

- `应用appkey`;
- `本地命名`.

For backend tracking it replaces only:

- `应用appkey`;
- `事件id-本地命名`.

The generator edits the XLSX ZIP/OpenXML package directly. It does not rebuild
the workbook through CSV. Untargeted worksheet values, cell types, styles,
data validation, table definitions, column widths, relationships, and other
package parts remain unchanged.

Updated string cells use a valid OpenXML string representation while retaining
the existing cell style reference. ZIP entries are emitted in a deterministic
order with deterministic metadata, so equal inputs generate equal workbook
bytes and `check` can perform a reliable content comparison.

The backend reported event ID cell is never rewritten. Its original type and
lexical representation remain intact.

## Generated Dart API

The Sensors Analytics file contains three configured classes:

```dart
// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated by api_mapping_cli.

/// 神策元事件本地映射。
abstract final class AiListenSensorEvents {
  /// 数据类型：元事件。
  /// 神策上报命名：Attribution。
  static const String s_ab12cd34ef56 = 's_ab12cd34ef56';
}

/// 神策事件属性本地映射。
abstract final class AiListenSensorEventProperties {
  /// 数据类型：事件属性。
  /// 神策上报命名：app_id。
  static const String s_gh78ij90kl12 = 's_gh78ij90kl12';
}

/// 神策用户属性本地映射。
abstract final class AiListenSensorUserProperties {
  /// 数据类型：用户属性。
  /// 神策上报命名：app_id。
  static const String s_mn34op56qr78 = 's_mn34op56qr78';
}
```

The backend tracking file contains one configured class:

```dart
// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated by api_mapping_cli.

/// 后台埋点事件本地映射。
abstract final class AiListenBackendTrackEvents {
  /// 后台上报事件 ID：9000000135。
  static const String t_st90uv12wx34 = 't_st90uv12wx34';
}
```

Rules:

- the member name and string value are both the local mapping name;
- reported names and event IDs occur only in documentation comments and build
  artifacts, not in runtime reverse maps;
- member order follows template row order;
- configured class names are legal, non-keyword Dart identifiers;
- the three Sensors Analytics class names are unique;
- all four configured tracking class names are unique;
- all three generated Dart paths are distinct, relative project paths ending
  in `.dart`, and cannot escape through lexical traversal or symbolic links.

## Documentation and Change Reporting

The workflow generates:

```text
tool/api_mapping/generated_sensor_docs.md
tool/api_mapping/generated_backend_track_docs.md
```

Each document shows the exact identity, generated local name, source, and
introduction version without creating a runtime lookup.

The existing `tool/api_mapping/change_report.md` gains:

- newly generated Sensors Analytics mappings;
- newly generated backend tracking mappings;
- retained tracking mapping counts;
- compatibility or identifier warnings;
- the complete generated path list.

## Dynamic Output Tracking and Cleanup

The generated output lock is consolidated as:

```yaml
schemaVersion: 1
outputs:
  api: "lib/api_mapping/generated/endpoint_parameters.g.dart"
  sensor: "lib/api_mapping/generated/sensor_mapping.g.dart"
  backendTrack: "lib/api_mapping/generated/backend_track_mapping.g.dart"
```

When a configured Dart output path changes:

1. build and validate all replacement artifacts;
2. resolve the previous path from the output lock;
3. validate that the old file contains the `api_mapping_cli` ownership marker;
4. atomically write all new artifacts and delete the old tracked file;
5. restore every prior file if any replacement or deletion fails.

The tool does not scan for or delete arbitrary Dart files.

## Components and Boundaries

The implementation keeps domain behavior in focused units:

- `SensorMappingWorkbook`: parse the Sensors Analytics template and update
  target cells without altering unrelated OpenXML content.
- `BackendTrackMappingWorkbook`: parse backend IDs losslessly and update target
  cells.
- `TrackingMappingPlanner`: merge workbook rows, imported history, locks, and
  new deterministic names.
- tracking lock codecs: validate and deterministically encode append-only state.
- `TrackingDartGenerator`: generate the four configured constant classes.
- `TrackingMarkdownGenerator`: generate the two review documents.
- `SyncWorkflow`: coordinate API and tracking planning and produce one atomic
  artifact bundle.
- `CheckWorkflow`: rebuild the complete bundle without writes and compare
  expected bytes and tracked deletions.

The workbook adapters expose row-level value objects to the planner. The
planner and Dart/Markdown generators do not depend on ZIP or XML details.

## Validation and Failure Behavior

All validation failures use stable `ToolFailure` codes. Required failure
families include:

- unsupported configuration schema;
- missing or empty tracking configuration fields;
- invalid or conflicting prefixes, class names, member names, and output paths;
- missing, duplicate, or renamed workbook headers;
- unknown Sensors Analytics data types;
- blank or duplicate Sensors Analytics identities;
- blank, malformed, or duplicate backend event IDs;
- inconsistent imported App keys;
- empty or mismatched configured App key;
- missing or mutated locked mappings;
- duplicate imported or planned local names;
- changed naming seed fingerprint;
- corrupt XLSX ZIP data;
- missing workbook, worksheet, relationship, or cell structures needed for a
  safe update;
- refusal to delete an unowned previous Dart output.

`init`, `sync`, and `check` do not leave partial output after validation,
generation, staging, replacement, or deletion failures. Ordinary CLI output
shows the stable failure code and details without an unexpected stack trace.
`--verbose` retains stack traces for unexpected internal failures.

## Testing Strategy

Implementation follows red-green-refactor TDD. Coverage includes:

### Configuration and CLI

- consolidated schema version 1 parse and deterministic commented encoding;
- default tracking class names derived from `--class-prefix`;
- optional existing workbook arguments;
- empty initial App key and explicit first-sync failure;
- invalid and colliding Dart configuration fields;
- usage and stable error output.

### Workbook Parsing and Rendering

- exact required headers with harmless extra blank formatted columns;
- all three Sensors Analytics data types;
- rejection of unknown types and duplicate identities;
- numeric and text backend event ID cells;
- lossless preservation of the provided 10-digit IDs;
- rejection of fractional, negative, exponent, blank, and duplicate IDs;
- one imported App key versus inconsistent values;
- target cell updates only;
- preservation of styles, validation, relationships, and untouched ZIP entries;
- deterministic repeated XLSX generation.

### Mapping Planning

- event-property and user-property `app_id` produce different names;
- equal seed and identity produce stable candidates;
- Sensors Analytics and backend tracking use distinct namespaces and prefixes;
- imported local names remain unchanged;
- prefix changes affect only new identities;
- collision extension;
- lock seed and App validation;
- append-only missing/mutation failures.

### Dart and Documentation

- four configured classes;
- local mapping identifier equals constant value;
- correct grouping and template order;
- safe Dart documentation escaping;
- no runtime reverse mapping;
- Markdown mapping and change report sections.

### Workflow and Integration

- `init -> edit appKey -> sync -> check`;
- adding template rows and changing `appVersion`;
- all three mapping domains generated in one transaction;
- fixed Excel paths and configurable Dart paths;
- custom-to-custom Dart output cleanup;
- ownership refusal and full rollback;
- `check` reports workbook, lock, Dart, Markdown, and stale-output drift;
- two Apps with equal templates and different seeds receive different local
  names.

### Completion Gate

Before completion:

1. run Dart formatting in check mode;
2. run static analysis;
3. run the complete Dart test suite;
4. run lifecycle checks against generated consumer fixtures;
5. inspect key cells and formulas in both generated workbooks;
6. render every generated workbook worksheet and visually compare it with the
   source template;
7. scan the generated workbook content for formula errors;
8. confirm only intended repository files changed.

## Documentation

`README.md` will describe:

- the consolidated initialization command;
- the commented schema version 1 configuration;
- how and when to fill `appKey`;
- blank versus existing workbook initialization;
- every generated file;
- Dart usage examples for all four constant classes;
- the append-only update workflow;
- backend import steps for both populated Excel files;
- `check` usage and common migration/validation failures.

`CHANGELOG.md` will record the new tracking mapping capability and the
pre-adoption schema consolidation.
