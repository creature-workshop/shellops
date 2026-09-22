#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/args/api.sh" \
  "$SHELLOPS_DIR/lib/lint/registry.sh"

: <<'FRAGMENT'
Finds and loads every lint check.

A check lives in a file named <name>.check.op.sh somewhere under lib/. Sourcing
this file finds them all, imports each one and registers it under the name in
its filename. Nothing lists the checks anywhere: to add one, add the file. The
files load in sorted path order, so the checks run and --list prints in the
same order on every machine.
FRAGMENT

: <<'PUB_FUN'
Finds every *.check.op.sh under <root>, imports each and registers it under
the name its filename carries, in sorted path order. Fails when a plugin does
not load.

Usage: lint__load_checks <root>
PUB_FUN
lint__load_checks() {
  __lint__load_checks__files="$(
    find "$1" -name '*.check.op.sh' \
      | LC_ALL=C sort
  )"

  args__call_with_lines __lint__checks__load_each "$__lint__load_checks__files"
}

: <<'FUN'
Imports each plugin <file> and registers the check it defines. Runs in the
importing shell, not a pipeline, so the functions a plugin defines stay
defined.
FUN
__lint__checks__load_each() {
  for __lint__checks__load_each__file in "$@"; do
    import "$__lint__checks__load_each__file" || return 1
    lint__load_check "$(lint__check_name_of "$__lint__checks__load_each__file")" || return 1
  done
}

: <<'PUB_FUN'
Prints the check name a plugin <file> carries: its filename without the
directory and without the .check.op.sh suffix.

    lint__check_name_of lib/lint/doc-comment.check.op.sh  ->  doc-comment
PUB_FUN
lint__check_name_of() {
  __lint__check_name_of__base="${1##*/}"
  printf '%s\n' "${__lint__check_name_of__base%.check.op.sh}"
}

lint__load_checks "$SHELLOPS_DIR/lib"
