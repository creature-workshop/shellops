#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/api.sh"

: <<'MODULE'
A private name in a library file begins with its owner's path: a function or
a constant with the module's, so a caller outside the module cannot spell it,
and a function's variable with the function's.
MODULE

: <<'PUB_FUN'
Prints each private name in <files...> that does not begin with its owner's
path. A library file's module path is the directories under lib/ or
interpreter/ joined by __, and api is never a segment of it. A variable
assigned in a function begins with __<function>__; a plugin role's is
__<plugin>_<role>__. A variable read in a function may also be the module's.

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
    -f "$SHELLOPS_DIR/lib/lint/scope.awk" \
    -f "$SHELLOPS_DIR/lib/lint/private_name.awk" \
    "$@"
}
