# Task 2 report — consolidated tracking configuration

## Delivered

- Replaced the unreleased schema-2 app configuration with schema version 1.
- Added shared `appKey`, independently configured Sensors Analytics and backend
  tracking prefixes, Dart output paths, and constant class names.
- Added deterministic Chinese YAML comments for the new developer-editable
  settings.
- Added tracking configuration validation for identifier-safe prefixes, unique
  class names, project-relative `.dart` paths, and all-three-output path
  uniqueness.
- Consolidated the generated-output lock into `outputs.api`, `outputs.sensor`,
  and `outputs.backendTrack` with normalized duplicate-path rejection.
- Updated existing construction sites and test helpers only as required to keep
  the schema-1 model analyzable before the later unified workflow work.

## Verification

- RED observed: `dart test test/config/app_config_codec_test.dart test/config/tracking_generation_config_validator_test.dart test/config/generated_output_lock_codec_test.dart` failed because the new tracking fields, validator, and three-output lock did not yet exist.
- GREEN: focused configuration suite passes (16 tests).
- `dart analyze` passes with no issues.
- `dart test` was run. It currently has 27 failures in old workflow/CLI/lifecycle
  tests that still assert schema-2 configuration or the old single-output-lock
  format. These are expected migration work explicitly assigned to the later
  unified lifecycle tasks; no compile/analyzer failures remain.
