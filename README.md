# WaOS Package Ports

Reproducible build recipes for official WaOS packages (`.wapk`) targeting `wasm32-wasip3`.

## Layout

Each port lives under `waos.app/<slug>/` matching its canonical package ID (`waos.app/<slug>`):

```text
waos.app/<slug>/
├── manifest.toml   # Canonical id (`waos.app/<slug>`), metadata, and [components.<cmd>]
├── build.sh        # Builds wasm32-wasip3 component(s) and copies them into $2/bin/
├── test.sh         # Smoke tests installed pkg://<id> against $1 (waos) and $2 (--packages dir)
└── assets/         # Optional icon.png for GUI apps
```

## Verifying a Port Locally

```sh
# Download the prebuilt Linux headless CLI (or point WAOS_BIN at a local waos binary)
curl -fsSL https://waos.app/download/linux | tar -xz
export WAOS_BIN="$PWD/waos"

# Build, pack, index, SHA-256 install, link-probe, and smoke-test one port
./verify.sh waos.app/brush "$WAOS_BIN"
./verify.sh waos.app/ripgrep "$WAOS_BIN"
```

Verified `.wapk` archives and `index.json` are written to `_out/repo/`.

## Incremental Releases

Pushing changes under `waos.app/**` to `main` (or triggering the **Release Ports** workflow manually) rebuilds only the modified or selected ports, reuses unchanged `.wapk` archives from the previous release, runs host-link and smoke verification on all ports against the latest `waos` CLI, and publishes an updated release with `index.json`.
