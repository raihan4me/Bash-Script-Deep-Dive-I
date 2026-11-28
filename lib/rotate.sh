# shellcheck shell=bash
# rotate.sh - summarise, compress and prune application logs

summarize_logs() {
  local f stats
  for f in "$APP_LOG_DIR"/*.log; do
    [[ -f "$f" ]] || continue
    stats="$(awk '
      $2 == "ERROR" { e++ }
      $2 == "WARN"  { w++ }
      match($0, /took=[0-9]+/) {
        t = substr($0, RSTART + 5, RLENGTH - 5) + 0
        if (t > m) m = t
      }
      END { printf "lines=%d errors=%d warnings=%d max_ms=%d", NR, e, w, m }
    ' "$f")"
    log_info "summary $(basename "$f"): ${stats}"
  done
}

do_rotate() {
  local stamp f size_kb rotated=0 pruned=0
  require_cmd find gzip truncate stat awk
  stamp="$(date '+%Y%m%d-%H%M%S')"

  summarize_logs

  log_info "rotating *.log in ${APP_LOG_DIR} larger than ${ROTATE_MIN_KB} KiB"
  while IFS= read -r -d '' f; do
    size_kb=$(( $(stat -c %s "$f") / 1024 ))
    log_info "rotate: ${f} (${size_kb} KiB)"
    run_cmd cp -p -- "$f" "${f}.${stamp}"
    run_cmd gzip -9 -- "${f}.${stamp}"
    run_cmd truncate -s 0 -- "$f"
    rotated=$((rotated + 1))
  done < <(find "$APP_LOG_DIR" -maxdepth 1 -type f -name '*.log' \
             -size +"${ROTATE_MIN_KB}"k -print0)

  log_info "pruning archives older than ${RETENTION_DAYS} days"
  while IFS= read -r -d '' f; do
    log_info "prune: ${f}"
    run_cmd rm -f -- "$f"
    pruned=$((pruned + 1))
  done < <(find "$APP_LOG_DIR" -maxdepth 1 -type f -name '*.log.*.gz' \
             -mtime +"$RETENTION_DAYS" -print0)

  log_info "rotate summary: rotated=${rotated} pruned=${pruned} dry_run=${DRY_RUN}"
}
