#!/bin/bash
# Builds build/FreeDot.app. Usage: scripts/build.sh [debug|check|release]
# "check" is optimized like the real app but keeps the self-test, so it catches
# bugs that only show up in release builds.
# Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"; MODE="${1:-release}"; OBJ="$ROOT/build/obj-$MODE"; APP="$ROOT/build/FreeDot.app"
if [ "$MODE" != release ]; then APP="$ROOT/build/$MODE/FreeDot.app"; fi
mkdir -p "$OBJ"
SOURCES=(Sources/*/*.swift)
ARCH="$(uname -m)"
FLAGS=(-swift-version 5 -target "$ARCH-apple-macos14.0" -module-name FreeDot -module-cache-path "$ROOT/build/modules" -parse-as-library)
if [ "$MODE" = debug ]; then FLAGS+=(-Onone -D DEBUG -incremental); else FLAGS+=(-O -whole-module-optimization -num-threads 8 -file-prefix-map "$ROOT=." -enable-upcoming-feature ConciseMagicFile); fi
if [ "$MODE" = check ]; then FLAGS+=(-D DEBUG); fi

# Some Command Line Tools upgrades leave a stale module.modulemap next to
# bridging.modulemap, which breaks every Swift build ("redefinition of module
# 'SwiftBridging'"). Hide it for this build only instead of editing system files.
INC=/Library/Developer/CommandLineTools/usr/include/swift
if [ "$(xcode-select -p)" = /Library/Developer/CommandLineTools ] && [ -f "$INC/module.modulemap" ] && [ -f "$INC/bridging.modulemap" ]; then
  : > "$ROOT/build/empty.modulemap"
  cat > "$ROOT/build/overlay.yaml" <<Y
{"version":0,"case-sensitive":"false","roots":[{"type":"directory","name":"$INC","contents":[{"type":"file","name":"module.modulemap","external-contents":"$ROOT/build/empty.modulemap"}]}]}
Y
  FLAGS+=(-vfsoverlay "$ROOT/build/overlay.yaml" -Xcc -ivfsoverlay -Xcc "$ROOT/build/overlay.yaml")
fi

# The helper and the app do not depend on each other, so build them together.
ARCHS=(-arch "$ARCH"); [ "$ARCH" = arm64 ] && ARCHS+=(-arch arm64e)
clang -dynamiclib -fobjc-arc -O2 "${ARCHS[@]}" -mmacosx-version-min=14.0 -install_name @rpath/libNowPlaying.dylib -framework Foundation Adapter/NowPlaying.m -o "$OBJ/libNowPlaying.dylib" &
HELPER=$!
if [ "$MODE" = debug ]; then
  { echo "{\"\":{\"swift-dependencies\":\"$OBJ/main.swiftdeps\"}"
    for f in "${SOURCES[@]}"; do b="$(basename "$f" .swift)"; echo ",\"$f\":{\"object\":\"$OBJ/$b.o\",\"swift-dependencies\":\"$OBJ/$b.swiftdeps\"}"; done; echo "}"; } > "$OBJ/map.json"
  FLAGS+=(-output-file-map "$OBJ/map.json" -j8)
fi
swiftc "${FLAGS[@]}" "${SOURCES[@]}" -o "$OBJ/FreeDot"
wait $HELPER

[ "$MODE" = release ] && strip -x "$OBJ/FreeDot" "$OBJ/libNowPlaying.dylib" 2>/dev/null
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$OBJ/FreeDot" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Adapter/nowplaying.pl "$OBJ/libNowPlaying.dylib" "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp Resources/Dot.png "$APP/Contents/Resources/"
# The hardened runtime stops other programs from loading code into FreeDot and
# borrowing its permissions.
IDENTITY="${FREEDOT_SIGN_IDENTITY:--}"
codesign --force -s "$IDENTITY" "$APP/Contents/Resources/libNowPlaying.dylib" 2>/dev/null
codesign --force --options runtime --entitlements Resources/FreeDot.entitlements -s "$IDENTITY" "$APP" 2>/dev/null
# Build paths contain the account name of whoever built the app. Never ship one.
if [ "$MODE" = release ] && LC_ALL=C grep -rqaF -e "$HOME" -e "/Users/$(id -un)" "$APP"; then
  echo "error: the app contains your home folder path" >&2; exit 1
fi
echo "Built $APP"
