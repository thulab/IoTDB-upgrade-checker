#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MAIN_SCRIPT="$SCRIPT_DIR/invoke-upgrade-verify.sh"
DEFAULT_CONFIG="$SCRIPT_DIR/upgrade-1.3-to-2.0.x.x.conf"

if [[ ! -f "$MAIN_SCRIPT" ]]; then
  echo "Main script not found: $MAIN_SCRIPT" >&2
  exit 1
fi

if [[ $# -eq 0 ]]; then
  exec bash "$MAIN_SCRIPT" --config "$DEFAULT_CONFIG"
fi

exec bash "$MAIN_SCRIPT" "$@"
