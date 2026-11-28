# shellcheck shell=bash
# health.sh - service, HTTP, disk and journal checks

HEALTH_FAILURES=0

_health_ok()   { log_info  "HEALTH OK:   $*"; }
_health_fail() { log_error "HEALTH FAIL: $*"; HEALTH_FAILURES=$((HEALTH_FAILURES + 1)); }

check_services() {
  local svc state services=()
  # shellcheck disable=SC2153
  read -ra services <<< "$SERVICES"
  for svc in "${services[@]}"; do
    state="$(systemctl is-active "$svc" 2>/dev/null || true)"
    if [[ "$state" == "active" ]]; then
      _health_ok "service ${svc} is active"
    else
      _health_fail "service ${svc} is ${state:-unknown}"
    fi
  done
}
check_http() {
  local code
  if [[ -z "$HEALTH_URL" ]]; then
    log_info "HEALTH_URL not set, skipping HTTP check"
    return 0
  fi
  code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
            --retry 2 --retry-delay 1 "$HEALTH_URL" 2>/dev/null || true)"
  if [[ "$code" =~ ^2[0-9][0-9]$ ]]; then
    _health_ok "HTTP ${HEALTH_URL} returned ${code}"
  else
    _health_fail "HTTP ${HEALTH_URL} returned ${code:-000}"
  fi
}

check_journal() {
  local count
  if ! id -nG | tr ' ' '\n' | grep -qx -e adm -e systemd-journal; then
    log_warn "not in adm/systemd-journal group, skipping journal check"
    return 0
  fi
  count="$(journalctl -p err --since '1 hour ago' -q --no-pager -o cat 2>/dev/null | wc -l || true)"
  if (( count > 0 )); then
    log_warn "journal: ${count} error-priority entries in the last hour"
  else
    log_info "journal: no error-priority entries in the last hour"
  fi
}
do_health() {
  HEALTH_FAILURES=0
  require_cmd systemctl curl df awk
  check_services
  check_http
  check_disk
  check_journal
  if (( HEALTH_FAILURES > 0 )); then
    log_warn "health: ${HEALTH_FAILURES} check(s) failed"
  else
    log_info "health: all checks passed"
  fi
}
check_disk() {
  local mount pct
  while read -r mount pct; do
    if (( pct >= DISK_WARN_PCT )); then
      _health_fail "filesystem ${mount} is ${pct}% full (threshold ${DISK_WARN_PCT}%)"
    else
      _health_ok "filesystem ${mount} is ${pct}% full"
    fi
  done < <(df -P -x tmpfs -x devtmpfs -x squashfs -x overlay \
             | awk 'NR > 1 { gsub(/%/, "", $5); print $6, $5 }')
}
