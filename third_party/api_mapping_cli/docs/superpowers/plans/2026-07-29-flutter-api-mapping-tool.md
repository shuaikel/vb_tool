# Flutter API Mapping Tool Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a reusable Dart development tool that imports an existing App mapping CSV, maintains append-only parameter aliases, generates typed Flutter parameter models with documentation comments, and exports the complete backend overwrite CSV.

**Architecture:** A single versioned Dart package contains the public endpoint contracts, validation and generation core, and `init`/`sync`/`check` CLI. Each consuming Flutter App keeps only build-time configuration and an append-only lock file; generated Dart contains App-specific wire names, while generated CSV and Markdown remain build artifacts.

**Tech Stack:** Dart 3.3+, `args`, `crypto`, `csv`, `path`, `yaml`, `test`, and `lints`.

## Global Constraints

- Use Dart SDK constraint `>=3.3.0 <4.0.0`.
- The package is consumed only as a Flutter App `dev_dependency`.
- Do not depend on Dio or generate HTTP methods, URLs, headers, interceptors, or requests.
- Interface mapped names are always supplied by the App configuration.
- Parameter aliases are global within one App and keyed by the exact, case-sensitive standard parameter name.
- Treat `appId` and `app_id` as different parameters unless a reviewed legacy compatibility rule says otherwise.
- New wire names use `p_ + lowerBase32(HMAC-SHA256(namingSeed, standardName))[0:12]`; extend the digest by two characters if a collision occurs.
- Existing imported wire names never change during normal `sync`.
- Generated Dart field identifiers equal wire names for valid new aliases.
- Standard parameter names may occur only in build-time contracts/configuration and Dart documentation comments; never generate a runtime standard-name-to-wire-name dictionary.
- Every CSV export is a complete cumulative snapshot because backend import overwrites the entire mapping table.
- Historical mappings are append-only even when no current endpoint uses them.
- All generated output is prepared and validated before replacing project files.
- Keep the MVP local and Git/Pub-distributed; do not add a website, database, authentication system, or AI naming service.

---

## Planned File Map

| Path | Responsibility |
|---|---|
| `pubspec.yaml` | Package metadata, SDK floor, dependencies, CLI executable |
| `analysis_options.yaml` | Strict Dart analysis rules |
| `bin/api_mapping_cli.dart` | Thin process entry point and exit-code wiring |
| `lib/api_mapping_cli.dart` | Reusable public exports for future non-CLI consumers |
| `lib/src/errors/tool_failure.dart` | Stable validation/error codes |
| `lib/src/model/endpoint_contract.dart` | Public endpoint and parameter contract value objects |
| `lib/src/model/app_config.dart` | Per-App build-time configuration value objects |
| `lib/src/model/mapping_lock.dart` | Append-only alias lock value objects |
| `lib/src/model/mapping_plan.dart` | Resolved endpoint/parameter generation plan |
| `lib/src/config/endpoint_contract_loader.dart` | Parse and validate endpoint YAML |
| `lib/src/config/app_config_codec.dart` | Parse, validate, and deterministically encode App YAML |
| `lib/src/config/mapping_lock_codec.dart` | Parse and deterministically encode lock YAML |
| `lib/src/csv/template_csv.dart` | Parse, retain, and render the backend CSV template |
| `lib/src/mapping/base32.dart` | Lowercase RFC 4648 Base32 encoding without padding |
| `lib/src/mapping/alias_generator.dart` | HMAC alias generation and seed fingerprinting |
| `lib/src/mapping/mapping_planner.dart` | Merge contracts, App configuration, and historical lock |
| `lib/src/generation/dart_model_generator.dart` | Generate typed endpoint parameter models |
| `lib/src/generation/markdown_generator.dart` | Generate App-specific parameter reference |
| `lib/src/generation/csv_generator.dart` | Overlay the full historical lock onto the template |
| `lib/src/io/file_set_operations.dart` | Injectable local filesystem operations for transactional tests |
| `lib/src/io/atomic_file_set_writer.dart` | Stage, validate, replace, and roll back output files |
| `lib/src/workflow/init_workflow.dart` | Bootstrap App configuration and lock from existing CSV |
| `lib/src/workflow/sync_workflow.dart` | Generate lock, Dart, Markdown, CSV, and change report |
| `lib/src/workflow/check_workflow.dart` | Read-only regeneration and drift comparison |
| `lib/src/cli/cli_runner.dart` | Parse and execute `init`, `sync`, and `check` |
| `contracts/endpoints/*.yaml` | Versioned public endpoint contracts |
| `test/config/*_test.dart` | YAML parsing and validation tests |
| `test/csv/*_test.dart` | CSV import/export tests |
| `test/mapping/*_test.dart` | Alias and lifecycle planning tests |
| `test/generation/*_test.dart` | Dart, Markdown, and CSV Golden tests |
| `test/workflow/*_test.dart` | Workflow, atomic write, and drift tests |
| `test/cli/cli_runner_test.dart` | CLI arguments, output, and exit-code tests |
| `test/integration/lifecycle_test.dart` | V1/V2/V3 and two-App acceptance test |
| `README.md` | Consumer installation and operating guide |
| `CHANGELOG.md` | Initial release record |

---

### Task 1: Package Foundation and Public Endpoint Contracts

**Files:**
- Create: `pubspec.yaml`
- Create: `analysis_options.yaml`
- Create: `lib/api_mapping_cli.dart`
- Create: `lib/src/errors/tool_failure.dart`
- Create: `lib/src/model/endpoint_contract.dart`
- Create: `lib/src/config/endpoint_contract_loader.dart`
- Create: `test/config/endpoint_contract_loader_test.dart`

**Interfaces:**
- Produces: `EndpointContractLoader.parse(String yamlText, {required String sourceName}) -> EndpointContract`
- Produces: `EndpointContract` and `ParameterContract`
- Produces: `ToolFailure(code, message, details)`

- [ ] **Step 1: Create the Dart package metadata**

Create `pubspec.yaml`:

```yaml
name: api_mapping_cli
description: Build-time Flutter API parameter mapping generator.
version: 0.1.0
publish_to: none

environment:
  sdk: ">=3.3.0 <4.0.0"

dependencies:
  args: ^2.5.0
  crypto: ^3.0.3
  csv: ^6.0.0
  path: ^1.9.0
  yaml: ^3.1.2

dev_dependencies:
  lints: ^4.0.0
  test: ^1.25.0

executables:
  api-mapping: api_mapping
```

Create `analysis_options.yaml`:

```yaml
include: package:lints/recommended.yaml

analyzer:
  language:
    strict-casts: true
    strict-inference: true
    strict-raw-types: true
  errors:
    invalid_use_of_visible_for_testing_member: error

linter:
  rules:
    always_declare_return_types: true
    avoid_dynamic_calls: true
    directives_ordering: true
    prefer_final_locals: true
    sort_constructors_first: true
    unawaited_futures: true
```

Run: `dart pub get`

Expected: dependencies resolve and `.dart_tool/package_config.json` exists.

- [ ] **Step 2: Write failing contract loader tests**

Create `test/config/endpoint_contract_loader_test.dart` with tests that parse a valid contract and reject unknown requiredness:

```dart
import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:test/test.dart';

void main() {
  group('EndpointContractLoader', () {
    test('parses a verified endpoint contract', () {
      const yaml = '''
schemaVersion: 1
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: true
    description: Application identifier
    verified: true
''';

      final contract = const EndpointContractLoader().parse(
        yaml,
        sourceName: 'interface_a.yaml',
      );

      expect(contract.endpoint, 'interfaceA');
      expect(contract.verified, isTrue);
      expect(contract.parameters.single.standardName, 'appId');
      expect(contract.parameters.single.dartType, 'String');
      expect(contract.parameters.single.required, isTrue);
    });

    test('rejects an unknown required value', () {
      const yaml = '''
schemaVersion: 1
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: unknown
    description: Application identifier
    verified: true
''';

      expect(
        () => const EndpointContractLoader().parse(
          yaml,
          sourceName: 'interface_a.yaml',
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'contract.parameter.required.invalid',
          ),
        ),
      );
    });

    test('rejects a custom runtime type in the MVP', () {
      const yaml = '''
schemaVersion: 1
endpoint: interfaceA
description: Example endpoint
verified: true
parameters:
  - standardName: profile
    dartType: UserProfile
    required: true
    description: User profile
    verified: true
''';

      expect(
        () => const EndpointContractLoader().parse(
          yaml,
          sourceName: 'interface_a.yaml',
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'contract.parameter.type.unsupported',
          ),
        ),
      );
    });
  });
}
```

- [ ] **Step 3: Run the focused test and verify failure**

Run: `dart test test/config/endpoint_contract_loader_test.dart`

Expected: FAIL because `EndpointContractLoader`, `EndpointContract`, and `ToolFailure` do not exist.

- [ ] **Step 4: Implement immutable contract models and validation**

Implement these exact constructors in `lib/src/model/endpoint_contract.dart`:

```dart
final class ParameterContract {
  const ParameterContract({
    required this.standardName,
    required this.dartType,
    required this.required,
    required this.description,
    required this.verified,
  });

  final String standardName;
  final String dartType;
  final bool required;
  final String description;
  final bool verified;
}

final class EndpointContract {
  const EndpointContract({
    required this.schemaVersion,
    required this.endpoint,
    required this.description,
    required this.verified,
    required this.parameters,
  });

  final int schemaVersion;
  final String endpoint;
  final String description;
  final bool verified;
  final List<ParameterContract> parameters;
}
```

Implement `ToolFailure` with `String code`, `String message`, and `Map<String, Object?> details`. Implement `EndpointContractLoader.parse` using `loadYaml`, require `schemaVersion == 1`, require non-empty endpoint/description/parameter fields, require boolean `required` and `verified`, reject duplicate exact `standardName` values, and accept only this type grammar:

```text
String
int
double
bool
List<String>
List<int>
List<double>
List<bool>
Map<String, dynamic>
```

Reject an unverified endpoint or parameter and use these codes:

```text
contract.schema.unsupported
contract.endpoint.empty
contract.unverified
contract.parameter.name.empty
contract.parameter.type.empty
contract.parameter.type.unsupported
contract.parameter.description.empty
contract.parameter.required.invalid
contract.parameter.unverified
contract.parameter.duplicate
```

Export the models, error, and loader from `lib/api_mapping_cli.dart`.

- [ ] **Step 5: Run tests and static analysis**

Run: `dart test test/config/endpoint_contract_loader_test.dart`

Expected: PASS.

Run: `dart analyze`

Expected: `No issues found!`

- [ ] **Step 6: Commit the contract foundation**

```bash
git add pubspec.yaml analysis_options.yaml lib test/config/endpoint_contract_loader_test.dart
git commit -m "feat: add endpoint contract parsing"
```

---

### Task 2: App Configuration and Append-Only Lock Codec

**Files:**
- Create: `lib/src/model/app_config.dart`
- Create: `lib/src/model/mapping_lock.dart`
- Create: `lib/src/config/app_config_codec.dart`
- Create: `lib/src/config/mapping_lock_codec.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/config/app_config_codec_test.dart`
- Create: `test/config/mapping_lock_codec_test.dart`

**Interfaces:**
- Consumes: `ToolFailure`
- Produces: `AppConfigCodec.parse(String yamlText, {required String sourceName}) -> AppConfig`
- Produces: `AppConfigCodec.encode(AppConfig config) -> String`
- Produces: `MappingLockCodec.parse(String yamlText) -> MappingLock`
- Produces: `MappingLockCodec.encode(MappingLock lock) -> String`
- Produces: `AppConfig`, `AppEndpointConfig`, `MappingLock`, `MappingEntry`, and `MappingSource`

- [ ] **Step 1: Write failing App configuration tests**

Create a test that parses the exact App configuration shape:

```dart
test('parses endpoint mappings and legacy alias groups', () {
  const yaml = '''
schemaVersion: 1
app: ai_listen
appVersion: 1.2.0
namingSeed: q7m-6d3148d2
template: tool/api_mapping/parameter_template.csv
endpoints:
  - contract: interfaceA
    mappedName: x7r2
legacySharedAliases:
  la_device_id:
    - androidID
    - deviceId
''';

  final config = const AppConfigCodec().parse(
    yaml,
    sourceName: 'app_contract.yaml',
  );

  expect(config.app, 'ai_listen');
  expect(config.appVersion, '1.2.0');
  expect(config.endpoints.single.mappedName, 'x7r2');
  expect(
    config.legacySharedAliases['la_device_id'],
    {'androidID', 'deviceId'},
  );

  const codec = AppConfigCodec();
  final reparsed = codec.parse(
    codec.encode(config),
    sourceName: 'app_contract.yaml',
  );
  expect(reparsed.endpoints.single.contract, 'interfaceA');
  expect(reparsed.legacySharedAliases, config.legacySharedAliases);
});
```

Also test that duplicate `mappedName` values fail with `app.endpoint.mapped_name.duplicate`, an empty seed fails with `app.naming_seed.empty`, and `schemaVersion != 1` fails with `app.schema.unsupported`.

- [ ] **Step 2: Write failing deterministic lock round-trip tests**

Create `test/config/mapping_lock_codec_test.dart`:

```dart
test('round-trips a lock with sorted parameter keys', () {
  final lock = MappingLock(
    schemaVersion: 1,
    app: 'ai_listen',
    seedFingerprint: 'sha256:abc',
    parameters: {
      'userId': const MappingEntry(
        wireName: 'p_q7mx7db2ef4a',
        introducedIn: '1.0.0',
        source: MappingSource.generated,
        retained: true,
      ),
      'appId': const MappingEntry(
        wireName: 'p_q7mce2nab4dk',
        introducedIn: '1.0.0',
        source: MappingSource.imported,
        retained: true,
      ),
    },
  );

  const codec = MappingLockCodec();
  final encoded = codec.encode(lock);
  final decoded = codec.parse(encoded, sourceName: 'parameter_alias.lock.yaml');

  expect(encoded.indexOf('"appId"'), lessThan(encoded.indexOf('"userId"')));
  expect(decoded.parameters['appId']?.wireName, 'p_q7mce2nab4dk');
  expect(decoded.parameters['userId']?.source, MappingSource.generated);
});
```

- [ ] **Step 3: Run both tests and verify failure**

Run: `dart test test/config/app_config_codec_test.dart test/config/mapping_lock_codec_test.dart`

Expected: FAIL because the configuration and lock types do not exist.

- [ ] **Step 4: Implement exact App and lock models**

Implement:

```dart
final class AppEndpointConfig {
  const AppEndpointConfig({
    required this.contract,
    required this.mappedName,
  });

  final String contract;
  final String mappedName;
}

final class AppConfig {
  const AppConfig({
    required this.schemaVersion,
    required this.app,
    required this.appVersion,
    required this.namingSeed,
    required this.templatePath,
    required this.endpoints,
    required this.legacySharedAliases,
  });

  final int schemaVersion;
  final String app;
  final String appVersion;
  final String namingSeed;
  final String templatePath;
  final List<AppEndpointConfig> endpoints;
  final Map<String, Set<String>> legacySharedAliases;
}

enum MappingSource { imported, generated }

final class MappingEntry {
  const MappingEntry({
    required this.wireName,
    required this.introducedIn,
    required this.source,
    required this.retained,
  });

  final String wireName;
  final String introducedIn;
  final MappingSource source;
  final bool retained;
}

final class MappingLock {
  MappingLock({
    required this.schemaVersion,
    required this.app,
    required this.seedFingerprint,
    required Map<String, MappingEntry> parameters,
  }) : parameters = Map.unmodifiable(parameters);

  final int schemaVersion;
  final String app;
  final String seedFingerprint;
  final Map<String, MappingEntry> parameters;
}
```

Implement YAML codecs with explicit type checks. Encode App and lock YAML deterministically, preserve endpoint order, sort standard parameter keys in the lock, and encode string scalars with `jsonEncode`, which is valid YAML quoting.

- [ ] **Step 5: Run the tests and analyzer**

Run: `dart test test/config/app_config_codec_test.dart test/config/mapping_lock_codec_test.dart`

Expected: PASS.

Run: `dart analyze`

Expected: `No issues found!`

- [ ] **Step 6: Commit App configuration and lock support**

```bash
git add lib test/config
git commit -m "feat: add app configuration and mapping lock"
```

---

### Task 3: Existing CSV Import and `init` Planning

**Files:**
- Create: `lib/src/csv/template_csv.dart`
- Create: `lib/src/mapping/seed_fingerprint.dart`
- Create: `lib/src/workflow/init_workflow.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/fixtures/legacy_template.csv`
- Create: `test/csv/template_csv_test.dart`
- Create: `test/workflow/init_workflow_test.dart`

**Interfaces:**
- Consumes: `AppConfig`, `MappingLock`, `MappingEntry`, `MappingSource`
- Produces: `TemplateCsv.parse(String text) -> TemplateCsv`
- Produces: `seedFingerprint(String seed) -> String`
- Produces: `InitWorkflow.plan(InitRequest request) -> InitArtifacts`
- Produces: `InitRequest` and `InitArtifacts`

- [ ] **Step 1: Add a representative legacy CSV fixture**

Create `test/fixtures/legacy_template.csv`:

```csv
"标准字段英文名称","映射字段名"
"appId","la_application_id"
"userId","la_user_id"
"androidID","la_device_id"
"deviceId","la_device_id"
"token",""
```

- [ ] **Step 2: Write failing CSV parser tests**

Test that `TemplateCsv.parse`:

- accepts an optional UTF-8 BOM;
- finds headers by exact names;
- preserves row order and quoted values;
- reports four non-empty mappings;
- reports `la_device_id -> {androidID, deviceId}` as a shared legacy alias group;
- rejects a missing `映射字段名` header with `csv.header.mapped_name.missing`;
- rejects duplicate standard field rows with `csv.standard_name.duplicate`.

Use the following core assertion:

```dart
final template = TemplateCsv.parse(csvText);

expect(template.standardNames, [
  'appId',
  'userId',
  'androidID',
  'deviceId',
  'token',
]);
expect(template.existingMappings['appId'], 'la_application_id');
expect(template.sharedAliasGroups['la_device_id'], {'androidID', 'deviceId'});
```

- [ ] **Step 3: Write a failing `init` planning test**

Inject a fixed seed rather than reading randomness:

```dart
final artifacts = const InitWorkflow().plan(
  InitRequest(
    app: 'ai_listen',
    appVersion: '1.0.0',
    namingSeed: 'fixed-seed',
    templatePath: 'tool/api_mapping/parameter_template.csv',
    templateText: csvText,
  ),
);

expect(artifacts.config.app, 'ai_listen');
expect(artifacts.lock.parameters['appId']?.wireName, 'la_application_id');
expect(
  artifacts.lock.parameters['appId']?.source,
  MappingSource.imported,
);
expect(artifacts.reportMarkdown, contains('la_device_id'));
```

- [ ] **Step 4: Run focused tests and verify failure**

Run: `dart test test/csv/template_csv_test.dart test/workflow/init_workflow_test.dart`

Expected: FAIL because the CSV and init workflow types do not exist.

- [ ] **Step 5: Implement CSV parsing and pure init planning**

`TemplateCsv` must retain the original 2D rows and expose:

```dart
final List<String> headers;
final List<List<String>> dataRows;
final int standardNameColumn;
final int mappedNameColumn;
final List<String> standardNames;
final Map<String, String> existingMappings;
final Map<String, Set<String>> sharedAliasGroups;
```

`InitWorkflow.plan` must:

1. parse the template;
2. create a lock entry for every non-empty existing mapping;
3. mark imported entries `retained: true`;
4. calculate the seed fingerprint through `seedFingerprint(String seed)`, implemented as lowercase SHA-256 with the `sha256:` prefix;
5. return an App config with no endpoints and no implicit compatibility approvals;
6. include every detected shared alias group in Markdown so a developer must explicitly approve it later.

Do not write files in this task; keep `plan` deterministic and side-effect free.

- [ ] **Step 6: Run focused and full tests**

Run: `dart test test/csv/template_csv_test.dart test/workflow/init_workflow_test.dart`

Expected: PASS.

Run: `dart test`

Expected: all tests PASS.

- [ ] **Step 7: Commit CSV import and init planning**

```bash
git add lib test
git commit -m "feat: import existing mapping csv"
```

---

### Task 4: Deterministic Alias Generation and Mapping Lifecycle

**Files:**
- Create: `lib/src/mapping/base32.dart`
- Create: `lib/src/mapping/alias_generator.dart`
- Create: `lib/src/model/mapping_plan.dart`
- Create: `lib/src/mapping/mapping_planner.dart`
- Modify: `lib/src/workflow/init_workflow.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/mapping/alias_generator_test.dart`
- Create: `test/mapping/mapping_planner_test.dart`

**Interfaces:**
- Consumes: `AppConfig`, `EndpointContract`, and `MappingLock`
- Produces: `AliasGenerator.generate({seed, standardName, reserved}) -> String`
- Produces: `AliasGenerator.seedFingerprint(String seed) -> String`, delegating to `seedFingerprint`
- Produces: `MappingPlanner.plan({config, contracts, lock}) -> MappingPlan`
- Produces: `MappingPlan`, `ResolvedEndpoint`, and `ResolvedParameter`

- [ ] **Step 1: Write failing alias generator tests**

```dart
test('is deterministic, Dart-safe, and App-specific', () {
  const generator = AliasGenerator();

  final first = generator.generate(
    seed: 'app-a-seed',
    standardName: 'appId',
    reserved: const {},
  );
  final repeated = generator.generate(
    seed: 'app-a-seed',
    standardName: 'appId',
    reserved: const {},
  );
  final otherApp = generator.generate(
    seed: 'app-b-seed',
    standardName: 'appId',
    reserved: const {},
  );

  expect(first, repeated);
  expect(first, isNot(otherApp));
  expect(first, matches(RegExp(r'^p_[a-z2-7]{12,}$')));
});
```

Add a collision test by putting the 12-character candidate in `reserved` and asserting the returned name uses 14 digest characters.

- [ ] **Step 2: Write failing lifecycle planner tests**

Use contracts A and B that both contain `appId`. Assert:

```dart
final plan = const MappingPlanner().plan(
  config: config,
  contracts: {
    'interfaceA': interfaceA,
    'interfaceB': interfaceB,
  },
  lock: existingLock,
);

expect(plan.lock.parameters.keys, containsAll(['appId', 'userId', 'token']));
expect(
  plan.endpoints
      .expand((endpoint) => endpoint.parameters)
      .where((parameter) => parameter.standardName == 'appId')
      .map((parameter) => parameter.wireName)
      .toSet(),
  hasLength(1),
);
expect(plan.retainedStandardNames, contains('userId'));
expect(plan.newStandardNames, ['token']);
```

Add tests for:

- exact-name distinction between `appId` and `app_id`;
- lock/App mismatch code `mapping_lock.app.mismatch`;
- seed fingerprint mismatch code `mapping_lock.seed.changed`;
- duplicate wire aliases rejected with `mapping_lock.wire_name.duplicate`;
- a reviewed `legacySharedAliases` group accepted with a warning;
- missing and unverified contract failures.

- [ ] **Step 3: Run focused tests and verify failure**

Run: `dart test test/mapping/alias_generator_test.dart test/mapping/mapping_planner_test.dart`

Expected: FAIL because the mapping generator and planner do not exist.

- [ ] **Step 4: Implement Base32 and HMAC generation**

Implement lowercase RFC 4648 Base32 with alphabet:

```dart
const _alphabet = 'abcdefghijklmnopqrstuvwxyz234567';
```

Implement `AliasGenerator`:

```dart
final class AliasGenerator {
  const AliasGenerator();

  String generate({
    required String seed,
    required String standardName,
    required Set<String> reserved,
  });

  String seedFingerprint(String seed);
}
```

Use `Hmac(sha256, utf8.encode(seed))`, encode the digest with `_alphabet`, start at 12 characters, and grow by 2 until the `p_` candidate is not in `reserved`. Return fingerprint format `sha256:<lowercase hex sha256(seed)>`.

- [ ] **Step 5: Implement the mapping planner**

Define:

```dart
final class ResolvedParameter {
  const ResolvedParameter({
    required this.standardName,
    required this.wireName,
    required this.dartType,
    required this.required,
    required this.description,
  });

  final String standardName;
  final String wireName;
  final String dartType;
  final bool required;
  final String description;
}

final class ResolvedEndpoint {
  const ResolvedEndpoint({
    required this.contract,
    required this.mappedName,
    required this.parameters,
  });

  final String contract;
  final String mappedName;
  final List<ResolvedParameter> parameters;
}

final class MappingPlan {
  const MappingPlan({
    required this.lock,
    required this.endpoints,
    required this.newStandardNames,
    required this.retainedStandardNames,
    required this.warnings,
  });

  final MappingLock lock;
  final List<ResolvedEndpoint> endpoints;
  final List<String> newStandardNames;
  final List<String> retainedStandardNames;
  final List<String> warnings;
}
```

The planner must copy historical entries unchanged, append only missing current parameters, preserve App endpoint order and contract parameter order, and sort lock keys only during YAML encoding.

- [ ] **Step 6: Run mapping tests and full suite**

Run: `dart test test/mapping`

Expected: PASS.

Run: `dart test && dart analyze`

Expected: all tests PASS and no analyzer issues.

- [ ] **Step 7: Commit deterministic mapping lifecycle**

```bash
git add lib test/mapping
git commit -m "feat: plan stable app parameter aliases"
```

---

### Task 5: Dart Parameter Models and Generated Documentation

**Files:**
- Create: `lib/src/generation/dart_model_generator.dart`
- Create: `lib/src/generation/markdown_generator.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/generation/dart_model_generator_test.dart`
- Create: `test/generation/markdown_generator_test.dart`
- Create: `test/goldens/endpoint_parameters.g.dart`
- Create: `test/goldens/generated_docs.md`

**Interfaces:**
- Consumes: `MappingPlan`
- Produces: `DartModelGenerator.generate(MappingPlan plan) -> String`
- Produces: `MarkdownGenerator.generate(MappingPlan plan) -> String`

- [ ] **Step 1: Write a failing Dart generation Golden test**

Build a plan for `mappedName: x7r2` with required `appId` and optional `userId`. Compare the full generated text to `test/goldens/endpoint_parameters.g.dart`.

The Golden must contain:

```dart
// GENERATED CODE - DO NOT MODIFY BY HAND.

/// App 接口映射：x7r2。
final class X7r2Parameters {
  const X7r2Parameters({
    required this.p_q7mce2nab4dk,
    this.p_q7mx7db2ef4a,
  });

  /// 标准参数：appId。
  ///
  /// 类型：String。必传。应用标识。
  final String p_q7mce2nab4dk;

  /// 标准参数：userId。
  ///
  /// 类型：String。可选。用户标识。
  final String? p_q7mx7db2ef4a;

  Map<String, dynamic> toMappedMap() => {
        'p_q7mce2nab4dk': p_q7mce2nab4dk,
        if (p_q7mx7db2ef4a != null)
          'p_q7mx7db2ef4a': p_q7mx7db2ef4a,
      };
}
```

Strip `///` comment lines in the test and assert the remaining source does not contain `'appId'` or `'userId'`.

- [ ] **Step 2: Write failing naming and compatibility tests**

Test:

- `x7r2` becomes `X7r2Parameters`;
- a mapped endpoint starting with a digit gains `E`;
- two mapped names that sanitize to the same class fail with `generation.class_name.duplicate`;
- a valid wire name is used directly as the Dart field;
- an imported invalid wire name such as `old-key` uses `legacyField_<8 lowercase hex characters>` while `toMappedMap()` retains `'old-key'`;
- two invalid legacy wire names that sanitize to the same field cannot collide.

- [ ] **Step 3: Write a failing Markdown Golden test**

Require a per-endpoint table with these columns:

```text
接口映射名 | Dart/网络参数 | 标准参数 | Dart 类型 | 必传 | 说明
```

Assert current and retained historical mappings are shown in separate sections and warnings appear at the top.

- [ ] **Step 4: Run generation tests and verify failure**

Run: `dart test test/generation/dart_model_generator_test.dart test/generation/markdown_generator_test.dart`

Expected: FAIL because the generators do not exist.

- [ ] **Step 5: Implement deterministic Dart and Markdown generators**

`DartModelGenerator` must:

1. sort neither endpoints nor parameters; preserve configuration and contract order;
2. emit required fields before optional fields while preserving relative order within each group;
3. escape documentation text so it cannot terminate comments or create invalid Dart;
4. use `String?`-style optional types without double-appending `?`;
5. emit no imports and no runtime standard-name map;
6. end the file with one newline.

`MarkdownGenerator` must escape pipe characters in descriptions and end with one newline.

- [ ] **Step 6: Run Golden tests and format validation**

Run: `dart test test/generation`

Expected: PASS.

Run: `dart format --output=none --set-exit-if-changed test/goldens/endpoint_parameters.g.dart`

Expected: exit code 0.

- [ ] **Step 7: Commit source and documentation generation**

```bash
git add lib test/generation test/goldens
git commit -m "feat: generate typed parameter models"
```

---

### Task 6: Complete Cumulative CSV Generation

**Files:**
- Create: `lib/src/generation/csv_generator.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/generation/csv_generator_test.dart`
- Create: `test/goldens/full_parameter_mapping.csv`

**Interfaces:**
- Consumes: `TemplateCsv` and `MappingLock`
- Produces: `CsvGenerator.generate({required TemplateCsv template, required MappingLock lock}) -> String`

- [ ] **Step 1: Write the failing full-overwrite CSV test**

Use a template containing `appId`, `userId`, `page`, and `token`. Use a lock where `userId` is no longer referenced by current endpoints but remains historical.

Assert the full output contains:

```csv
"标准字段英文名称","映射字段名"
"appId","p_q7mce2nab4dk"
"userId","p_q7mx7db2ef4a"
"page",""
"token","p_q7mtoken2abc"
```

The assertion must compare the full file to `test/goldens/full_parameter_mapping.csv`, including row order and final newline.

- [ ] **Step 2: Write failing safety tests**

Test:

- a locked parameter missing from the template fails with `csv.locked_parameter.missing`;
- an unknown template row remains blank;
- existing template mapping values are replaced by lock values;
- CSV values containing commas and quotes round-trip correctly;
- all historical lock entries are exported even when absent from `MappingPlan.endpoints`.

- [ ] **Step 3: Run the CSV generator test and verify failure**

Run: `dart test test/generation/csv_generator_test.dart`

Expected: FAIL because `CsvGenerator` does not exist.

- [ ] **Step 4: Implement full cumulative overlay**

Implement:

```dart
final class CsvGenerator {
  const CsvGenerator();

  String generate({
    required TemplateCsv template,
    required MappingLock lock,
  });
}
```

Build a copy of every original row, set only the mapped-name column, preserve all other columns, render with `ListToCsvConverter`, and normalize output to UTF-8 text with `\n` line endings and one final newline.

- [ ] **Step 5: Run generation and full tests**

Run: `dart test test/generation/csv_generator_test.dart`

Expected: PASS.

Run: `dart test`

Expected: all tests PASS.

- [ ] **Step 6: Commit cumulative CSV generation**

```bash
git add lib test/generation test/goldens/full_parameter_mapping.csv
git commit -m "feat: generate complete backend mapping csv"
```

---

### Task 7: Atomic `sync` Workflow

**Files:**
- Create: `lib/src/io/file_set_operations.dart`
- Create: `lib/src/io/atomic_file_set_writer.dart`
- Create: `lib/src/workflow/sync_workflow.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/io/atomic_file_set_writer_test.dart`
- Create: `test/workflow/sync_workflow_test.dart`

**Interfaces:**
- Consumes: all loaders, planner, and generators from Tasks 1–6
- Produces: `ArtifactBundle`
- Produces: `FileSetOperations` and `LocalFileSetOperations`
- Produces: `AtomicFileSetWriter.write(String projectRoot, ArtifactBundle bundle) -> Future<void>`
- Produces: `SyncWorkflow.build(SyncRequest request) -> Future<SyncResult>`

- [ ] **Step 1: Write failing in-memory sync tests**

Create a temporary project with:

```text
tool/api_mapping/app_contract.yaml
tool/api_mapping/parameter_alias.lock.yaml
tool/api_mapping/parameter_template.csv
```

Inject a contract directory and assert `SyncWorkflow.build` returns an `ArtifactBundle` containing exactly:

```text
tool/api_mapping/parameter_alias.lock.yaml
tool/api_mapping/generated_docs.md
tool/api_mapping/full_parameter_mapping.csv
tool/api_mapping/change_report.md
lib/api_mapping/generated/endpoint_parameters.g.dart
```

Assert the returned bundle is deterministic across two calls and no project file changes before the writer is invoked.

- [ ] **Step 2: Write failing validation-before-write tests**

Inject an unverified contract and a recording writer. Assert:

```dart
expect(
  () => workflow.sync(request),
  throwsA(
    isA<ToolFailure>().having(
      (failure) => failure.code,
      'code',
      'contract.unverified',
    ),
  ),
);
expect(recordingWriter.writeCalls, 0);
```

Also assert a missing template and a changed seed produce no writes.

- [ ] **Step 3: Write failing atomic writer tests**

Test that:

- parent directories are created;
- all files are replaced only after staging succeeds;
- a replacement failure restores previous bytes from backups;
- temporary and backup files are removed after success and rollback;
- relative paths containing `..` fail with `output.path.outside_project`.

Use an injected `FileSetOperations` fake that throws on the second replacement so rollback behavior is deterministic.

- [ ] **Step 4: Run workflow tests and verify failure**

Run: `dart test test/io/atomic_file_set_writer_test.dart test/workflow/sync_workflow_test.dart`

Expected: FAIL because the workflow and writer do not exist.

- [ ] **Step 5: Implement `ArtifactBundle` and transactional writes**

Define:

```dart
final class ArtifactBundle {
  ArtifactBundle(Map<String, String> textFiles)
      : textFiles = Map.unmodifiable(textFiles);

  final Map<String, String> textFiles;
}
```

`AtomicFileSetWriter` must:

1. reject absolute paths and paths escaping the project root;
2. stage every file under `.api_mapping_stage_<random>`;
3. create backups under `.api_mapping_backup_<random>`;
4. replace paths in sorted order;
5. restore all previous files if any replacement fails;
6. remove staging and backup directories in `finally`.

Use this injectable boundary:

```dart
abstract interface class FileSetOperations {
  Future<bool> fileExists(String path);
  Future<List<int>> readFile(String path);
  Future<void> writeFile(String path, List<int> bytes);
  Future<void> createDirectory(String path);
  Future<void> rename(String source, String destination);
  Future<void> deleteFile(String path);
  Future<void> deleteDirectory(String path);
}
```

`LocalFileSetOperations` implements the interface with `dart:io`. The test fake records calls and throws on a configured rename index to exercise rollback without relying on operating-system failures.

- [ ] **Step 6: Implement sync orchestration**

Define `SyncRequest` with:

```dart
final String projectRoot;
  final String contractDirectory;
```

`SyncWorkflow.build` loads all inputs and returns a bundle plus plan. `SyncWorkflow.sync` calls `build`, then writes exactly once through the injected writer. The change report must list:

- new parameter mappings;
- reused parameter count;
- retained historical parameter names;
- legacy shared alias warnings;
- generated file paths.

- [ ] **Step 7: Run workflow and full tests**

Run: `dart test test/io test/workflow/sync_workflow_test.dart`

Expected: PASS.

Run: `dart test && dart analyze`

Expected: all tests PASS and no analyzer issues.

- [ ] **Step 8: Commit sync workflow**

```bash
git add lib test/io test/workflow
git commit -m "feat: add atomic mapping sync workflow"
```

---

### Task 8: Read-Only `check` and CLI Commands

**Files:**
- Create: `lib/src/workflow/check_workflow.dart`
- Create: `lib/src/cli/cli_runner.dart`
- Create: `bin/api_mapping_cli.dart`
- Modify: `lib/api_mapping_cli.dart`
- Create: `test/workflow/check_workflow_test.dart`
- Create: `test/cli/cli_runner_test.dart`

**Interfaces:**
- Consumes: `InitWorkflow`, `SyncWorkflow`, and `ArtifactBundle`
- Produces: `CheckWorkflow.run(CheckRequest request) -> Future<CheckResult>`
- Produces: `CliRunner.run(List<String> arguments) -> Future<int>`
- Exit codes: `0` success, `2` validation/drift, `64` usage error, `70` unexpected internal error

- [ ] **Step 1: Write failing drift tests**

Generate a valid project, modify one generated Dart field, and assert:

```dart
final result = await checkWorkflow.run(request);

expect(result.isClean, isFalse);
expect(
  result.differences.map((difference) => difference.path),
  contains('lib/api_mapping/generated/endpoint_parameters.g.dart'),
);
```

Also test:

- missing generated file;
- stale complete CSV;
- lock file changed manually;
- clean project returns no differences;
- `check` does not change file modification times or contents.

- [ ] **Step 2: Write failing CLI tests**

Inject in-memory stdout/stderr buffers and fake workflows. Test:

```text
api-mapping init --app ai_listen --version 1.0.0 --template source.csv
api-mapping sync
api-mapping check
```

Assert:

- valid command returns 0;
- drift returns 2 and lists paths;
- missing required option returns 64 and prints usage to stderr;
- `ToolFailure` returns 2 and prints its stable code;
- unexpected exception returns 70 without a Dart stack trace unless `--verbose` is supplied.

- [ ] **Step 3: Run workflow and CLI tests to verify failure**

Run: `dart test test/workflow/check_workflow_test.dart test/cli/cli_runner_test.dart`

Expected: FAIL because `CheckWorkflow` and `CliRunner` do not exist.

- [ ] **Step 4: Implement read-only comparison**

`CheckWorkflow` must call `SyncWorkflow.build` with no writer, compare UTF-8 bytes for every expected file, and report:

```dart
final class FileDifference {
  const FileDifference({
    required this.path,
    required this.kind,
  });

  final String path;
  final DifferenceKind kind;
}

enum DifferenceKind { missing, changed, unexpected }
```

Only check unexpected files inside `lib/api_mapping/generated`; do not flag unrelated App files.

- [ ] **Step 5: Implement CLI and package contract discovery**

Implement `CliRunner` with `ArgParser`. Resolve bundled contracts using:

```dart
final libraryUri = await Isolate.resolvePackageUri(
  Uri.parse('package:api_mapping_cli/api_mapping_cli.dart'),
);
```

Derive `<package-root>/contracts/endpoints` from the resolved library path. Allow `--contracts <path>` for tests and internal contract development.

The `init` branch must refuse to overwrite an existing `tool/api_mapping/app_contract.yaml`, call `InitWorkflow.plan`, and write these files through `AtomicFileSetWriter`:

```text
tool/api_mapping/app_contract.yaml
tool/api_mapping/parameter_alias.lock.yaml
tool/api_mapping/parameter_template.csv
tool/api_mapping/init_report.md
```

`bin/api_mapping_cli.dart` must set `exitCode` from `CliRunner.run` and contain no business logic.

- [ ] **Step 6: Run CLI, full tests, and analyzer**

Run: `dart test test/workflow/check_workflow_test.dart test/cli/cli_runner_test.dart`

Expected: PASS.

Run: `dart test && dart analyze`

Expected: all tests PASS and no analyzer issues.

- [ ] **Step 7: Commit the CLI**

```bash
git add bin lib test/cli test/workflow/check_workflow_test.dart
git commit -m "feat: expose init sync and check commands"
```

---

### Task 9: Lifecycle Acceptance, Two-App Distribution, and Documentation

**Files:**
- Create: `contracts/endpoints/interface_a.yaml`
- Create: `contracts/endpoints/interface_b.yaml`
- Create: `test/integration/lifecycle_test.dart`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/app_contract.yaml`
- Create: `test/fixtures/consumer_app_a/tool/api_mapping/parameter_template.csv`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/app_contract.yaml`
- Create: `test/fixtures/consumer_app_b/tool/api_mapping/parameter_template.csv`
- Create: `tool/ci.sh`
- Create: `.gitignore`
- Create: `README.md`
- Create: `CHANGELOG.md`
- Modify: `pubspec.yaml`

**Interfaces:**
- Consumes: the complete CLI and workflows
- Produces: a release-ready package and reproducible two-App acceptance fixture

- [ ] **Step 1: Write the failing V1/V2/V3 lifecycle test**

The test must:

1. initialize App A from a legacy CSV;
2. configure interfaces A and B in V1;
3. run sync and capture `appId`, `userId`, and `page` mappings;
4. add interface C behavior by updating a test contract/config in V2 so `appId` is reused and `token` is new;
5. remove interface A in V3;
6. assert every V1 mapping still appears in the V3 lock and complete CSV;
7. assert the generated constructor marks required and optional parameters correctly;
8. run `check` and expect a clean result.

- [ ] **Step 2: Write the failing two-App difference test**

Run the same public contract for App A and App B with different seeds. Assert:

```dart
expect(appAWireNameForAppId, isNot(appBWireNameForAppId));
expect(appAWireNameForAppId, startsWith('p_'));
expect(appBWireNameForAppId, startsWith('p_'));
```

Also assert both generated sources contain `标准参数：appId` only in documentation comments.

- [ ] **Step 3: Run the integration tests and verify failure**

Run: `dart test test/integration/lifecycle_test.dart`

Expected: FAIL until all fixtures, contracts, and lifecycle wiring are present.

- [ ] **Step 4: Add verified sample contracts and consumer fixtures**

Add two verified contracts whose overlapping `appId` parameter proves global per-App reuse. Use different manually supplied mapped endpoint names in App A and App B.

Add this `.gitignore`:

```gitignore
.dart_tool/
.packages
build/
coverage/
.api_mapping_stage_*/
.api_mapping_backup_*/
```

Ensure `contracts/endpoints` is included in the published package by keeping it outside ignored paths and adding a package-content assertion to the integration test.

- [ ] **Step 5: Write the consumer README**

`README.md` must include:

- problem statement and non-security disclaimer;
- Git and private Pub `dev_dependencies` examples;
- App folder layout;
- exact `init`, `sync`, and `check` commands;
- first migration from an existing complete CSV;
- adding an endpoint in a later App version;
- reviewing legacy shared aliases;
- importing the regenerated complete CSV;
- CI command;
- generated-code and lock-file ownership rules;
- explanation that documentation comments are not runtime mappings.

`CHANGELOG.md` must record `0.1.0` with `init`, `sync`, `check`, contract validation, stable aliases, generated Dart, Markdown, and complete CSV export.

- [ ] **Step 6: Add a portable CI entry point**

Create executable `tool/ci.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

dart format --output=none --set-exit-if-changed bin lib test
dart analyze
dart test
```

Run: `chmod +x tool/ci.sh`

Document that each consuming App adds `dart run api_mapping_cli check` before its existing `dart analyze` and `flutter test` steps.

- [ ] **Step 7: Run complete verification**

Run: `dart format --output=none --set-exit-if-changed bin lib test`

Expected: exit code 0.

Run: `dart analyze`

Expected: `No issues found!`

Run: `dart test`

Expected: all unit, Golden, workflow, CLI, and integration tests PASS.

Run: `dart run api_mapping_cli check --project test/fixtures/consumer_app_a --contracts contracts/endpoints`

Expected: exit code 0 and output indicating the fixture is synchronized.

- [ ] **Step 8: Confirm spec coverage**

Inspect the final diff and explicitly verify:

- no Dio dependency or generated request code;
- imported aliases remain unchanged;
- one App reuses a standard parameter across interfaces;
- two Apps generate different aliases for the same standard parameter;
- generated Dart uses wire names as field identifiers;
- standard names occur only in configuration/contracts/comments;
- removed endpoint mappings remain in the complete CSV;
- `check` performs no writes.

- [ ] **Step 9: Commit the release-ready MVP**

```bash
git add .gitignore README.md CHANGELOG.md pubspec.yaml contracts test tool/ci.sh
git commit -m "feat: complete api mapping cli mvp"
```
