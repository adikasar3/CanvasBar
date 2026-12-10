#!/bin/bash
# Rebuilds the menu bar logos from scripts/logo-sources/*.png.
#   ./scripts/make_logos.sh
# To add a school: put a transparent PNG at scripts/logo-sources/<id>.png,
# add a line below, then add a matching case to SchoolLogo.swift.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="scripts/logo-sources"
OUT="CanvasBar/Assets.xcassets/Logos"
TOOL="$(mktemp -d)/make_logo"

swiftc -O scripts/make_logo.swift -o "$TOOL"
mkdir -p "$OUT"
printf '{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' > "$OUT/Contents.json"

# id            extra options
"$TOOL" "$SRC/washington.png" washington "$OUT" --mono 3E3A5F C5B4E3
"$TOOL" "$SRC/stanford.png"   stanford   "$OUT"
"$TOOL" "$SRC/berkeley.png"   berkeley   "$OUT"
"$TOOL" "$SRC/ucla.png"       ucla       "$OUT"
"$TOOL" "$SRC/michigan.png"   michigan   "$OUT"
"$TOOL" "$SRC/harvard.png"    harvard    "$OUT"
"$TOOL" "$SRC/mit.png"        mit        "$OUT"
"$TOOL" "$SRC/yale.png"       yale       "$OUT"

rm -rf "$(dirname "$TOOL")"
echo "Logos written to $OUT"
