#!/usr/bin/env bash
# install-cron.sh - install/replace/remove the maint.sh cron block idempotently
# Usage: install-cron.sh ["CRON SCHEDULE"] | --remove
set -euo pipefail

LAB_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BEGIN="# BEGIN maint-lab"
END="# END maint-lab"
MODE="${1:-30 2 * * *}"

current="$(crontab -l 2>/dev/null || true)"
cleaned="$(printf '%s\n' "$current" | sed "/^${BEGIN}\$/,/^${END}\$/d")"

{
  if [[ -n "$cleaned" ]]; then printf '%s\n' "$cleaned"; fi
  if [[ "$MODE" != "--remove" ]]; then
    cat <<CRON
${BEGIN}
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
MAILTO=""
${MODE} timeout 1800 ${LAB_ROOT}/bin/maint.sh -c ${LAB_ROOT}/etc/maint.conf all >> ${LAB_ROOT}/var/log/cron.log 2>&1
${END}
CRON
  fi
} | crontab -
if [[ "$MODE" == "--remove" ]]; then
  echo "maint-lab cron block removed"
else
  echo "maint-lab cron block installed with schedule: ${MODE}"
fi
