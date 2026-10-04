#!/bin/sh

USAGE="$(cat <<HELP
A pinned dependency's command, as self__fixture_command_forge publishes it
under cli/: prints its own name and then each argument on a line of its own.

  cli/<command> [args...]
HELP
)"

main() {
  if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    echo "$USAGE"
    exit 0
  fi
  printf '%s\n' "${0##*/}" "$@"
}

main "$@"
