#!/bin/bash
# Builds build/Ultron.app. "./build.sh run" also (re)starts it.
set -e
cd "$(dirname "$0")"
# The classic build system leaves MLX's shaders alone, so Xcode's 700 MB Metal compiler is not needed: vendor/mlx has them ready-made.
swift build --build-system native -c release 2>&1 | grep -E "error|Build comp" || true
APP=build/Ultron.app BIN=.build/arm64-apple-macosx/release
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"
cp "$BIN/Ultron" "$APP/Contents/MacOS/"; cp Info.plist "$APP/Contents/"
cp vendor/onnxruntime/lib/libonnxruntime.1.dylib "$APP/Contents/Frameworks/"
cp -R Wukong "$APP/Contents/Resources/"
cp vendor/mlx/mlx.metallib "$APP/Contents/Resources/"; ln -s ../Resources/mlx.metallib "$APP/Contents/MacOS/mlx.metallib"
# certificate.sh's certificate when there is one: then macOS sees every build as the same app. Without it, permissions are asked for again.
S="$HOME/Library/Application Support/Jarvis/signing" ID=(-)
if [ -f "$S/jarvis.keychain-db" ]; then security unlock-keychain -p "$(cat "$S/password")" "$S/jarvis.keychain-db"; ID=("Jarvis Local Signing" --keychain "$S/jarvis.keychain-db"); fi
for f in "$APP/Contents/Frameworks/libonnxruntime.1.dylib" "$APP"; do codesign --force --sign "${ID[@]}" "$f" 2>&1 | grep -v "replacing existing" || true; done
codesign --verify --deep --strict "$APP"
[ "$1" = run ] && { pkill -x Ultron || true; sleep 0.5; open "$APP"; } || true
