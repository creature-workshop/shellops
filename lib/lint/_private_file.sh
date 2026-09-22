#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/api.sh"

: <<'FRAGMENT'
A file imported only by its own module is named with a leading _.
FRAGMENT

: <<'PUB_FUN'
Prints each library file in <files...> that is imported only from its own
directory and whose name does not begin with _. A file nothing imports is
not judged. A plugin, a template and an entrypoint are not judged.

Usage: lint__private_file <opts> <files...>
PUB_FUN
lint__private_file() {
  shift
  __lint__private_file__hits="$(lint__call_with_existing __lint__private_file__scan "$@")"
  @defined "$__lint__private_file__hits" || return 0

  log "$__lint__private_file__hits"
  return 1
}

: <<'FUN'
Scans <files...> for a private file whose name does not begin with _.
FUN
__lint__private_file__scan() {
  awk \
    -v root="$PROJ" \
    -f "$SHELLOPS_DIR/lib/lint/scan.awk" \
    -f "$SHELLOPS_DIR/lib/lint/name_prefix.awk" \
    -f "$SHELLOPS_DIR/lib/lint/private_file.awk" \
    "$@"
}
