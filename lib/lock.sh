# shellcheck shell=bash
# lock.sh - single-instance lock using flock(1) on file descriptor 9

acquire_lock() {
  require_cmd flock
  exec 9>"$LOCK_FILE"
  if ! flock -n 9; then
    die "another instance is running (lock: ${LOCK_FILE})" "$E_LOCK"
  fi
  log_debug "lock acquired: ${LOCK_FILE}"
}
