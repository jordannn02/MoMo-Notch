#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
if [[ ! -d "${TMPDIR:-/tmp}" ]]; then export TMPDIR=/tmp; fi
fixture_dir="$(mktemp -d "${TMPDIR:-/tmp}/momo-native-fixture.XXXXXX")"
trap 'rm -rf "$fixture_dir"' EXIT
python3 docs/verification/click-delivery-0.1.6/generate-native-fixture.py
swiftc -parse-as-library \
  docs/verification/click-delivery-0.1.6/ProductionTransitions.swift \
  docs/verification/click-delivery-0.1.6/ProductionHosting.swift \
  docs/verification/click-delivery-0.1.6/NativeEventHarness.swift \
  -o "$fixture_dir/native-events"
"$fixture_dir/native-events" > docs/verification/click-delivery-0.1.6/native-events.log
cat docs/verification/click-delivery-0.1.6/native-events.log
