# Bash-Script-Deep-Dive-I
Scenario. You are a DevSysOps engineer at a small hosting company. Each application server currently has a fragile cleanup.sh. It has no options and no error handling. Last month it silently filled /tmp with half-written backups. Your team lead wants a replacement with these properties:

Safe by default. It uses strict mode, checks every input, and supports a dry-run mode.
Configurable. It reads a plain KEY=VALUE file and never executes code from that file.
Operable. It logs to stderr, to a log file and to the systemd journal. It returns meaningful exit codes and refuses to run twice at the same time.
Tested. It has an automated bats test suite and is free of shellcheck warnings.
Automated. It runs from cron with absolute paths, a timeout and an idempotent installer.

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
