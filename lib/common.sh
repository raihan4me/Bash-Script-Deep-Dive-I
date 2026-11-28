# shellcheck shell=bash
# common.sh - logging, error handling and helper functions for maint.sh

# Guard against being sourced twice (readonly variables would fail).
[[ -n "${_COMMON_LOADED:-}" ]] && return 0
_COMMON_LOADED=1

# Exit codes used across the tool.
# shellcheck disable=SC2034
readonly E_OK=0 E_GENERAL=1 E_USAGE=2 E_CONFIG=3 E_LOCK=4 E_DEP=5 E_CHECK=10

# Runtime switches (may be pre-set in the environment).
: "${LOG_TAG:=maint-sh}"
: "${VERBOSE:=0}"
: "${DRY_RUN:=0}"
: "${LOG_FILE:=}"
: "${USE_SYSLOG:=1}"

# _log LEVEL MESSAGE... - write one log line to stderr, LOG_FILE and syslog
_log() {
  local level="$1"; shift
  local msg="$*" ts prio
  case "$level" in
    DEBUG) [[ "$VERBOSE" -eq 1 ]] || return 0; prio=debug ;;
    INFO)  prio=info ;;
    WARN)  prio=warning ;;
    ERROR) prio=err ;;
    *)     prio=notice ;;
  esac
  ts="$(date '+%Y-%m-%d %H:%M:%S')"
  printf '%s [%-5s] %s\n' "$ts" "$level" "$msg" >&2
  if [[ -n "$LOG_FILE" ]]; then
    printf '%s [%-5s] %s\n' "$ts" "$level" "$msg" >> "$LOG_FILE"
  fi
  if [[ "$USE_SYSLOG" -eq 1 ]] && command -v logger >/dev/null 2>&1; then
    logger -t "$LOG_TAG" -p "user.${prio}" -- "[$level] $msg" || true
  fi
}

log_debug() { _log DEBUG "$*"; }
log_info()  { _log INFO "$*"; }
log_warn()  { _log WARN "$*"; }
log_error() { _log ERROR "$*"; }

# die MESSAGE [EXIT_CODE] - log an error and terminate
die() {
  local msg="$1" code="${2:-$E_GENERAL}"
  log_error "$msg"
  exit "$code"
}

# run_cmd CMD ARGS... - execute a state-changing command, or only log it in dry-run mode
run_cmd() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "DRY-RUN: $*"
    return 0
  fi
  log_debug "exec: $*"
  "$@"
}

# require_cmd CMD... - exit with E_DEP if any command is missing
require_cmd() {
  local c missing=0
  for c in "$@"; do
    if ! command -v "$c" >/dev/null 2>&1; then
      log_error "required command not found: $c"
      missing=1
    fi
  done
  [[ "$missing" -eq 0 ]] || exit "$E_DEP"
}
