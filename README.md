# Bash-Script-Deep-Dive-I

A hands-on lab for writing robust, production-grade Bash tooling:
strict mode, ERR/EXIT traps, safe config parsing, log rotation,
verified backups, flock locking, health checks, bats-core tests and cron.

## Layout
bin/ maint.sh, install-cron.sh
lib/ common.sh config.sh rotate.sh backup.sh lock.sh health.sh
etc/ maint.conf
setup/ gen-data.sh
tests/ maint.bats
srv/ simulated app logs, data and web root
var/ backups, logs, run

## Quick start
```bash
export LAB="$HOME/maint-lab"
"$LAB/setup/gen-data.sh"     # regenerate sample data
"$LAB/bin/maint.sh" -h       # usage
"$LAB/bin/maint.sh" rotate
"$LAB/bin/maint.sh" backup
"$LAB/bin/maint.sh" health
"$LAB/bin/maint.sh" all
bats --tap "$LAB/tests"      # 16 tests
Exit codes
0 ok · 1 error · 2 usage · 3 config · 4 locked · 5 dependency · 10 health failed
