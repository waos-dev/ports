#!/usr/bin/env bash
# End-to-end verification harness for one WaOS port recipe under <id>/.
#
# Usage:
#   ./verify.sh <package-id> [path-to-waos-bin]
#   ./verify.sh --check-only <package-id> <wapk-file> [path-to-waos-bin]
#
# Full mode:
#   1. Runs <id>/build.sh <work-dir> <stage-dir> to build wasm32-wasip3 component(s)
#   2. Copies <id>/manifest.toml (and optional assets/) and packs _out/repo/<id>-<version>.wapk
#   3. Generates _out/repo/index.json via `waos repo index`
#   4. Installs <id> from _out/repo into a clean temporary package store (SHA-256 verified)
#   5. Probes every installed .wasm binary against the host and runs <id>/test.sh
#
# Check-only mode:
#   Copies a prebuilt .wapk into _out/repo/ and runs steps 3-5 without rebuilding.
set -euo pipefail

CHECK_ONLY=0
if [ "${1:-}" = "--check-only" ]; then
  CHECK_ONLY=1
  shift
fi

if [ "$CHECK_ONLY" -eq 1 ]; then
  if [ "$#" -lt 2 ]; then
    echo "usage: $0 --check-only <package-id> <wapk-file> [waos-bin]" >&2
    exit 2
  fi
  PORT_ID="$1"
  PREBUILT_WAPK="$2"
  WAOS_BIN="${3:-${WAOS_BIN:-$(command -v waos || true)}}"
else
  if [ "$#" -lt 1 ]; then
    echo "usage: $0 <package-id> [waos-bin]" >&2
    exit 2
  fi
  PORT_ID="$1"
  WAOS_BIN="${2:-${WAOS_BIN:-$(command -v waos || true)}}"
fi

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
PORT_DIR="$ROOT_DIR/$PORT_ID"

if [ ! -d "$PORT_DIR" ]; then
  echo "error: port directory not found: $PORT_DIR" >&2
  exit 1
fi
if [ -z "$WAOS_BIN" ] || [ ! -x "$WAOS_BIN" ]; then
  echo "error: waos binary not found or not executable: ${WAOS_BIN:-<unset>}" >&2
  exit 1
fi

WORK_DIR="$ROOT_DIR/_work/$PORT_ID"
OUT_DIR="$ROOT_DIR/_out/repo"
STAGE_DIR="$(mktemp -d)"
TEST_PKGS="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR" "$TEST_PKGS"' EXIT

mkdir -p "$WORK_DIR" "$OUT_DIR"

VERSION="$(sed -n 's/^version[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$PORT_DIR/manifest.toml" | head -n 1)"
WAPK_STEM="${PORT_ID//\//-}"
WAPK_NAME="${WAPK_STEM}${VERSION:+-$VERSION}.wapk"

if [ "$CHECK_ONLY" -eq 1 ]; then
  if [ ! -f "$PREBUILT_WAPK" ]; then
    echo "error: prebuilt wapk not found: $PREBUILT_WAPK" >&2
    exit 1
  fi
  echo "==> [1/3] Reusing prebuilt $WAPK_NAME"
  if [ ! "$PREBUILT_WAPK" -ef "$OUT_DIR/$WAPK_NAME" ]; then
    cp "$PREBUILT_WAPK" "$OUT_DIR/$WAPK_NAME"
  fi
else
  echo "==> [1/5] Building $PORT_ID"
  bash "$PORT_DIR/build.sh" "$WORK_DIR" "$STAGE_DIR"

  echo "==> [2/5] Packing $WAPK_NAME"
  cp "$PORT_DIR/manifest.toml" "$STAGE_DIR/manifest.toml"
  if [ -d "$PORT_DIR/assets" ]; then
    cp -R "$PORT_DIR/assets" "$STAGE_DIR/assets"
  fi
  "$WAOS_BIN" pack "$STAGE_DIR" -o "$OUT_DIR/$WAPK_NAME"
fi

echo "==> Indexing $OUT_DIR"
"$WAOS_BIN" repo index "$OUT_DIR"

echo "==> Installing $PORT_ID from local source into isolated store"
"$WAOS_BIN" install "$PORT_ID" --source "$OUT_DIR" --packages "$TEST_PKGS"
"$WAOS_BIN" list --packages "$TEST_PKGS"

echo "==> Checking imports and running smoke tests for $PORT_ID"
# Probe each installed binary once, even when several commands share it or test.sh only checks assets.
# A guest exit (including unsupported --help) proves linking succeeded. Window apps can
# also trap when they request a GPU on a headless host. Link failures have no guest status.
for installed in "$TEST_PKGS/$PORT_ID"/bin/*.wasm; do
  if [ "$CHECK_ONLY" -eq 0 ]; then
    cmp "$STAGE_DIR/bin/${installed##*/}" "$installed"
  fi
  if ! "$WAOS_BIN" run --verbose --packages "$TEST_PKGS" "$installed" -- --help \
      </dev/null >/dev/null 2>"$STAGE_DIR/run.log"; then
    if grep -q '^\[waos\] `.*` exited with code ' "$STAGE_DIR/run.log"; then
      continue
    fi
    if grep -q '^presentation *= *"window"' "$PORT_DIR/manifest.toml" &&
        grep -q '^\[waos\] `.*` crashed:' "$STAGE_DIR/run.log"; then
      echo "warning: ${installed##*/} linked but crashed on the headless host" >&2
      continue
    fi
    cat "$STAGE_DIR/run.log" >&2
    exit 1
  fi
done
bash "$PORT_DIR/test.sh" "$WAOS_BIN" "$TEST_PKGS"

echo "OK: $PORT_ID verified -> $OUT_DIR/$WAPK_NAME"
