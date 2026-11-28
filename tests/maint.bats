#!/usr/bin/env bats
# maint.bats - behaviour tests for maint.sh

setup() {
  LAB_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  SCRIPT="$LAB_ROOT/bin/maint.sh"
  export USE_SYSLOG=0
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/logs" "$T/data" "$T/backups"
  echo "hello" > "$T/data/file.txt"
  CONF="$T/maint.conf"
  cat > "$CONF" <<CONF
APP_LOG_DIR=$T/logs
ROTATE_MIN_KB=1
RETENTION_DAYS=7
BACKUP_SOURCES="$T/data"
BACKUP_DIR=$T/backups
BACKUP_KEEP=2
SERVICES=
HEALTH_URL=
DISK_WARN_PCT=99
LOCK_FILE=$T/maint.lock
CONF
}

make_log() { head -c "$2" /dev/zero | tr '\0' 'x' > "$T/logs/$1"; }

@test "-h prints usage and exits 0" {
  run "$SCRIPT" -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage:"* ]]
}

@test "missing action exits 2" {
  run "$SCRIPT" -c "$CONF"
  [ "$status" -eq 2 ]
  [[ "$output" == *"exactly one ACTION"* ]]
}

@test "unknown option exits 2" {
  run "$SCRIPT" -x rotate
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown option: -x"* ]]
}

@test "-c without argument exits 2" {
  run "$SCRIPT" -c
  [ "$status" -eq 2 ]
  [[ "$output" == *"requires an argument"* ]]
}

@test "unknown action exits 2" {
  run "$SCRIPT" -c "$CONF" reboot
  [ "$status" -eq 2 ]
}

@test "unknown config key exits 3" {
  echo "BOGUS_KEY=1" >> "$CONF"
  run "$SCRIPT" -c "$CONF" rotate
  [ "$status" -eq 3 ]
  [[ "$output" == *"unknown key: BOGUS_KEY"* ]]
}

@test "non-numeric RETENTION_DAYS exits 3" {
  echo "RETENTION_DAYS=abc" >> "$CONF"
  run "$SCRIPT" -c "$CONF" rotate
  [ "$status" -eq 3 ]
}
@test "config values are never executed" {
  echo 'ROTATE_MIN_KB=$(touch '"$T"'/pwned)' >> "$CONF"
  run "$SCRIPT" -c "$CONF" rotate
  [ "$status" -eq 3 ]
  [ ! -e "$T/pwned" ]
}

@test "dry-run rotate changes nothing" {
  make_log app.log 4096
  run "$SCRIPT" -n -c "$CONF" rotate
  [ "$status" -eq 0 ]
  [ "$(stat -c %s "$T/logs/app.log")" -eq 4096 ]
  [ "$(find "$T/logs" -name '*.gz' | wc -l)" -eq 0 ]
}

@test "rotate compresses and truncates large logs only" {
  make_log app.log 4096
  make_log small.log 100
  run "$SCRIPT" -c "$CONF" rotate
  [ "$status" -eq 0 ]
  [ "$(find "$T/logs" -name 'app.log.*.gz' | wc -l)" -eq 1 ]
  [ ! -s "$T/logs/app.log" ]
  [ "$(stat -c %s "$T/logs/small.log")" -eq 100 ]
}
@test "rotate prunes archives older than RETENTION_DAYS" {
  echo old | gzip > "$T/logs/x.log.20200101-000000.gz"
  touch -d '30 days ago' "$T/logs/x.log.20200101-000000.gz"
  echo new | gzip > "$T/logs/x.log.20240101-000000.gz"
  touch -d '2 days ago' "$T/logs/x.log.20240101-000000.gz"
  run "$SCRIPT" -c "$CONF" rotate
  [ "$status" -eq 0 ]
  [ ! -e "$T/logs/x.log.20200101-000000.gz" ]
  [ -e "$T/logs/x.log.20240101-000000.gz" ]
}
@test "backup creates a verified archive without *.tmp files" {
  echo junk > "$T/data/junk.tmp"
  run "$SCRIPT" -c "$CONF" backup
  [ "$status" -eq 0 ]
  archive="$(find "$T/backups" -name 'backup-*.tar.gz')"
  [ -n "$archive" ]
  (cd "$T/backups" && sha256sum -c --quiet "$(basename "$archive").sha256")
  count="$(tar -tzf "$archive" | grep -c '\.tmp$' || true)"
  [ "$count" -eq 0 ]
}

@test "backup keeps only BACKUP_KEEP archives" {
  for i in 1 2 3; do
    run "$SCRIPT" -c "$CONF" backup
    [ "$status" -eq 0 ]
    sleep 1
  done
  [ "$(find "$T/backups" -name 'backup-*.tar.gz' | wc -l)" -eq 2 ]
  [ "$(find "$T/backups" -name 'backup-*.sha256' | wc -l)" -eq 2 ]
}

@test "second instance is refused with exit 4" {
  flock -n "$T/maint.lock" sleep 2 3>&- &
  sleep 0.5
  run "$SCRIPT" -c "$CONF" rotate
  wait
  [ "$status" -eq 4 ]
}

@test "failing health check exits 10" {
  echo "HEALTH_URL=http://127.0.0.1:9/" >> "$CONF"
  run "$SCRIPT" -c "$CONF" health
  [ "$status" -eq 10 ]
  [[ "$output" == *"returned 000"* ]]
}

@test "_require_int handles leading zeros and rejects text" {
  source "$LAB_ROOT/lib/common.sh"
  source "$LAB_ROOT/lib/config.sh"
  FOO=08
  run _require_int FOO 1 10
  [ "$status" -eq 0 ]
  FOO=abc
  run _require_int FOO 1 10
  [ "$status" -eq 3 ]
}
