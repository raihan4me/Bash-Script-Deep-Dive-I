#!/usr/bin/env bash
#
# maint.sh - robust server maintenance tool
#   rotate : summarise, compress and prune application logs
#   backup : create verified, rotated tar.gz backups
#   health : check services, HTTP endpoint, disk usage and journal
#
set -Eeuo pipefail
umask 027

readonly VERSION="1.0.0"
SCRIPT_NAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LIB_DIR="${LAB_ROOT}/lib"
DEFAULT_CONFIG="${LAB_ROOT}/etc/maint.conf"

# shellcheck source=../lib/common.sh
source "${LIB_DIR}/common.sh"

# Optional feature modules. Each defines do_<action> and/or helper functions.
for _mod in config rotate backup health lock; do
  if [[ -f "${LIB_DIR}/${_mod}.sh" ]]; then
    # shellcheck source=/dev/null
    source "${LIB_DIR}/${_mod}.sh"
  fi
done
unset _mod

CLEANUP_PATHS=()
CONFIG_FILE="$DEFAULT_CONFIG"
ACTION=""

# ---------------------------------------------------------------- traps
on_error() {
  local code="$1" line="$2" cmd="$3"
  log_error "line ${line}: '${cmd}' exited with status ${code}"
}

cleanup() {
  local rc=$? p
  for p in "${CLEANUP_PATHS[@]}"; do
    if [[ -n "$p" && -e "$p" ]]; then
      rm -rf -- "$p"
      log_debug "cleanup: removed ${p}"
    fi
  done
  log_debug "exiting with status ${rc}"
  exit "$rc"
}

trap 'on_error "$?" "$LINENO" "$BASH_COMMAND"' ERR
trap cleanup EXIT
trap 'log_warn "interrupted by signal"; exit 130' INT TERM

# ---------------------------------------------------------------- CLI
usage() {
  cat <<USAGE
Usage: ${SCRIPT_NAME} [-c CONFIG] [-n] [-v] [-h] [-V] ACTION

Actions:
  rotate   summarise, compress and prune application logs
  backup   create a verified tar.gz backup of the configured sources
  health   check services, HTTP endpoint, disk usage and journal
  all      rotate, backup, then health

Options:
  -c FILE  configuration file (default: ${DEFAULT_CONFIG})
  -n       dry run: report what would change, change nothing
  -v       verbose (debug) output
  -V       print version and exit
  -h       show this help and exit

Exit codes: 0 ok, 1 error, 2 usage, 3 config, 4 locked, 5 dependency, 10 health check failed
USAGE
}

parse_args() {
  local opt
  OPTIND=1
  while getopts ":c:nvhV" opt; do
    case "$opt" in
      c)  CONFIG_FILE="$OPTARG" ;;
      n)  DRY_RUN=1 ;;
      v)  VERBOSE=1 ;;
      V)  printf '%s %s\n' "$SCRIPT_NAME" "$VERSION"; exit "$E_OK" ;;
      h)  usage; exit "$E_OK" ;;
      :)  log_error "option -${OPTARG} requires an argument"; usage >&2; exit "$E_USAGE" ;;
      \?) log_error "unknown option: -${OPTARG}"; usage >&2; exit "$E_USAGE" ;;
    esac
  done
  shift $((OPTIND - 1))

  if [[ $# -ne 1 ]]; then
    log_error "exactly one ACTION is required (got $#)"
    usage >&2
    exit "$E_USAGE"
  fi
  ACTION="$1"
}

run_action() {
  local action="$1" fn
  case "$action" in
    rotate|backup|health) fn="do_${action}" ;;
    all)
      run_action rotate
      run_action backup
      run_action health
      return 0
      ;;
    *)
      log_error "unknown action: ${action}"
      usage >&2
      exit "$E_USAGE"
      ;;
  esac
  if ! declare -F "$fn" >/dev/null; then
    die "action '${action}' is not implemented yet" "$E_GENERAL"
  fi
  log_info "starting action: ${action}"
  "$fn"
  log_info "finished action: ${action}"
}

main() {
  parse_args "$@"
  if declare -F load_config >/dev/null; then
    load_config "$CONFIG_FILE"
  fi
  if declare -F acquire_lock >/dev/null; then
    acquire_lock
  fi
  log_info "${SCRIPT_NAME} ${VERSION} action=${ACTION} dry_run=${DRY_RUN} config=${CONFIG_FILE}"
  run_action "$ACTION"
  if (( ${HEALTH_FAILURES:-0} > 0 )); then
    die "${HEALTH_FAILURES} health check(s) failed" "$E_CHECK"
  fi
  log_info "all done"
}

main "$@"
