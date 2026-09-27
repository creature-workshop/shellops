#!/bin/sh

USAGE="$(cat <<HELP
A stand-in test framework the trace map tests hand a spec to: it reads the
source file the spec names on its first line and exits as its second says.

  runner.fixture.sh <spec>
HELP
)"

main() {
  if [ "$#" -ne 1 ]; then
    printf '%s\n' "$USAGE" >&2
    exit 2
  fi
  cat "$(head -n 1 "$1")" >/dev/null
  exit "$(sed -n 2p "$1")"
}

main "$@"
