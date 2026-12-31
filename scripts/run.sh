#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/dist/Speak.app"

if [[ ! -d "$APP_BUNDLE" || "${1:-}" == "--rebuild" ]]; then
    "$ROOT_DIR/scripts/build-app.sh"
fi

pkill -x Speak 2>/dev/null || true
sleep 0.2
open "$APP_BUNDLE"
echo "Launched $APP_BUNDLE (check your macOS menu bar for the waveform icon)."
