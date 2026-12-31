#!/bin/bash
# Regenerates the LanGuard demo from scratch: compile kit + stubs + scene + the app's real package sources, render frames offscreen
# (no window is ever shown, nothing is clicked or captured, the installed app and its helper are never launched, no network
# command runs), encode. One command: ./render.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
KIT="${KIT:-$HERE}"; [ -f "$KIT/DemoKit.swift" ] || KIT="$HERE/../kit"          # repo: kit is vendored next to this file
APP="${APP_SRC:-$HERE/../..}"                                                   # repo: docs/demo -> repo root
GIF="${GIF:-$HERE/../demo.gif}"                                                 # repo: docs/demo.gif
BUILD="${BUILD:-${TMPDIR:-/tmp}/languard-demo}"                                 # never inside the repo (hundreds of MB of frames)
mkdir -p "$BUILD"
# The shared look at the version Package.resolved pins, then the app's own sources.
PKG="$APP/LanGuardPackage"
swift package --package-path "$PKG" --scratch-path "$BUILD/swift" resolve
[ -f "$BUILD/libPadinaDesignSystem.a" ] && [ "$BUILD/libPadinaDesignSystem.a" -nt "$PKG/Package.resolved" ] ||
  "$BUILD/swift/checkouts/PadinaDesignSystem/Scripts/build-module.sh" "$BUILD"
SPARKLE="$BUILD/swift/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64"
perl -e 'alarm shift; exec @ARGV' 600 swiftc -swift-version 5 -parse-as-library -O -I "$BUILD" -F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker "$SPARKLE" -L "$BUILD" -lPadinaDesignSystem -o "$BUILD/demo" \
  "$KIT/DemoKit.swift" "$HERE/stubs.swift" "$HERE/scene.swift" "$PKG"/Sources/LanGuardFeature/*.swift
rm -rf "$BUILD/frames"
LANGUARD_ICON="$APP/LanGuard/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" \
  perl -e 'alarm shift; exec @ARGV' 600 "$BUILD/demo" "$BUILD/frames" 30 -AppleLocale en_US -AppleLanguages "(en)"
POSTER=${POSTER:-135}  # t = 4.5 s: panel open (scene 2, 1.9 s in), pointer on Switch to Wi-Fi (Safe Unplug), caption settled
"$KIT/encode.sh" "$BUILD/frames" "$GIF" "${MP4:-}" "${WEBP:-}" "${POSTER:-}"
rm -rf "$BUILD/frames"                                                            # only after a successful encode (set -e)
