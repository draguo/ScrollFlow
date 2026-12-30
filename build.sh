#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=13.0
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/target}"
dest="${1:-$PWD/dist}"
mkdir -p "$dest"
dest="$(cd "$dest" && pwd)"
app="$dest/ScrollFlow.app"
assets="$CARGO_TARGET_DIR/icons"
mkdir -p "$assets/ScrollFlow.iconset" "$app/Contents/MacOS" "$app/Contents/Resources"
cargo build --offline --locked --release
if [[ ! -s "$assets/ScrollFlow.icns" || assets/Icons.m -nt "$assets/ScrollFlow.icns" ]]; then
xcrun clang -Os -fobjc-arc -framework AppKit -framework CoreGraphics assets/Icons.m -o "$assets/draw"
(cd "$assets" && ./draw && iconutil -c icns ScrollFlow.iconset)
fi
cp "$assets"/Mark.png "$assets"/Mark@2x.png "$assets/ScrollFlow.icns" "$app/Contents/Resources/"
cp Info.plist "$app/Contents/Info.plist"
cp "$CARGO_TARGET_DIR/release/ScrollFlow" "$app/Contents/MacOS/ScrollFlow"
codesign --force --sign - --identifier local.scrollflow.ScrollFlow "$app"
codesign --verify --strict --verbose "$app"
echo "$app"
