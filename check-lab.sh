#!/usr/bin/env bash
# check-lab.sh - final validation for the maint.sh lab
set -uo pipefail
LAB="${LAB:-$HOME/maint-lab}"
export LAB
pass=0; fail=0

check() {
  local desc="$1" cmd="$2"
  if bash -c "$cmd" >/dev/null 2>&1; then
    printf 'PASS  %s\n' "$desc"; pass=$((pass + 1))
  else
    printf 'FAIL  %s\n' "$desc"; fail=$((fail + 1))
  fi
}

check "Setup: shellcheck installed"            'command -v shellcheck'
check "Setup: bats 1.10.0 installed"           'bats --version | grep -q "Bats 1.10.0"'
check "T1: common.sh shellcheck-clean"         'cd "$LAB/lib" && shellcheck common.sh'
check "T2: maint.sh shellcheck-clean (-x)"     'cd "$LAB/bin" && shellcheck -x maint.sh'
check "T2: -h exits 0"                         '"$LAB/bin/maint.sh" -h'
check "T2: missing action exits 2"             '"$LAB/bin/maint.sh"; [ $? -eq 2 ]'
check "T2: unknown option exits 2"             '"$LAB/bin/maint.sh" -x rotate; [ $? -eq 2 ]'
check "T3: config.sh shellcheck-clean, no TODO" 'cd "$LAB/lib" && shellcheck config.sh && ! grep -q TODO config.sh'
check "T3: unknown key exits 3"                'f=$(mktemp); cp "$LAB/etc/maint.conf" "$f"; echo BOGUS=1 >> "$f"; "$LAB/bin/maint.sh" -c "$f" -n rotate; rc=$?; rm -f "$f"; [ $rc -eq 3 ]'
check "T3: non-numeric value exits 3"          'f=$(mktemp); cp "$LAB/etc/maint.conf" "$f"; echo RETENTION_DAYS=abc >> "$f"; "$LAB/bin/maint.sh" -c "$f" -n rotate; rc=$?; rm -f "$f"; [ $rc -eq 3 ]'
check "T4: rotate.sh shellcheck-clean"         'cd "$LAB/lib" && shellcheck rotate.sh'
check "T4: rotated archive exists"             'ls "$LAB"/srv/app/logs/app.log.2*.gz'
check "T4: old archive pruned"                 '[ ! -e "$LAB/srv/app/logs/app.log.20240101-000000.gz" ]'
check "T5: backup.sh/lock.sh shellcheck-clean" 'cd "$LAB/lib" && shellcheck backup.sh lock.sh'
check "T5: latest backup checksum verifies"    'cd "$LAB/var/backups" && l=$(ls -1t backup-*.tar.gz | head -n1) && sha256sum -c --quiet "$l.sha256"'
check "T5: retention respected (<= 3)"         '[ "$(ls "$LAB"/var/backups/backup-*.tar.gz | wc -l)" -le 3 ]'
check "T5: no leftover temp dirs"              '[ -z "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name "maint-backup.*")" ]'
check "T6: health.sh shellcheck-clean"         'cd "$LAB/lib" && shellcheck health.sh'
check "T6: health action passes"               '"$LAB/bin/maint.sh" health'
check "T7: bats suite passes"                  'bats --tap "$LAB/tests"'
check "T8: install-cron.sh shellcheck-clean"   'shellcheck "$LAB/bin/install-cron.sh"'
check "T8: exactly one cron block"             '[ "$(crontab -l | grep -c "# BEGIN maint-lab")" -eq 1 ]'
check "T8: cron command has run the job"       'test -s "$LAB/var/log/cron.log"'
check "T8: journal has maint-sh entries"       'sudo journalctl -t maint-sh -q --no-pager -n 1 | grep -q .'

echo "----------------------------------------"
echo "passed: ${pass}  failed: ${fail}"
[ "$fail" -eq 0 ]
