#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Enforcement for a repository's decision records, the numbered markdown files
under docs/decisions.

A record's number is how every other file cites it, so a number belongs to one
record. Two branches that each take the next free number both look right until
the second one lands; the check here says so on the branch, by reading the
default branch as well as the working tree.
MODULE

__lint__decisions__DIR="docs/decisions"
__lint__decisions__NUMBER_TAKEN="$SHELLOPS_DIR/lib/lint/decisions/number_taken.awk"

: <<'PUB_FUN'
Prints a finding for each of <files...> that is a decision record under PROJ
whose number another record carries: one beside it in the working tree, or one
the default branch has added since HEAD forked from it. A file that is not a
decision record is passed over.

  lint__decisions__adr_number_is_unique "$(@obj)" docs/decisions/000034-a-climb.md
    ->  docs/decisions/000034-a-climb.md:1: number 000034 is taken by 000034-a-bundle.md

Returns 0 when every number is its record's alone, 1 otherwise.

Usage: lint__decisions__adr_number_is_unique <opts> <files...>
PUB_FUN
lint__decisions__adr_number_is_unique() {
  shift

  {
    __lint__decisions__taken_lines
    printf '%s\n' "$@" | __lint__decisions__tagged file
  } | awk \
    -v folder="$__lint__decisions__DIR" \
    -f "$__lint__decisions__NUMBER_TAKEN" \
    >&2
}

: <<'FUN'
Prints a "taken" line for every record that holds its number: each one in
PROJ's working tree, and each one the default branch has added since HEAD
forked from it.
FUN
__lint__decisions__taken_lines() {
  {
    find "$PROJ/$__lint__decisions__DIR" -name '*.md' 2>/dev/null
    GIT_REPO="$PROJ" git__added_upstream \
      "origin/$(GIT_REPO="$PROJ" git_default_branch)" \
      "$__lint__decisions__DIR"
  } | LC_ALL=C sort | __lint__decisions__tagged taken
}

: <<'FUN'
Reads paths on stdin and prints each as "<tag><TAB><path>".
FUN
__lint__decisions__tagged() {
  while IFS= read -r __lint__decisions__tagged__path; do
    printf '%s\t%s\n' "$1" "$__lint__decisions__tagged__path"
  done
}
