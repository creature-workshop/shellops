#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/api.sh"

: <<'MODULE'
A private name in a library file begins with that file's module path, so a
caller outside the module cannot spell it.
MODULE

: <<'PUB_FUN'
Prints each private name in <files...> that does not begin with the file's
module path. A library file's module path is the directories under lib/ or
interpreter/ joined by __. A plugin role's bindings stay __<plugin>_<role>__.

Usage: lint__private_name <opts> <files...>
PUB_FUN
lint__private_name() {
  shift
  __lint__private_name__hits="$(lint_call_with_existing __lint__private_name__scan "$@")"
  @defined "$__lint__private_name__hits" || return 0

  log "$__lint__private_name__hits"
  return 1
}

: <<'FUN'
Scans <files...> for a private name outside its module path.
FUN
__lint__private_name__scan() {
  awk \
    -v root="$PROJ" \
    -f "$SHELLOPS_DIR/lib/lint/scan.awk" \
    -f "$SHELLOPS_DIR/lib/lint/name_prefix.awk" \
    -f "$SHELLOPS_DIR/lib/lint/private_name.awk" \
    "$@"
}
