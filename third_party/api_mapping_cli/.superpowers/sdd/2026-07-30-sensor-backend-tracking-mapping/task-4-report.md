# Task 4 report — tracking workbook contracts

## Delivered

- Added typed Sensors identities using the exact `数据类型 + 上报命名` pair;
  `事件属性/app_id` and `用户属性/app_id` remain distinct.
- Added lossless Sensors and backend workbook parsers/renderers on the shared
  OpenXML adapter.
- Validates supported sensor types, required reported names, duplicate
  identities, app-key consistency, and imported local-name uniqueness/spacing.
- Validates backend IDs from the original numeric lexical value, rejecting blank,
  negative, fractional, exponent, and duplicate IDs. Rendering changes only
  App key/local-name cells, retaining reported numeric ID cells.
- Exported the public models and workbook APIs.

## Verification

- RED: `dart test test/xlsx/sensor_mapping_workbook_test.dart test/xlsx/backend_track_mapping_workbook_test.dart` initially failed to compile because the workbook contracts did not exist.
- GREEN: `dart test test/xlsx/sensor_mapping_workbook_test.dart test/xlsx/backend_track_mapping_workbook_test.dart` — 6 tests passed.
- `dart analyze` — no issues found.

## Review repair

- Fixed the review finding that a worksheet `<row>` without a numeric `r`
  attribute was silently skipped. Both parsers now derive the row number from
  cell addresses, reject invalid/inconsistent row references with a stable
  failure, and retain intentionally empty structural rows only when no cell
  reference exists.
- Added regression coverage for a data row whose `<row r>` attribute is absent
  in both supplied-workbook formats. Focused suites now pass 8 tests.

- Follow-up review repair: header-row discovery now also derives row `1` from
  cell references in both the OpenXML sheet selector and the domain header
  parser. Inconsistent cell row references fail deterministically instead of
  producing a `StateError`; rendering likewise finds rows by derived numbers.
- Added missing-header-`r` and cross-row-header regression tests for both
  workbook formats. Focused suites now pass 10 tests.

## Scope

Only Task 4 files were changed; tracking locks/planning/generation and workflow wiring remain for later tasks.
