#!/usr/bin/env bash

set -euo pipefail

TARGET_HOME=""
DATA_BACKUP_DIR=""
ACTIVATION_BACKUP_DIR=""
TARGET_HOST="127.0.0.1"
TARGET_PORT="6667"
TARGET_USER="root"
TARGET_PASSWORD=""
SQL_DIALECT="tree"
VALIDATION_SQL_FILE=""
EXPECTED_VALUES_FILE=""
STARTUP_TIMEOUT_SEC="180"
SHUTDOWN_TIMEOUT_SEC="60"
OUTPUT_ROOT=""
KEEP_TARGET_RUNNING="false"
CONFIG_FILE=""
CONFIG_DIR=""
TCP_PROBE_MODE=""
RUN_CWD="$(pwd)"
FAILURE_TYPE=""
FAILED_SQL=""

usage() {
  cat <<'EOF'
Usage:
  invoke-upgrade-verify.sh
    [--config <path>]
    --target-home <path>
    --data-backup-dir <path>
    --activation-backup-dir <path>
    [--target-host <host>]
    [--target-port <port>]
    [--target-user <user>]
    [--target-password <password>]
    [--sql-dialect tree|table]
    --validation-sql-file <path>
    --expected-values-file <path>
    [--startup-timeout-sec <seconds>]
    [--shutdown-timeout-sec <seconds>]
    [--output-root <path>]
    [--keep-target-running]
EOF
}

log() {
  printf '%s\n' "$*"
}

warn() {
  printf '%s\n' "$*" >&2
}

fail() {
  FAILURE_TYPE="${FAILURE_TYPE:-GENERAL_ERROR}"
  printf '%s\n' "$*" >&2
  exit 1
}

resolve_path() {
  local input="$1"
  if command -v realpath >/dev/null 2>&1; then
    realpath "$input"
  elif command -v readlink >/dev/null 2>&1; then
    readlink -f "$input"
  elif command -v python3 >/dev/null 2>&1; then
    python3 - <<'PY' "$input"
import os, sys
print(os.path.realpath(sys.argv[1]))
PY
  else
    local dir_part base_part
    dir_part="$(dirname "$input")"
    base_part="$(basename "$input")"
    if [[ -d "$input" ]]; then
      (cd "$input" && pwd -P)
    elif [[ -e "$input" ]]; then
      (cd "$dir_part" && printf '%s/%s\n' "$(pwd -P)" "$base_part")
    elif [[ -d "$dir_part" ]]; then
      (cd "$dir_part" && printf '%s/%s\n' "$(pwd -P)" "$base_part")
    else
      printf '%s\n' "$input"
    fi
  fi
}

resolve_config_path_if_needed() {
  local input="$1"

  if [[ -z "$input" ]]; then
    printf '%s\n' "$input"
    return 0
  fi

  case "$input" in
    /*)
      printf '%s\n' "$input"
      ;;
    *)
      if [[ -n "$CONFIG_DIR" ]]; then
        printf '%s\n' "$CONFIG_DIR/$input"
      else
        printf '%s\n' "$input"
      fi
      ;;
  esac
}

require_command() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Required command not found: $cmd" >&2
    exit 1
  fi
}

load_config() {
  local config_path="$1"

  if [[ ! -f "$config_path" ]]; then
    echo "Config file not found: $config_path" >&2
    exit 1
  fi

  config_path="$(resolve_path "$config_path")"
  CONFIG_DIR="$(cd "$(dirname "$config_path")" && pwd)"

  # shellcheck disable=SC1090
  source "$config_path"
}

ARGS=("$@")
for ((i = 0; i < ${#ARGS[@]}; i++)); do
  case "${ARGS[$i]}" in
    --config|-c)
      CONFIG_FILE="${ARGS[$((i + 1))]}"
      ;;
    --config=*)
      CONFIG_FILE="${ARGS[$i]#*=}"
      ;;
  esac
done

if [[ -n "$CONFIG_FILE" ]]; then
  load_config "$CONFIG_FILE"
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config|-c)
      CONFIG_FILE="$2"
      shift 2
      ;;
    --config=*)
      CONFIG_FILE="${1#*=}"
      shift
      ;;
    --target-home)
      TARGET_HOME="$2"
      shift 2
      ;;
    --data-backup-dir)
      DATA_BACKUP_DIR="$2"
      shift 2
      ;;
    --activation-backup-dir)
      ACTIVATION_BACKUP_DIR="$2"
      shift 2
      ;;
    --target-host)
      TARGET_HOST="$2"
      shift 2
      ;;
    --target-port)
      TARGET_PORT="$2"
      shift 2
      ;;
    --target-user)
      TARGET_USER="$2"
      shift 2
      ;;
    --target-password)
      TARGET_PASSWORD="$2"
      shift 2
      ;;
    --sql-dialect)
      SQL_DIALECT="$2"
      shift 2
      ;;
    --validation-sql-file)
      VALIDATION_SQL_FILE="$2"
      shift 2
      ;;
    --expected-values-file)
      EXPECTED_VALUES_FILE="$2"
      shift 2
      ;;
    --startup-timeout-sec)
      STARTUP_TIMEOUT_SEC="$2"
      shift 2
      ;;
    --shutdown-timeout-sec)
      SHUTDOWN_TIMEOUT_SEC="$2"
      shift 2
      ;;
    --output-root)
      OUTPUT_ROOT="$2"
      shift 2
      ;;
    --keep-target-running)
      KEEP_TARGET_RUNNING="true"
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "$TARGET_HOME" || -z "$DATA_BACKUP_DIR" || -z "$ACTIVATION_BACKUP_DIR" || -z "$VALIDATION_SQL_FILE" || -z "$EXPECTED_VALUES_FILE" ]]; then
  usage >&2
  exit 1
fi

if [[ -z "${OUTPUT_ROOT}" ]]; then
  OUTPUT_ROOT="$RUN_CWD"
fi

  if [[ -z "${JAVA_HOME:-}" ]]; then
  FAILURE_TYPE="PRECHECK_ERROR"
  fail "JAVA_HOME is not set."
fi

require_command cp
require_command mv
require_command mkdir
require_command awk
require_command grep
require_command sed
require_command sleep

TARGET_HOME="$(resolve_config_path_if_needed "$TARGET_HOME")"
DATA_BACKUP_DIR="$(resolve_config_path_if_needed "$DATA_BACKUP_DIR")"
ACTIVATION_BACKUP_DIR="$(resolve_config_path_if_needed "$ACTIVATION_BACKUP_DIR")"
VALIDATION_SQL_FILE="$(resolve_config_path_if_needed "$VALIDATION_SQL_FILE")"
EXPECTED_VALUES_FILE="$(resolve_config_path_if_needed "$EXPECTED_VALUES_FILE")"
case "$OUTPUT_ROOT" in
  /*)
    ;;
  *)
    OUTPUT_ROOT="$RUN_CWD/$OUTPUT_ROOT"
    ;;
esac

TARGET_HOME="$(resolve_path "$TARGET_HOME")"
DATA_BACKUP_DIR="$(resolve_path "$DATA_BACKUP_DIR")"
ACTIVATION_BACKUP_DIR="$(resolve_path "$ACTIVATION_BACKUP_DIR")"
VALIDATION_SQL_FILE="$(resolve_path "$VALIDATION_SQL_FILE")"
EXPECTED_VALUES_FILE="$(resolve_path "$EXPECTED_VALUES_FILE")"
OUTPUT_ROOT="$(resolve_path "$OUTPUT_ROOT")"

TARGET_START_SCRIPT="$TARGET_HOME/sbin/start-standalone.sh"
TARGET_STOP_SCRIPT="$TARGET_HOME/sbin/stop-standalone.sh"
TARGET_CLI_SCRIPT="$TARGET_HOME/sbin/start-cli.sh"
TARGET_DATA_DIR="$TARGET_HOME/data"

mkdir -p "$OUTPUT_ROOT"
RUN_OUTPUT_DIR="$OUTPUT_ROOT/$(basename "$(dirname "$TARGET_HOME")")_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$RUN_OUTPUT_DIR"

REPORT_FILE="$RUN_OUTPUT_DIR/report.json"
SUMMARY_FILE="$RUN_OUTPUT_DIR/summary.txt"
SUMMARY_CSV_FILE="$RUN_OUTPUT_DIR/summary.csv"
TARGET_COUNT_RAW_FILE="$RUN_OUTPUT_DIR/target_count_raw.txt"
TARGET_COUNT_NORMALIZED_FILE="$RUN_OUTPUT_DIR/target_count_normalized.txt"
EXPECTED_VALUES_COPY_FILE="$RUN_OUTPUT_DIR/expected_values.tsv"
VALIDATION_SQL_COPY_FILE="$RUN_OUTPUT_DIR/validation.sql"
COUNT_DIFF_FILE="$RUN_OUTPUT_DIR/count_diff.txt"
VALUE_RESULT_FILE="$RUN_OUTPUT_DIR/value_compare.tsv"

log "Output directory: $RUN_OUTPUT_DIR"

preflight_check() {
  local has_error=0
  local source_activation_dir="$ACTIVATION_BACKUP_DIR/activation"
  local source_env_file="$ACTIVATION_BACKUP_DIR/.env"
  local target_parent=""

  target_parent="$(dirname "$TARGET_DATA_DIR")"

  log "Running preflight checks..."

  if [[ -d "$TARGET_HOME" ]]; then
    log "[OK] TARGET_HOME exists: $TARGET_HOME"
  else
    warn "[FAIL] TARGET_HOME not found: $TARGET_HOME"
    has_error=1
  fi

  if [[ -x "$TARGET_START_SCRIPT" ]]; then
    log "[OK] Start script found: $TARGET_START_SCRIPT"
  else
    warn "[FAIL] Start script not found or not executable: $TARGET_START_SCRIPT"
    has_error=1
  fi

  if [[ -x "$TARGET_CLI_SCRIPT" ]]; then
    log "[OK] CLI script found: $TARGET_CLI_SCRIPT"
  else
    warn "[FAIL] CLI script not found or not executable: $TARGET_CLI_SCRIPT"
    has_error=1
  fi

  if [[ -x "$TARGET_STOP_SCRIPT" ]]; then
    log "[OK] Stop script found: $TARGET_STOP_SCRIPT"
  else
    warn "[WARN] Stop script not found or not executable: $TARGET_STOP_SCRIPT"
  fi

  if [[ -d "$target_parent" ]]; then
    log "[OK] Target parent directory exists: $target_parent"
  else
    warn "[FAIL] Target parent directory not found: $target_parent"
    has_error=1
  fi

  if [[ -d "$DATA_BACKUP_DIR" ]]; then
    log "[OK] Data backup directory exists: $DATA_BACKUP_DIR"
  else
    warn "[FAIL] Data backup directory not found: $DATA_BACKUP_DIR"
    has_error=1
  fi

  if [[ -d "$ACTIVATION_BACKUP_DIR" ]]; then
    log "[OK] Activation backup directory exists: $ACTIVATION_BACKUP_DIR"
  else
    warn "[FAIL] Activation backup directory not found: $ACTIVATION_BACKUP_DIR"
    has_error=1
  fi

  if [[ -d "$source_activation_dir" ]]; then
    log "[OK] activation directory exists: $source_activation_dir"
  else
    warn "[FAIL] activation directory not found: $source_activation_dir"
    has_error=1
  fi

  if [[ -f "$source_env_file" ]]; then
    log "[OK] .env file exists: $source_env_file"
  else
    warn "[FAIL] .env file not found: $source_env_file"
    has_error=1
  fi

  if [[ -f "$VALIDATION_SQL_FILE" ]]; then
    log "[OK] Validation SQL file exists: $VALIDATION_SQL_FILE"
  else
    warn "[FAIL] Validation SQL file not found: $VALIDATION_SQL_FILE"
    has_error=1
  fi

  if [[ -f "$EXPECTED_VALUES_FILE" ]]; then
    log "[OK] Expected values file exists: $EXPECTED_VALUES_FILE"
  else
    warn "[FAIL] Expected values file not found: $EXPECTED_VALUES_FILE"
    has_error=1
  fi

  if [[ -n "${JAVA_HOME:-}" && -d "$JAVA_HOME" ]]; then
    log "[OK] JAVA_HOME exists: $JAVA_HOME"
  else
    warn "[FAIL] JAVA_HOME path not found: ${JAVA_HOME:-<empty>}"
    has_error=1
  fi

  if [[ -z "$TARGET_PASSWORD" ]]; then
    warn "[WARN] TARGET_PASSWORD is empty. CLI login may fail."
  else
    log "[OK] TARGET_PASSWORD is configured"
  fi

  if [[ "$has_error" -ne 0 ]]; then
    FAILURE_TYPE="PREFLIGHT_FAILED"
    fail "Preflight checks failed. Fix the above items and retry."
  fi

  log "Preflight checks passed."
}

detect_tcp_probe_mode() {
  if command -v nc >/dev/null 2>&1; then
    TCP_PROBE_MODE="nc"
    return 0
  fi

  if command -v timeout >/dev/null 2>&1; then
    local devtcp_probe_output=""
    devtcp_probe_output="$(bash -c ":</dev/tcp/127.0.0.1/1" 2>&1 || true)"
    if [[ "$devtcp_probe_output" != *"/dev/tcp/"*No\ such\ file\ or\ directory* ]]; then
      TCP_PROBE_MODE="devtcp"
      return 0
    fi
  fi

  if command -v python3 >/dev/null 2>&1; then
    TCP_PROBE_MODE="python3"
    return 0
  fi

  TCP_PROBE_MODE="none"
}

test_tcp_port() {
  local host="$1"
  local port="$2"

  case "$TCP_PROBE_MODE" in
    nc)
      nc -z "$host" "$port" >/dev/null 2>&1
      return $?
      ;;
    devtcp)
      timeout 1 bash -c ":</dev/tcp/$host/$port" >/dev/null 2>&1
      return $?
      ;;
    python3)
      python3 - <<'PY' "$host" "$port"
import socket, sys
host = sys.argv[1]
port = int(sys.argv[2])
s = socket.socket()
s.settimeout(1)
try:
    s.connect((host, port))
except Exception:
    sys.exit(1)
else:
    sys.exit(0)
finally:
    s.close()
PY
      return $?
      ;;
    none)
      return 2
      ;;
    *)
      warn "Unknown TCP probe mode: $TCP_PROBE_MODE"
      return 2
      ;;
  esac
}

invoke_cli_command() {
  local cli_script="$1"
  local host="$2"
  local port="$3"
  local user="$4"
  local password="$5"
  local command="$6"
  local sql_dialect="$7"

  local args=(
    -h "$host"
    -p "$port"
    -u "$user"
    -pw "$password"
    -sql_dialect "$sql_dialect"
    -e "$command"
  )

  bash "$cli_script" "${args[@]}" 2>&1
}

cluster_status_is_running() {
  local output="$1"
  local config_running=0
  local data_running=0

  while IFS= read -r line; do
    if [[ "$line" == *"|"* ]]; then
      if printf '%s\n' "$line" | grep -Eiq '\|[[:space:]]*[0-9]+[[:space:]]*\|[[:space:]]*ConfigNode[[:space:]]*\|[[:space:]]*Running[[:space:]]*\|'; then
        config_running=1
      fi
      if printf '%s\n' "$line" | grep -Eiq '\|[[:space:]]*[0-9]+[[:space:]]*\|[[:space:]]*DataNode[[:space:]]*\|[[:space:]]*Running[[:space:]]*\|'; then
        data_running=1
      fi
    fi
  done <<<"$output"

  [[ "$config_running" -eq 1 && "$data_running" -eq 1 ]]
}

is_cluster_ready() {
  local cli_script="$1"
  local host="$2"
  local port="$3"
  local user="$4"
  local password="$5"
  local sql_dialect="$6"
  local command="$7"
  local output=""

  if ! output="$(invoke_cli_command "$cli_script" "$host" "$port" "$user" "$password" "$command" "$sql_dialect")"; then
    printf '%s' "$output"
    return 1
  fi

  printf '%s' "$output"
  if printf '%s' "$output" | grep -Eiq 'Exception|ERROR|Failed|refused'; then
    return 1
  fi

  if ! cluster_status_is_running "$output"; then
    return 1
  fi

  return 0
}

wait_timecho_ready() {
  local cli_script="$1"
  local host="$2"
  local port="$3"
  local user="$4"
  local password="$5"
  local sql_dialect="$6"
  local timeout_sec="$7"

  local start_ts
  start_ts="$(date +%s)"
  local last_output=""

  while true; do
    if [[ "$TCP_PROBE_MODE" == "none" ]]; then
      if last_output="$(is_cluster_ready "$cli_script" "$host" "$port" "$user" "$password" "$sql_dialect" "show cluster;")"; then
        return 0
      fi
    else
      if test_tcp_port "$host" "$port"; then
        if last_output="$(is_cluster_ready "$cli_script" "$host" "$port" "$user" "$password" "$sql_dialect" "show cluster;")"; then
          return 0
        fi
      fi
    fi

      if (( "$(date +%s)" - start_ts >= timeout_sec )); then
      FAILURE_TYPE="STARTUP_TIMEOUT"
      echo "Timed out waiting for TimechoDB to start. Last output:" >&2
      printf '%s\n' "$last_output" >&2
      return 1
    fi

    sleep 5
  done
}

wait_timecho_stopped() {
  local host="$1"
  local port="$2"
  local timeout_sec="$3"
  local cli_script="${4:-}"
  local user="${5:-}"
  local password="${6:-}"
  local sql_dialect="${7:-}"

  if [[ "$TCP_PROBE_MODE" == "none" ]]; then
    local start_ts_no_probe
    local last_output=""
    start_ts_no_probe="$(date +%s)"

    while true; do
      if ! last_output="$(is_cluster_ready "$cli_script" "$host" "$port" "$user" "$password" "$sql_dialect" "show cluster;")"; then
        return 0
      fi

      if (( "$(date +%s)" - start_ts_no_probe >= timeout_sec )); then
        FAILURE_TYPE="SHUTDOWN_TIMEOUT"
        echo "Timed out waiting for TimechoDB CLI to become unavailable." >&2
        printf '%s\n' "$last_output" >&2
        return 1
      fi

      sleep 3
    done
  fi

  local start_ts
  start_ts="$(date +%s)"

  while true; do
    if ! test_tcp_port "$host" "$port"; then
      return 0
    fi

    if (( "$(date +%s)" - start_ts >= timeout_sec )); then
      FAILURE_TYPE="SHUTDOWN_TIMEOUT"
      echo "Timed out waiting for port $host:$port to close." >&2
      return 1
    fi

    sleep 3
  done
}

start_timecho() {
  if [[ ! -x "$TARGET_START_SCRIPT" ]]; then
    echo "Start script not found: $TARGET_START_SCRIPT" >&2
    exit 1
  fi

  log "Starting instance: $TARGET_HOME"
  bash "$TARGET_START_SCRIPT" >/dev/null 2>&1 || true
}

stop_timecho() {
  if [[ ! -x "$TARGET_STOP_SCRIPT" ]]; then
    log "Stop script not found, skip stop: $TARGET_STOP_SCRIPT"
    return 0
  fi

  if [[ "$TCP_PROBE_MODE" != "none" ]]; then
    if ! test_tcp_port "$TARGET_HOST" "$TARGET_PORT"; then
      return 0
    fi
  else
    if ! is_cluster_ready "$TARGET_CLI_SCRIPT" "$TARGET_HOST" "$TARGET_PORT" "$TARGET_USER" "$TARGET_PASSWORD" "$SQL_DIALECT" "show cluster;" >/dev/null; then
      return 0
    fi
  fi

  log "Stopping instance: $TARGET_HOME"
  bash "$TARGET_STOP_SCRIPT" >/dev/null 2>&1 || true
  wait_timecho_stopped "$TARGET_HOST" "$TARGET_PORT" "$SHUTDOWN_TIMEOUT_SEC" "$TARGET_CLI_SCRIPT" "$TARGET_USER" "$TARGET_PASSWORD" "$SQL_DIALECT"
}

normalize_cli_output() {
  local input_file="$1"
  awk '
    /^\|.*\|$/ {
      line=$0
      gsub(/^[[:space:]]*\|/, "", line)
      gsub(/\|[[:space:]]*$/, "", line)
      n=split(line, arr, /\|/)
      out=""
      for (i=1; i<=n; i++) {
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", arr[i])
        out = out (i == 1 ? "" : "\t") arr[i]
      }
      print out
      next
    }
    /^Total line number/ {
      print $0
    }
  ' "$input_file"
}

cli_output_has_error() {
  local input_file="$1"

  grep -Eiq 'Exception|ERROR|Failed|refused|SemanticException|IoTDB> *error|^Error|^Caused by:' "$input_file"
}

extract_actual_value_from_normalized() {
  local sql_line="$1"
  local normalized_file="$2"
  local normalized_sql

  normalized_sql="$(printf '%s' "$sql_line" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"

  case "$normalized_sql" in
    "show cluster;")
      awk -F '\t' '
        /^Total line number/ { next }
        tolower($2) == "confignode" { config_status = toupper($3) }
        tolower($2) == "datanode" { data_status = toupper($3) }
        END {
          printf "ConfigNode=%s;DataNode=%s\n", config_status, data_status
        }
      ' "$normalized_file"
      ;;
    "show activation;")
      awk -F '\t' '
        /^Total line number/ { next }
        tolower($1) == "status" {
          print $2
          exit
        }
      ' "$normalized_file"
      ;;
    *)
      awk -F '\t' '
        /^Total line number/ { next }
        NF > 0 { last = $NF }
        END { print last }
      ' "$normalized_file"
      ;;
  esac
}

get_expected_value_for_sql() {
  local sql_line="$1"
  local expected_file="$2"
  local matched_value=""
  local found=1
  local raw_line=""
  local expected_sql=""
  local expected_value=""

  while IFS= read -r raw_line || [[ -n "$raw_line" ]]; do
    expected_sql=""
    expected_value=""

    if [[ "$raw_line" == *$'\t'* ]]; then
      IFS=$'\t' read -r expected_sql expected_value <<<"$raw_line"
    elif [[ "$raw_line" == *";"* ]]; then
      expected_sql="${raw_line%%;*};"
      expected_value="${raw_line#"$expected_sql"}"
    else
      expected_sql="$raw_line"
    fi

    expected_sql="$(printf '%s' "$expected_sql" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    expected_value="$(printf '%s' "$expected_value" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"

    if [[ -z "$expected_sql" ]]; then
      continue
    fi

    case "$expected_sql" in
      \#*)
        continue
        ;;
    esac

    if [[ "$expected_sql" == "$sql_line" ]]; then
      matched_value="$expected_value"
      found=0
      break
    fi
  done <"$expected_file"

  if [[ "$found" -ne 0 ]]; then
    return 1
  fi

  printf '%s\n' "$matched_value"
}

backup_and_copy_data() {
  local target_parent
  target_parent="$(dirname "$TARGET_DATA_DIR")"

  if [[ ! -d "$DATA_BACKUP_DIR" ]]; then
    echo "Data backup directory not found: $DATA_BACKUP_DIR" >&2
    exit 1
  fi

  if [[ ! -d "$target_parent" ]]; then
    echo "Target home directory not found: $target_parent" >&2
    exit 1
  fi

  if [[ -d "$TARGET_DATA_DIR" ]]; then
    local backup_name
    backup_name="data_backup_$(date +%Y%m%d_%H%M%S)"
    log "Backing up target data directory to: $target_parent/$backup_name"
    mv "$TARGET_DATA_DIR" "$target_parent/$backup_name"
  fi

  log "Copying data directory: $DATA_BACKUP_DIR -> $TARGET_DATA_DIR"
  cp -R "$DATA_BACKUP_DIR" "$TARGET_DATA_DIR"
}

backup_and_copy_activation_files() {
  local source_activation_dir="$ACTIVATION_BACKUP_DIR/activation"
  local source_env_file="$ACTIVATION_BACKUP_DIR/.env"
  local target_activation_dir="$TARGET_HOME/activation"
  local target_env_file="$TARGET_HOME/.env"
  local timestamp
  timestamp="$(date +%Y%m%d_%H%M%S)"

  if [[ ! -d "$source_activation_dir" ]]; then
    echo "Activation directory not found in backup path: $source_activation_dir" >&2
    exit 1
  fi

  if [[ ! -f "$source_env_file" ]]; then
    echo ".env file not found in backup path: $source_env_file" >&2
    exit 1
  fi

  if [[ -d "$target_activation_dir" ]]; then
    log "Backing up target activation directory to: $TARGET_HOME/activation_backup_$timestamp"
    mv "$target_activation_dir" "$TARGET_HOME/activation_backup_$timestamp"
  fi

  if [[ -f "$target_env_file" ]]; then
    log "Backing up target .env file to: $TARGET_HOME/.env.backup_$timestamp"
    mv "$target_env_file" "$TARGET_HOME/.env.backup_$timestamp"
  fi

  log "Copying activation directory: $source_activation_dir -> $target_activation_dir"
  cp -R "$source_activation_dir" "$target_activation_dir"

  log "Copying .env file: $source_env_file -> $target_env_file"
  cp "$source_env_file" "$target_env_file"
}

prepare_validation_inputs() {
  if [[ ! -f "$VALIDATION_SQL_FILE" ]]; then
    echo "Validation SQL file not found: $VALIDATION_SQL_FILE" >&2
    exit 1
  fi

  if [[ ! -f "$EXPECTED_VALUES_FILE" ]]; then
    echo "Expected values file not found: $EXPECTED_VALUES_FILE" >&2
    exit 1
  fi

  cp "$VALIDATION_SQL_FILE" "$VALIDATION_SQL_COPY_FILE"
  cp "$EXPECTED_VALUES_FILE" "$EXPECTED_VALUES_COPY_FILE"
}

run_validation_and_compare() {
  local sql_count=0
  : >"$TARGET_COUNT_RAW_FILE"
  : >"$TARGET_COUNT_NORMALIZED_FILE"
  : >"$VALUE_RESULT_FILE"

  while IFS= read -r sql_line || [[ -n "$sql_line" ]]; do
    sql_line="$(printf '%s' "$sql_line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"

    if [[ -z "$sql_line" ]]; then
      continue
    fi

    case "$sql_line" in
      \#*)
        continue
        ;;
    esac

    sql_count=$((sql_count + 1))

    local raw_file="$RUN_OUTPUT_DIR/sql_${sql_count}_raw.txt"
    local normalized_file="$RUN_OUTPUT_DIR/sql_${sql_count}_normalized.txt"
    local actual_value

    {
      printf 'SQL> %s\n' "$sql_line"
      invoke_cli_command "$TARGET_CLI_SCRIPT" "$TARGET_HOST" "$TARGET_PORT" "$TARGET_USER" "$TARGET_PASSWORD" "$sql_line" "$SQL_DIALECT"
      printf '\n'
    } >"$raw_file"

    if cli_output_has_error "$raw_file"; then
      FAILURE_TYPE="SQL_EXECUTION_ERROR"
      FAILED_SQL="$sql_line"
      LAST_FAILURE_MESSAGE="SQL execution error: $sql_line"
      echo "SQL execution error: $sql_line" >&2
      echo "See raw output file: $raw_file" >&2
      return 1
    fi

    normalize_cli_output "$raw_file" >"$normalized_file"
    actual_value="$(extract_actual_value_from_normalized "$sql_line" "$normalized_file")"

    cat "$raw_file" >>"$TARGET_COUNT_RAW_FILE"
    cat "$normalized_file" >>"$TARGET_COUNT_NORMALIZED_FILE"
    printf '\n' >>"$TARGET_COUNT_RAW_FILE"
    printf '\n' >>"$TARGET_COUNT_NORMALIZED_FILE"

    local expected_value=""
    if ! expected_value="$(get_expected_value_for_sql "$sql_line" "$EXPECTED_VALUES_COPY_FILE")"; then
      FAILURE_TYPE="EXPECTED_VALUES_MISMATCH"
      FAILED_SQL="$sql_line"
      LAST_FAILURE_MESSAGE="Expected value not found for SQL: $sql_line"
      echo "Expected value not found for SQL: $sql_line" >&2
      return 1
    fi

    printf '%s\t%s\t%s\n' "$sql_line" "$expected_value" "$actual_value" >>"$VALUE_RESULT_FILE"

    if [[ "$actual_value" != "$expected_value" ]]; then
      FAILURE_TYPE="VALUE_MISMATCH"
      FAILED_SQL="$sql_line"
      LAST_FAILURE_MESSAGE="Validation failed for SQL: $sql_line; Expected: $expected_value; Actual: $actual_value"
      echo "Validation failed for SQL: $sql_line" >&2
      echo "Expected: $expected_value, Actual: $actual_value" >&2
      return 1
    fi
  done <"$VALIDATION_SQL_COPY_FILE"
}

main_workflow() {
  prepare_validation_inputs

  stop_timecho
  backup_and_copy_data
  backup_and_copy_activation_files

  start_timecho
  wait_timecho_ready "$TARGET_CLI_SCRIPT" "$TARGET_HOST" "$TARGET_PORT" "$TARGET_USER" "$TARGET_PASSWORD" "$SQL_DIALECT" "$STARTUP_TIMEOUT_SEC"

  run_validation_and_compare
}

write_report() {
  local result="$1"
  local error_message="${2:-}"

  cat >"$REPORT_FILE" <<EOF
{
  "TargetHome": "$(printf '%s' "$TARGET_HOME" | sed 's/"/\\"/g')",
  "DataBackupDir": "$(printf '%s' "$DATA_BACKUP_DIR" | sed 's/"/\\"/g')",
  "ActivationBackupDir": "$(printf '%s' "$ACTIVATION_BACKUP_DIR" | sed 's/"/\\"/g')",
  "ValidationSqlFile": "$(printf '%s' "$VALIDATION_SQL_COPY_FILE" | sed 's/"/\\"/g')",
  "ExpectedValuesFile": "$(printf '%s' "$EXPECTED_VALUES_COPY_FILE" | sed 's/"/\\"/g')",
  "SqlDialect": "$(printf '%s' "$SQL_DIALECT" | sed 's/"/\\"/g')",
  "Result": "$(printf '%s' "$result" | sed 's/"/\\"/g')",
  "FailureType": "$(printf '%s' "$FAILURE_TYPE" | sed 's/"/\\"/g')",
  "FailedSql": "$(printf '%s' "$FAILED_SQL" | sed 's/"/\\"/g')",
  "Error": "$(printf '%s' "$error_message" | sed 's/"/\\"/g')",
  "TargetCountRawFile": "$(printf '%s' "$TARGET_COUNT_RAW_FILE" | sed 's/"/\\"/g')",
  "TargetCountNormalizedFile": "$(printf '%s' "$TARGET_COUNT_NORMALIZED_FILE" | sed 's/"/\\"/g')",
  "ValueCompareFile": "$(printf '%s' "$VALUE_RESULT_FILE" | sed 's/"/\\"/g')"
}
EOF
}

write_summary() {
  local result="$1"
  local error_message="${2:-}"

  cat >"$SUMMARY_FILE" <<EOF
Result: $result
FailureType: $FAILURE_TYPE
FailedSql: $FAILED_SQL
Error: $error_message
TargetHome: $TARGET_HOME
OutputDir: $RUN_OUTPUT_DIR
ReportFile: $REPORT_FILE
ValueCompareFile: $VALUE_RESULT_FILE
TargetCountRawFile: $TARGET_COUNT_RAW_FILE
TargetCountNormalizedFile: $TARGET_COUNT_NORMALIZED_FILE
EOF
}

csv_escape() {
  local value="${1:-}"
  value="${value//\"/\"\"}"
  printf '"%s"' "$value"
}

write_summary_csv() {
  local result="$1"
  local error_message="${2:-}"

  {
    printf '%s\n' 'Result,FailureType,FailedSql,Error,TargetHome,OutputDir,ReportFile,ValueCompareFile,TargetCountRawFile,TargetCountNormalizedFile'
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
      "$(csv_escape "$result")" \
      "$(csv_escape "$FAILURE_TYPE")" \
      "$(csv_escape "$FAILED_SQL")" \
      "$(csv_escape "$error_message")" \
      "$(csv_escape "$TARGET_HOME")" \
      "$(csv_escape "$RUN_OUTPUT_DIR")" \
      "$(csv_escape "$REPORT_FILE")" \
      "$(csv_escape "$VALUE_RESULT_FILE")" \
      "$(csv_escape "$TARGET_COUNT_RAW_FILE")" \
      "$(csv_escape "$TARGET_COUNT_NORMALIZED_FILE")"
  } >"$SUMMARY_CSV_FILE"
}

cleanup() {
  if [[ "$KEEP_TARGET_RUNNING" != "true" ]]; then
    stop_timecho || true
  fi
}

trap cleanup EXIT

RESULT="ERROR"
ERROR_MESSAGE=""
LAST_FAILURE_MESSAGE=""
FAILURE_TYPE=""
FAILED_SQL=""

preflight_check
detect_tcp_probe_mode
case "$TCP_PROBE_MODE" in
  nc)
    log "TCP probe mode: nc"
    ;;
  devtcp)
    log "TCP probe mode: bash /dev/tcp"
    ;;
  python3)
    log "TCP probe mode: python3"
    ;;
  none)
    warn "TCP probe disabled: neither nc, timeout+/dev/tcp, nor python3 is available. Startup will rely on CLI retries."
    ;;
esac

if main_workflow; then
  RESULT="PASS"
  log "Verification passed: target query results match expected baseline values."
else
  RESULT="FAIL"
  if [[ -n "$LAST_FAILURE_MESSAGE" ]]; then
    ERROR_MESSAGE="$LAST_FAILURE_MESSAGE"
  else
    ERROR_MESSAGE="Upgrade verify workflow failed. Check report and output files under $RUN_OUTPUT_DIR"
  fi
  write_report "$RESULT" "$ERROR_MESSAGE"
  write_summary "$RESULT" "$ERROR_MESSAGE"
  write_summary_csv "$RESULT" "$ERROR_MESSAGE"
  exit 1
fi

write_report "$RESULT" ""
write_summary "$RESULT" ""
write_summary_csv "$RESULT" ""
log "Report file: $REPORT_FILE"
log "Summary file: $SUMMARY_FILE"
log "Summary csv file: $SUMMARY_CSV_FILE"
