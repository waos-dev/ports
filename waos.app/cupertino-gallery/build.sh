#!/usr/bin/env bash
set -euo pipefail

WORK_DIR="$1"
STAGE_DIR="$2"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

CARGO_TARGET_DIR="$WORK_DIR/target" \
  cargo build \
    --manifest-path "$SCRIPT_DIR/Cargo.toml" \
    --release \
    --target wasm32-wasip3

mkdir -p "$STAGE_DIR/bin"
cp "$WORK_DIR/target/wasm32-wasip3/release/waos-cupertino-gallery.wasm" "$STAGE_DIR/bin/cupertino-gallery.wasm"
