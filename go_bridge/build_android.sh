#!/usr/bin/env bash
set -euo pipefail

# Compiles the Go Teleport bridge into an Android AAR library for Flutter.
# Prerequisites:
#   - Go 1.24+
#   - gomobile (`go install golang.org/x/mobile/cmd/gomobile@latest && gomobile init`)
#   - Android SDK + NDK (ANDROID_HOME and ANDROID_NDK_HOME set)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
OUT_DIR="$ROOT_DIR/android/app/libs"

mkdir -p "$OUT_DIR"

cd "$SCRIPT_DIR"
go mod tidy
gomobile bind \
  -v \
  -androidapi 24 \
  -target=android/arm64,android/amd64 \
  -o "$OUT_DIR/teleport_bridge.aar" \
  .

echo "Built $OUT_DIR/teleport_bridge.aar"
