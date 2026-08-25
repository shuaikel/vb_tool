# Custom Dart Generation Design

## Goal

Allow each consumer App to configure the generated Dart file path, generated
class prefix, generated class suffix, and the static member that exposes the
mapped endpoint name. Generated Dart code must not expose original endpoint
names.

## Configuration

App configuration moves to schema version 2 and requires a `generation`
mapping:

```yaml
schemaVersion: 2
app: "ai_listen"
appVersion: "1.0.0"
namingSeed: "..."
template: "tool/api_mapping/parameter_template.csv"

generation:
  dartOutput: "lib/generated/ai_listen_api.g.dart"
  classPrefix: "AiListen"
  classSuffix: "RequestParameters"
  mappedNameMember: "apiName"

endpoints:
  - contract: "getUser.yaml"
    mappedName: "x7r2"

legacySharedAliases: {}
```

All four generation fields are required. Schema version 1 configurations are
rejected with a stable error that explains that generation settings are
required.

`dartOutput` must:

- be a relative path within the consumer project;
- normalize to a path other than `.` or `..`;
- contain no parent traversal outside the project;
- end in `.dart`;
- resolve through existing parent directories without escaping the project
  through symbolic links.

`classPrefix` and `classSuffix` must each be a valid, non-keyword Dart
identifier suitable as a type-name fragment. `mappedNameMember` must be a
valid, non-keyword Dart identifier and must not conflict with generated API
members such as `toMappedMap`.

## Initialization

`init` requires the new settings:

```bash
dart run api_mapping_cli init \
  --app ai_listen \
  --version 1.0.0 \
  --dart-output lib/generated/ai_listen_api.g.dart \
  --class-prefix AiListen \
  --class-suffix RequestParameters \
  --mapped-name-member apiName
```

The existing optional `--template` behavior remains unchanged. When omitted,
the bundled blank `legacy_mapping.csv` is used.

`init` writes all generation settings into `tool/api_mapping/app_contract.yaml`.
Later `sync` and `check` commands read the settings from that file and do not
accept duplicate generation overrides.

## Generated Dart API

For a mapped endpoint name `x7r2` and the configuration above, the generator
produces:

```dart
final class AiListenX7r2RequestParameters {
  const AiListenX7r2RequestParameters({
    required this.p_example,
  });

  static const String apiName = 'x7r2';

  final String p_example;

  Map<String, dynamic> toMappedMap() => {
        'p_example': p_example,
      };
}
```

The class name is:

```text
{classPrefix}{mappedName converted to PascalCase}{classSuffix}
```

The mapped endpoint value is emitted with the generator's existing Dart string
escaping. Original endpoint names and contract names are not added to the
generated Dart source.

If a parameter wire name equals `mappedNameMember`, the generated instance
field uses a deterministic compatibility identifier. `toMappedMap()` continues
to use the unchanged wire name as its Map key.

Class-name collision validation continues to run after applying the configured
prefix and suffix.

## Output Tracking and Cleanup

The tool generates:

```text
tool/api_mapping/generated_output.lock.yaml
```

The lock records the last successfully generated Dart output path:

```yaml
schemaVersion: 1
dartOutput: "lib/generated/ai_listen_api.g.dart"
```

During `sync`:

1. Build and validate every new artifact without modifying the project.
2. Read the previous path from `generated_output.lock.yaml`.
3. If the configured path changed, mark the previous generated Dart file for
   deletion.
4. Atomically write the new artifacts and delete the old path.
5. If any replacement or deletion fails, restore every prior file.

For migration from the existing tool version, if no output lock exists and the
configured output differs from
`lib/api_mapping/generated/endpoint_parameters.g.dart`, the old default path is
treated as the previous generated output and removed when present.

Only paths recorded by the tool or the known legacy default path are deleted.
The tool never scans for and deletes arbitrary `.dart` files.

New generated Dart files include an `api_mapping_cli` ownership marker. Before
deleting a custom tracked path, `sync` verifies that marker and refuses the
operation if the target is not managed by this tool. The known legacy default
path accepts the original generated-code header for migration compatibility.

## Check Behavior

`check` remains read-only. It rebuilds the expected artifact bundle from
`app_contract.yaml` and reports:

- a missing or changed custom Dart output;
- a missing or changed generated-output lock;
- the previously tracked output as unexpected when the configured path changed;
- invalid or escaping configured paths using stable validation failures.

Unrelated files outside tracked generated paths remain outside the check scope.

## Error Handling

Configuration errors use stable `ToolFailure` codes for:

- missing generation configuration;
- empty generation fields;
- invalid Dart identifiers;
- reserved mapped-name member names;
- non-Dart output extensions;
- absolute, traversing, or symlink-escaping output paths.

No project files are modified when parsing, contract loading, mapping,
generation, or path validation fails.

## Testing

Coverage includes:

- schema version 2 configuration parsing and deterministic encoding;
- rejection of missing generation fields and invalid identifiers;
- required `init` options and generated configuration;
- custom prefix, suffix, and mapped-name static member generation;
- mapped endpoint string escaping;
- parameter-field collision with the configured static member;
- custom output path in `sync` and `check`;
- migration cleanup of the old default path;
- custom-to-custom output cleanup through the output lock;
- atomic rollback when a tracked deletion or replacement fails;
- updated golden files, fixtures, integration lifecycle, and README examples.

The final verification gate runs Dart formatting, static analysis, and the full
test suite.
