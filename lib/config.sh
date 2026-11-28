# shellcheck shell=bash
# config.sh - safe configuration loading and validation

CONFIG_KEYS=(APP_LOG_DIR ROTATE_MIN_KB RETENTION_DAYS BACKUP_SOURCES BACKUP_DIR
             BACKUP_KEEP SERVICES HEALTH_URL DISK_WARN_PCT LOCK_FILE LOG_FILE)

_is_config_key() {
  local k
  for k in "${CONFIG_KEYS[@]}"; do
    [[ "$k" == "$1" ]] && return 0
  done
  return 1
}

apply_defaults() {
  : "${APP_LOG_DIR=/var/log/app}"
  : "${ROTATE_MIN_KB=1024}"
  : "${RETENTION_DAYS=14}"
  : "${BACKUP_SOURCES=/etc}"
  : "${BACKUP_DIR=/var/backups/maint}"
  : "${BACKUP_KEEP=5}"
  : "${SERVICES=cron}"
  : "${HEALTH_URL=}"
  : "${DISK_WARN_PCT=85}"
  : "${LOCK_FILE=/tmp/maint-sh.lock}"
}

load_config() {
  local file="$1" line key value lineno=0
  [[ -f "$file" ]] || die "config file not found: ${file}" "$E_CONFIG"
  [[ -r "$file" ]] || die "config file not readable: ${file}" "$E_CONFIG"

  while IFS= read -r line || [[ -n "$line" ]]; do
    lineno=$((lineno + 1))
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -z "$line" ]] && continue

    if [[ ! "$line" =~ ^([A-Z_][A-Z0-9_]*)=(.*)$ ]]; then
      die "${file}:${lineno}: invalid syntax: ${line}" "$E_CONFIG"
    fi
    key="${BASH_REMATCH[1]}"
    value="${BASH_REMATCH[2]}"
    if [[ "$value" =~ ^\"(.*)\"$ || "$value" =~ ^\'(.*)\'$ ]]; then
      value="${BASH_REMATCH[1]}"
    fi
    _is_config_key "$key" || die "${file}:${lineno}: unknown key: ${key}" "$E_CONFIG"
    printf -v "$key" '%s' "$value"
    log_debug "config: ${key}=${value}"
  done < "$file"

  apply_defaults
  validate_config
}

_require_int() {
  local name="$1" min="$2" max="$3" val="${!1}"
  if [[ ! "$val" =~ ^[0-9]+$ ]] || (( 10#$val < min || 10#$val > max )); then
    die "config: ${name} must be an integer between ${min} and ${max} (got '${val}')" "$E_CONFIG"
  fi
}

validate_config() {
  _require_int ROTATE_MIN_KB 1 1048576
  _require_int RETENTION_DAYS 1 3650
  _require_int BACKUP_KEEP 1 100
  _require_int DISK_WARN_PCT 1 99
  [[ -d "$APP_LOG_DIR" ]] || die "config: APP_LOG_DIR is not a directory: ${APP_LOG_DIR}" "$E_CONFIG"
  [[ "$BACKUP_DIR" == /* ]] || die "config: BACKUP_DIR must be an absolute path: ${BACKUP_DIR}" "$E_CONFIG"
  if [[ -n "$HEALTH_URL" && ! "$HEALTH_URL" =~ ^https?:// ]]; then
    die "config: HEALTH_URL must start with http:// or https:// (got '${HEALTH_URL}')" "$E_CONFIG"
  fi
  local src srcs=()
  read -ra srcs <<< "$BACKUP_SOURCES"
  for src in "${srcs[@]}"; do
    [[ -e "$src" ]] || die "config: BACKUP_SOURCES entry does not exist: ${src}" "$E_CONFIG"
  done
  if [[ -n "$LOG_FILE" ]]; then
    [[ -d "$(dirname "$LOG_FILE")" && -w "$(dirname "$LOG_FILE")" ]] \
      || die "config: LOG_FILE directory is missing or not writable: $(dirname "$LOG_FILE")" "$E_CONFIG"
  fi
}
