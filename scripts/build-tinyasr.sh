#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TINYASR_DIR="$ROOT_DIR/vendor/tinyasr"

if [[ ! -f "$TINYASR_DIR/Cargo.toml" ]]; then
    echo "error: $TINYASR_DIR/Cargo.toml not found." >&2
    exit 1
fi

echo "==> Building libtinyasr.a..."
cd "$TINYASR_DIR"
RUSTFLAGS="-C embed-bitcode=no" cargo build --release --features c-api --config 'profile.release.lto=false'
ls -lh "$TINYASR_DIR/target/release/libtinyasr.a"
