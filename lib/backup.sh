# shellcheck shell=bash
# backup.sh - verified tar.gz backups with retention

do_backup() {
  local stamp name tmpdir old srcs=() rel=()
  require_cmd tar gzip sha256sum mktemp hostname

  read -ra srcs <<< "$BACKUP_SOURCES"
  rel=("${srcs[@]#/}")
  stamp="$(date '+%Y%m%d-%H%M%S')"
  name="backup-$(hostname -s)-${stamp}.tar.gz"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "DRY-RUN: would archive ${srcs[*]} to ${BACKUP_DIR}/${name}"
    return 0
  fi

  mkdir -p -- "$BACKUP_DIR"
  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/maint-backup.XXXXXX")"
  CLEANUP_PATHS+=("$tmpdir")

  log_info "archiving: ${srcs[*]}"
  tar -C / -czf "${tmpdir}/${name}" --exclude='*.tmp' -- "${rel[@]}"
  tar -tzf "${tmpdir}/${name}" > /dev/null
  (cd "$tmpdir" && sha256sum "$name" > "${name}.sha256")

  mv -- "${tmpdir}/${name}" "${tmpdir}/${name}.sha256" "$BACKUP_DIR/"
  (cd "$BACKUP_DIR" && sha256sum -c --quiet "${name}.sha256")
  log_info "backup ok: ${BACKUP_DIR}/${name} ($(du -h "${BACKUP_DIR}/${name}" | cut -f1))"

  while IFS= read -r old; do
    log_info "prune backup: ${old}"
    rm -f -- "${BACKUP_DIR}/${old}" "${BACKUP_DIR}/${old}.sha256"
  done < <(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'backup-*.tar.gz' -printf '%T@ %f\n' \
             | sort -rn | awk -v keep="$BACKUP_KEEP" 'NR > keep { print $2 }')
}
