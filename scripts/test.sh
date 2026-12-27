#!/bin/bash
# Checks the rules the app measures by (speed, double clicks, the wheel, the grades) with made-up mice.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/mouserate-test.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 5 -parse-as-library -D TESTING -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macos13.0" \
  Sources/*.swift tests/Harness.swift tests/Robot.swift -o "$OUT/MouseRateTest"
"$OUT/MouseRateTest" --rules
