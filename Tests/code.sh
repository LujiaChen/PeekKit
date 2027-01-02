#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
REPORT="${1:-$ROOT/.build/test-results/Code-Validation.json}"
mkdir -p "$(dirname "$REPORT")"
TEMP="$(mktemp -d "${TMPDIR:-/tmp}/peekkit-code.XXXXXX")"
trap 'rm -rf "$TEMP"' EXIT
xcrun swiftc -O -swift-version 5 -module-cache-path "$TEMP/cache" -parse-as-library "$ROOT/Sources/CodeHighlight.swift" "$ROOT/Sources/CodeDocument.swift" "$ROOT/Sources/NameFilter.swift" "$ROOT/Sources/CodeView.swift" "$ROOT/Tests/CodeTests.swift" -o "$TEMP/tests"
"$TEMP/tests" "$REPORT"
