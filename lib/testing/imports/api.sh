#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/language/api.sh" \
  "$SHELLOPS_DIR/lib/testing/imports/registry.sh" \
  "$SHELLOPS_DIR/lib/testing/imports/providers.sh"

: <<'MODULE'
The import graph of a project: which tracked file loads which, read from the
source by the provider registered for each file's language.

  testing_import_edges   the edges among a set of tracked files

Usage:
  import "$SHELLOPS_DIR/lib/testing/imports/api.sh"

  testing_import_edges "$(@split "$(git_tracked_files "$PROJ")")"
MODULE

__testing__imports__EDGES_AMONG="$SHELLOPS_DIR/lib/testing/imports/edges_among.jq"
__testing__imports__FILES_OF_LANGUAGE="$SHELLOPS_DIR/lib/testing/imports/files_of_language.awk"
__testing__imports__NL="
"

: <<'PUB_FUN'
Prints the loads among the tracked <files> (a struct array of $PROJ-relative
paths) as a struct array of {from, to} edges, sorted and unique. Each
language with a provider is read in one pass by that provider, and an edge
to a file outside <files> is dropped; a file of a language with no provider
loads nothing as far as this graph knows.

  testing_import_edges '["lib/git/api.sh", "lib/structs/api.sh", "engine/cli/Cargo.toml", "engine/parser/Cargo.toml"]'
  ->  [{"from": "engine/cli/Cargo.toml", "to": "engine/parser/Cargo.toml"},
       {"from": "lib/git/api.sh", "to": "lib/structs/api.sh"}]

Usage: testing_import_edges <files>
PUB_FUN
testing_import_edges() {
  __testing__imports__testing_import_edges__paths="$(@join "$1" "$__testing__imports__NL")" || return 1
  __testing__imports__testing_import_edges__lines="$(language_of_paths \
    "$PROJ" \
    "$__testing__imports__testing_import_edges__paths"
  )" || return 1
  __testing__imports__testing_import_edges__read="$(@reduce __testing__imports__edges_of_language \
    "$(imports_provider_languages)" \
    "$(@arr)" \
    "$__testing__imports__testing_import_edges__lines"
  )" || return 1

  # The tracked tree is as large as the repository, past what one jq argument
  # may hold, so it follows the edges on the filter's stdin as a second document.
  @jq "$__testing__imports__EDGES_AMONG" "$__testing__imports__testing_import_edges__read$__testing__imports__NL$1"
}

: <<'FUN'
@reduce callback: adds the edges among one language's files, as its
provider reads them, to the accumulator.

args:
  $1  The accumulator (the edges so far)
  $2  The language (wrapped)
  $3  The language lines (from language_of_paths)
FUN
__testing__imports__edges_of_language() {
  __testing__imports__edges_of_language__language="$(@unwrap "$2")"
  __testing__imports__edges_of_language__provider="$(imports_provider_for \
    "$__testing__imports__edges_of_language__language"
  )"
  __testing__imports__edges_of_language__files="$(__testing__imports__files_of_language \
    "$3" \
    "$__testing__imports__edges_of_language__language"
  )"
  __testing__imports__edges_of_language__edges="$(imports_provider_edges \
    "$__testing__imports__edges_of_language__provider" \
    "$__testing__imports__edges_of_language__files"
  )" || return 1

  @concat "$1" "$__testing__imports__edges_of_language__edges"
}

: <<'FUN'
Prints the paths in the language <lines> whose language is <language>, one
per line.

Usage: __testing__imports__files_of_language <lines> <language>
FUN
__testing__imports__files_of_language() {
  printf '%s\n' "$1" \
    | awk \
      -v language="$2" \
      -f "$__testing__imports__FILES_OF_LANGUAGE"
}
