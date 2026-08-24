# Changelog

## Unreleased

- Upgraded all bundled endpoint contracts to schema version 2 with Swagger response parameters.
- Added response parameter aliases to mapping locks, CSV output, Dart mappings, and Markdown documentation.
- Made every generated request and response contract parameter optional.
- Added a repeatable full Swagger contract synchronization tool.
- Added recursive Swagger request-object parameter extraction for nested mappings.
- Made CSV generation append locked fields missing from older project templates.
- Consolidated the pre-adoption configuration as schema version 1.
- Added Sensors Analytics and backend tracking XLSX mappings.
- Added configurable tracking Dart constant paths, prefixes, and class names.
- Added append-only tracking locks and deterministic binary XLSX output.
- Added unified `sync` / read-only `check` drift detection across all mappings.

## 0.1.0

- Added `init`, `sync`, and read-only `check` commands.
- Added validated, versioned public endpoint contracts.
- Added stable per-App parameter aliases backed by an append-only lock file.
- Added generated typed Dart parameter models and Markdown mapping references.
- Added complete cumulative CSV export for backend overwrite imports.
