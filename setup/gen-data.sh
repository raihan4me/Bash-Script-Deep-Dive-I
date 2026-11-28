#!/usr/bin/env bash
# gen-data.sh - (re)create sample application data for the maint.sh lab
set -euo pipefail

LAB="${LAB:-$HOME/maint-lab}"
LOGS="$LAB/srv/app/logs"
DATA="$LAB/srv/app/data"
WWW="$LAB/srv/www"

mkdir -p "$LOGS" "$DATA/uploads" "$WWW"
rm -f "$LOGS"/*

# gen_log FILE LINES SEED - write a fake application log
gen_log() {
  local file="$1" lines="$2" seed="$3"
  awk -v n="$lines" -v seed="$seed" 'BEGIN {
    srand(seed)
    split("INFO INFO INFO INFO INFO WARN ERROR", lvl, " ")
    for (i = 1; i <= n; i++) {
      printf "2024-05-01T%02d:%02d:%02d %s request id=%07d took=%dms\n",
        int(i / 3600) % 24, int(i / 60) % 60, i % 60,
        lvl[int(rand() * 7) + 1], i, int(rand() * 900) + 5
    }
  }' > "$file"
}

gen_log "$LOGS/app.log"    60000 1
gen_log "$LOGS/worker.log" 40000 2
gen_log "$LOGS/access.log"   200 3

# Previously rotated archives: one old (should be pruned), one recent (should stay)
printf 'old rotated log\n' | gzip > "$LOGS/app.log.20240101-000000.gz"
touch -d '30 days ago' "$LOGS/app.log.20240101-000000.gz"
printf 'recent rotated log\n' | gzip > "$LOGS/worker.log.20240428-000000.gz"
touch -d '3 days ago' "$LOGS/worker.log.20240428-000000.gz"

# Application data to back up
printf 'db_host: 127.0.0.1\ndb_port: 5432\n' > "$DATA/config.yml"
for i in 1 2 3; do head -c 200000 /dev/urandom > "$DATA/uploads/file$i.dat"; done
printf 'scratch data\n' > "$DATA/cache.tmp"

# Web root for the HTTP health check
printf 'OK\n' > "$WWW/health.txt"
printf '<html><body>maint lab</body></html>\n' > "$WWW/index.html"

echo "sample data created under $LAB/srv"
