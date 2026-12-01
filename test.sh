#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SDK=$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || echo "/Library/Developer/CommandLineTools/SDKs/MacOSX13.sdk")
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
BIN="$TMP/tests"

# A new non-UI source file must be added to the list below, or the harness cannot reach it.
swiftc \
  -sdk "$SDK" \
  -target arm64-apple-macos13.0 \
  "$DIR/Sources/Base32.swift" \
  "$DIR/Sources/Import.swift" \
  "$DIR/Sources/QRImport.swift" \
  "$DIR/Sources/Entry.swift" \
  "$DIR/Sources/TOTP.swift" \
  "$DIR/Sources/Store.swift" \
  "$DIR/Sources/AppModel.swift" \
  "$DIR/tests/main.swift" \
  -o "$BIN"

"$BIN"