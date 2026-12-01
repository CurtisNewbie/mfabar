#!/bin/bash
set -euo pipefail

# A new Swift file must be added to the swiftc list below. There is no module to pick it up, so a
# file left off the list is silently not compiled.
DIR="$(cd "$(dirname "$0")" && pwd)"
SDK=$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || echo "/Library/Developer/CommandLineTools/SDKs/MacOSX13.sdk")
SRC="$DIR/Sources"
OUT="$DIR/build"
APP="$OUT/mfabar.app"
DEST="$HOME/Applications"

echo "Building mfabar..."
mkdir -p "$OUT"
swiftc \
  -sdk "$SDK" \
  -target arm64-apple-macos13.0 \
  "$SRC/Base32.swift" \
  "$SRC/Import.swift" \
  "$SRC/QRImport.swift" \
  "$SRC/Entry.swift" \
  "$SRC/TOTP.swift" \
  "$SRC/Store.swift" \
  "$SRC/AppModel.swift" \
  "$SRC/AddEntryView.swift" \
  "$SRC/PopoverView.swift" \
  "$SRC/EntryRow.swift" \
  "$SRC/AppDelegate.swift" \
  "$SRC/main.swift" \
  -framework AppKit \
  -framework SwiftUI \
  -o "$OUT/mfabar"

echo "Bundling mfabar.app..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$OUT/mfabar" "$APP/Contents/MacOS/mfabar"
cp "$DIR/Info.plist" "$APP/Contents/Info.plist"

echo "Installing to $DEST..."
mkdir -p "$DEST"
rm -rf "$DEST/mfabar.app"
cp -R "$APP" "$DEST/"

echo "Done: $APP"
echo "Installed: $DEST/mfabar.app"
echo "Opening $DEST/mfabar.app"
# open() only activates an already-running instance; quit it so the new build loads.
pkill -x mfabar 2>/dev/null || true
sleep 0.3
open "$DEST/mfabar.app"