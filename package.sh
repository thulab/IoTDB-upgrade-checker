#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUNDLE_NAME="version_upgrade"
DIST_DIR="$SCRIPT_DIR/dist"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
ARCHIVE_NAME="${BUNDLE_NAME}_${TIMESTAMP}.tar.gz"
ARCHIVE_PATH="$DIST_DIR/$ARCHIVE_NAME"
TEMP_ROOT="$DIST_DIR/.build_${TIMESTAMP}"
PACKAGE_ROOT="$TEMP_ROOT/$BUNDLE_NAME"

REQUIRED_FILES=(
  "invoke-upgrade-verify.sh"
  "run-1.3x-upgrade-to-2.0.x.x.sh"
  "run-2.0x-upgrade-to-2.0.x.x.sh"
  "run-1.3x-upgrade-to-v2.0.9.4.sh"
  "run-2.0x-upgrade-to-v2.0.9.4.sh"
  "upgrade.conf"
  "upgrade-1.3-to-2.0.x.x.conf"
  "upgrade-2.0-to-2.0.x.x.conf"
  "validation-1.3-to-2.0.x.x.sql"
  "validation-2.0-to-2.0.x.x.sql"
  "expected-1.3-to-2.0.x.x.tsv"
  "expected-2.0-to-2.0.x.x.tsv"
  "README.md"
)

log() {
  printf '%s\n' "$*"
}

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

require_command() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || fail "Required command not found: $cmd"
}

cleanup() {
  rm -rf "$TEMP_ROOT"
}

trap cleanup EXIT

require_command tar
require_command cp
require_command mkdir
require_command chmod

mkdir -p "$DIST_DIR"
mkdir -p "$PACKAGE_ROOT"

for file_name in "${REQUIRED_FILES[@]}"; do
  if [[ ! -f "$SCRIPT_DIR/$file_name" ]]; then
    fail "Required file not found: $SCRIPT_DIR/$file_name"
  fi
done

for file_name in "${REQUIRED_FILES[@]}"; do
  cp "$SCRIPT_DIR/$file_name" "$PACKAGE_ROOT/$file_name"
done

chmod +x \
  "$PACKAGE_ROOT/invoke-upgrade-verify.sh" \
  "$PACKAGE_ROOT/run-1.3x-upgrade-to-2.0.x.x.sh" \
  "$PACKAGE_ROOT/run-2.0x-upgrade-to-2.0.x.x.sh" \
  "$PACKAGE_ROOT/run-1.3x-upgrade-to-v2.0.9.4.sh" \
  "$PACKAGE_ROOT/run-2.0x-upgrade-to-v2.0.9.4.sh"

tar -czf "$ARCHIVE_PATH" -C "$TEMP_ROOT" "$BUNDLE_NAME"

log "Package created: $ARCHIVE_PATH"
log "Package content root: $BUNDLE_NAME/"
