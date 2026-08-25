# Final OpenXML and Tracking Fix Report

## Scope

Fixed only the three Important findings from the final review:

1. deterministic XLSX rebuilding emitted corrupt deflated directory entries;
2. backend tracking parsed text-form event IDs from `lexicalValue` instead of
   their decoded text;
3. string insertion could not find a target row when the row omitted `row@r`
   even though its number had already been inferred from cell references.

## TDD evidence

Added regression tests before changing production code and ran:

```text
dart test test/xlsx/open_xml_workbook_test.dart test/xlsx/backend_track_mapping_workbook_test.dart
```

The RED run failed in exactly three places:

- strict `unzip -t` returned exit code 2 with
  `invalid compressed data to inflate` for directory entries;
- inline-string backend ID parsing threw
  `backend_track_workbook.report_event_id.invalid`;
- inserting `A2` into a row without `row@r` threw
  `Target row does not exist`.

After the minimal implementation changes, the same focused run passed all 13
tests.

## Implementation

- Directory entries are rebuilt as zero-byte archive entries marked
  `isFile = false` with `CompressionType.none`. This preserves their original
  order and directory identity while producing a standards-valid ZIP stream.
- Backend event IDs use exact numeric `lexicalValue` only for numeric/default
  cells and decoded `text` for shared-string, inline-string, and string cells.
  The existing digit-only regular expression still rejects blank, negative,
  fractional, and exponent forms.
- Raw worksheet patching now locates rows by their declared `row@r` or, when
  absent, by the single row number inferred from the contained cell
  references.

## Verification

Passed:

```text
dart format lib/src/xlsx/open_xml_workbook.dart \
  lib/src/xlsx/backend_track_mapping_workbook.dart \
  test/xlsx/open_xml_workbook_test.dart \
  test/xlsx/backend_track_mapping_workbook_test.dart

dart analyze
# No issues found!

dart test test/xlsx \
  test/workflow/sync_workflow_test.dart \
  test/workflow/check_workflow_test.dart \
  test/integration/lifecycle_test.dart
# 28 tests passed
```

Generated both populated workbooks through the real CLI in a temporary
consumer project, then ran strict ZIP validation:

```text
unzip -t tool/api_mapping/full_sensor_mapping.xlsx
# No errors detected in compressed data

unzip -t tool/api_mapping/full_backend_track_mapping.xlsx
# No errors detected in compressed data
```

`git diff --check` also completed without output.

