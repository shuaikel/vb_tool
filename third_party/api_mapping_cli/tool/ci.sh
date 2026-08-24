#!/usr/bin/env bash
set -euo pipefail

dart format --output=none --set-exit-if-changed bin lib test
dart analyze
dart test
