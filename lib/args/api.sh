#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
The grammar of a command line: what shape a token in argv has, and whether a
flag that takes a value was given one.

Every question here is about one token, or about how many are left. Deciding
what a token means, consuming it, and reporting the error are the parser's,
since only the parser knows what its own flags accept.
DOC

: <<'DOC'
Prints true when <token> is an option rather than a value.

Usage: args_is_flag "$1"
DOC
args_is_flag() {
  case "${1:-}" in
    -*) @true ;;
    *) @false ;;
  esac
}

: <<'DOC'
Prints true when <token> is a positional argument: present, and not an option.

The token after an optional-value flag is the case this answers. A flag there
belongs to the parser's next turn, and the end of argv is not a value either,
so both have to read as false before a parser can treat what is left as its own.

Usage: args_is_positional "${2:-}"
DOC
args_is_positional() {
  if @defined "${1:-}"; then
    @not "$(args_is_flag "$1")"
  else
    @false
  fi
}

: <<'DOC'
Prints true when the flag at the head of <argv> has a token after it to take as
its value.

Called with the parser's remaining argv, flag included, so a value-taking flag
can answer for itself before reading a positional that may not be there.

Usage: args_has_value "$@"
DOC
args_has_value() {
  @succeeds [ "$#" -ge 2 ]
}
