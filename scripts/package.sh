#!/usr/bin/env bash
# Archive a universal (arm64 + x86_64) macOS app, sign it ad-hoc, verify it,
# and zip it. Requires macOS + Xcode + XcodeGen; CI is the normal runner.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "package.sh: macOS/Xcode is required; push and let CI run instead." >&2
  exit 2
fi

for tool in xcodegen xcodebuild codesign lipo otool plutil ditto; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "package.sh: '$tool' not found in PATH" >&2
    exit 2
  fi
done

PROJECT="MacSwiftUITemplate.xcodeproj"
SCHEME="MacSwiftUITemplate"
APP_NAME="MacSwiftUITemplate"
ARCHIVE="$ROOT/build/$APP_NAME.xcarchive"
APP="$ARCHIVE/Products/Applications/$APP_NAME.app"
ZIP="$ROOT/dist/$APP_NAME-universal.zip"

xcodegen generate
rm -rf "$ARCHIVE" "$ZIP"
mkdir -p "$ROOT/build" "$ROOT/dist"

echo "package: archive universal ($APP_NAME)"
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO

test -d "$APP" || { echo "package.sh: missing $APP" >&2; exit 1; }

echo "package: ad-hoc sign"
codesign --force --sign - --timestamp=none "$APP"

echo "package: verify"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

MIN_SYSTEM="$(plutil -extract LSMinimumSystemVersion raw -o - "$APP/Contents/Info.plist")"
test "$MIN_SYSTEM" = "13.0" || { echo "package.sh: unexpected LSMinimumSystemVersion '$MIN_SYSTEM'" >&2; exit 1; }

ARCHS="$(lipo -archs "$APP/Contents/MacOS/$APP_NAME")"
echo "  archs=$ARCHS"
case " $ARCHS " in
  *" arm64 "*) ;;
  *) echo "package.sh: missing arm64 slice" >&2; exit 1 ;;
esac
case " $ARCHS " in
  *" x86_64 "*) ;;
  *) echo "package.sh: missing x86_64 slice" >&2; exit 1 ;;
esac

MINOS="$(otool -l "$APP/Contents/MacOS/$APP_NAME" | awk '/LC_BUILD_VERSION/{flag=1} flag && /minos/{print $2; exit}')"
test "$MINOS" = "13.0" || { echo "package.sh: unexpected Mach-O minos '$MINOS'" >&2; exit 1; }

codesign --verify --deep --strict --verbose=2 "$APP"

echo "package: zip"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "package: PASS — $ZIP"
