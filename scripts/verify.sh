#!/usr/bin/env bash
# Generate the Xcode project and run the quick verification gate.
# Requires macOS + Xcode + XcodeGen; GitHub Actions is the normal runner.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "verify.sh: macOS/Xcode is required; push and let CI run instead." >&2
  exit 2
fi

for tool in xcodegen swift xcodebuild; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "verify.sh: '$tool' not found in PATH" >&2
    exit 2
  fi
done

echo "verify: generate Xcode project"
xcodegen generate

echo "verify: AppCore tests"
(cd Core && swift test)

echo "verify: build app ($(uname -m))"
xcodebuild build \
  -project MacSwiftUITemplate.xcodeproj \
  -scheme MacSwiftUITemplate \
  -configuration Debug \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$ROOT/.build/xcode-derived-data" \
  CODE_SIGNING_ALLOWED=NO
