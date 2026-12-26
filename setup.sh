#!/bin/bash
# Fetches what build.sh and Jarvis need, all free: ONNX Runtime and MLX's shaders (vendor/), the voice (385 MB), the listening model (1.6 GB) and the chat model (5.2 GB).
set -e
cd "$(dirname "$0")"
HOME_DIR="$HOME/Library/Application Support/Jarvis" T=$(mktemp -d)
get() { mkdir -p "$(dirname "$2")"; [ -s "$2" ] || { curl -fL --retry 9 --progress-bar -C - -o "$2.part" "$1"; mv "$2.part" "$2"; }; }
if [ ! -d vendor/onnxruntime/lib ]; then
  get https://github.com/microsoft/onnxruntime/releases/download/v1.32.0/onnxruntime-osx-arm64-1.32.0.tgz "$T/ort.tgz"
  echo "8ddca23f532b9d4fbb279ba9b08dab6c0ac94fdc9aec2eb44a1db7049216c043  $T/ort.tgz" | shasum -a 256 -c -
  mkdir -p vendor/onnxruntime/lib; tar xzf "$T/ort.tgz" -C "$T"; cp -R "$T"/onnxruntime-*/include "$T"/onnxruntime-*/LICENSE vendor/onnxruntime/
  cp -L "$T"/onnxruntime-*/lib/libonnxruntime.dylib vendor/onnxruntime/lib/libonnxruntime.1.dylib; ln -s libonnxruntime.1.dylib vendor/onnxruntime/lib/libonnxruntime.dylib
fi
if [ ! -f vendor/mlx/mlx.metallib ]; then # must match the MLX version inside mlx-swift (0.32.5)
  python3 -m pip download -q --no-deps --only-binary :all: --platform macosx_26_0_arm64 -d "$T" mlx-metal==0.32.5; mkdir -p vendor/mlx; unzip -qo -j "$T"/*.whl "*/mlx.metallib" -d vendor/mlx
fi
V=https://huggingface.co/Supertone/supertonic-3/resolve/main
for f in duration_predictor.onnx text_encoder.onnx vector_estimator.onnx vocoder.onnx unicode_indexer.json; do get "$V/onnx/$f" "$HOME_DIR/voice/$f"; done
get "$V/voice_styles/M3.json" "$HOME_DIR/voice/M3.json"; get "$V/LICENSE" "$HOME_DIR/voice/LICENSE"
M=https://huggingface.co/mlx-community/gemma-4-e4b-it-4bit/resolve/main
for f in config.json generation_config.json processor_config.json tokenizer_config.json tokenizer.json chat_template.jinja model.safetensors.index.json model.safetensors; do get "$M/$f" "$HOME_DIR/model/$f"; done
H=https://huggingface.co/mlx-community/Qwen3-ASR-1.7B-4bit/resolve/main
for f in vocab.json merges.txt model.safetensors; do get "$H/$f" "$HOME_DIR/hearing/$f"; done
# GitHub's own command line tool (MIT), so that he can tell you about your GitHub. Yours is used when you have it.
if ! command -v gh >/dev/null && [ ! -x "$HOME_DIR/gh" ]; then
  get https://github.com/cli/cli/releases/download/v2.107.0/gh_2.107.0_macOS_arm64.zip "$T/gh.zip"
  echo "91e143fc21df77ec3130b7e68711f71075dd6aae330296f25fc8819a2f574fbe  $T/gh.zip" | shasum -a 256 -c -
  unzip -qo -j "$T/gh.zip" "*/bin/gh" -d "$HOME_DIR"; chmod +x "$HOME_DIR/gh"
fi
# Two free scanners for "is my code safe?": Gitleaks (MIT) for leaked keys, OSV-Scanner (Apache 2.0) for unsafe packages.
if [ ! -x "$HOME_DIR/gitleaks" ]; then
  get https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_darwin_arm64.tar.gz "$T/gitleaks.tgz"
  echo "b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5  $T/gitleaks.tgz" | shasum -a 256 -c -; tar xzf "$T/gitleaks.tgz" -C "$HOME_DIR" gitleaks
fi
if [ ! -x "$HOME_DIR/osv-scanner" ]; then
  get https://github.com/google/osv-scanner/releases/download/v2.8.1/osv-scanner_darwin_arm64 "$T/osv-scanner"
  echo "93c32a5854767fe0d99a5065ee082d9d9f62a20499b3dae2d0d7d21e62d84fe5  $T/osv-scanner" | shasum -a 256 -c -; mv "$T/osv-scanner" "$HOME_DIR/osv-scanner"; chmod +x "$HOME_DIR/osv-scanner"
fi
echo "Ready. Now: ./build.sh run"
