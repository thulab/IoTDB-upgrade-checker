#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET_SCRIPT="$SCRIPT_DIR/run-1.3x-upgrade-to-2.0.x.x.sh"

if [[ ! -f "$TARGET_SCRIPT" ]]; then
  echo "Target script not found: $TARGET_SCRIPT" >&2
  exit 1
fi

echo "Notice: run-1.3x-upgrade-to-v2.0.9.4.sh is kept for compatibility."
echo "Recommended script: run-1.3x-upgrade-to-2.0.x.x.sh"

if [[ $# -eq 0 ]]; then
  exec bash "$TARGET_SCRIPT"
fi

exec bash "$TARGET_SCRIPT" "$@"
