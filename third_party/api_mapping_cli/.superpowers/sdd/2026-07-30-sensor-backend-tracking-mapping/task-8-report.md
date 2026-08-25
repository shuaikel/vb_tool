# Task 8 report — unified sync and check

## Delivered

- `SyncWorkflow.build` now composes API, Sensors Analytics, and backend
  tracking plans without writing to the consumer project.
- The artifact bundle contains three locks, three Dart files, three review
  documents, the API CSV, one consolidated output lock, and two binary XLSX
  outputs.
- Sync validates historic API/track mappings before the single atomic writer
  call, and only cleans changed generated Dart destinations carrying the two
  generator markers.
- Check compares the complete text/binary artifact bundle and reports stale
  previous destinations through `deletePaths` without writing.
- Added a reusable schema-1 tracking consumer fixture and focused workflow
  coverage for deterministic builds, empty app keys, history drift, safe
  cleanup, binary drift, missing XLSX output, and stale Dart paths.

## Verification

```text
dart analyze
No issues found!

dart test test/workflow/sync_workflow_test.dart test/workflow/check_workflow_test.dart test/io/atomic_file_set_writer_test.dart test/config/generated_output_lock_codec_test.dart
26 tests passed.

git diff --check
passed
```

## Review follow-up

- Restored `TrackingMarkdownGenerator` historical sections to the established
  `retained*` semantics. `SyncWorkflow` now supplies a documentation-specific
  plan whose retained entries are only identities no longer active in the
  template, preserving both the golden output contract and deterministic
  generated documentation across sync/check.
- Re-ran the two tracking Markdown golden tests plus the focused workflow,
  atomic-writer, and output-lock suites: 28 tests passed; `dart analyze` is
  clean.
