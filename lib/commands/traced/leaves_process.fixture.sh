#!/bin/sh

USAGE="$(cat <<HELP
A stand-in command the tracer tests trace: it starts a process that runs
for two minutes, writes that process's pid to the file named, and exits 3
while the process is still running.

  leaves_process.fixture.sh <pid file>
HELP
)"

main() {
  if [ "$#" -ne 1 ]; then
    # println-check: allow: this program loads no library, so it has no println.
    printf '%s\n' "$USAGE" >&2
    exit 2
  fi
  sleep 120 >/dev/null 2>&1 &
  # println-check: allow: this program loads no library, so it has no println.
  printf '%s\n' "$!" > "$1"
  exit 3
}

main "$@"
