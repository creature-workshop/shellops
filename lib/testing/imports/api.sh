#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/language/api.sh" \
  "$SHELLOPS_DIR/lib/testing/imports/registry.sh" \
  "$SHELLOPS_DIR/lib/testing/imports/scan.sh" \
  "$SHELLOPS_DIR/lib/testing/imports/providers.sh"

: <<'DOC'
The import graph of a project: which tracked file loads which, read from the
source by the provider registered for each file's language.

  testing_import_edges   the edges among a set of tracked files

Usage:
  import "$SHELLOPS_DIR/lib/testing/imports/api.sh"

  testing_import_edges "$(@split "$(git_tracked_files "$PROJ")")"
DOC

__imports__EDGES="$SHELLOPS_DIR/lib/testing/imports/edges.jq"
__imports__FILES_OF_LANGUAGE="$SHELLOPS_DIR/lib/testing/imports/files_of_language.awk"
__imports__NL="
"

: <<'DOC'
Prints the loads among the tracked <files> (a struct array of $PROJ-relative
paths) as a struct array of {from, to} edges, sorted and unique. Each
language with a provider is read in one pass; a file of a language with no
provider loads nothing as far as this graph knows.

  testing_import_edges '["lib/git/api.sh", "lib/structs/api.sh", "README.md"]'
  ->  [{"from": "lib/git/api.sh", "to": "lib/structs/api.sh"}]

Usage: testing_import_edges <files>
DOC
testing_import_edges() {
  __testing_import_edges__paths="$(@join "$1" "$__imports__NL")" || return 1
  __testing_import_edges__lines="$(language_of_paths \
    "$PROJ" \
    "$__testing_import_edges__paths"
  )" || return 1

  @reduce __imports__edges_of_language \
    "$(imports_provider_languages)" \
    "$(@arr)" \
    "$1" \
    "$__testing_import_edges__lines"
}

: <<'DOC'
@reduce callback: adds the edges among one language's files to the
accumulator.

args:
  $1  The accumulator (the edges so far)
  $2  The language (wrapped)
  $3  The tracked files (struct array)
  $4  The language lines (from language_of_paths)
DOC
__imports__edges_of_language() {
  __imports__edges_of_language__language="$(@unwrap "$2")"
  __imports__edges_of_language__provider="$(imports_provider_for \
    "$__imports__edges_of_language__language"
  )"
  __imports__edges_of_language__files="$(__imports__files_of_language \
    "$4" \
    "$__imports__edges_of_language__language"
  )"
  __imports__edges_of_language__edges="$(__imports__edges_read_by \
    "$__imports__edges_of_language__provider" \
    "$__imports__edges_of_language__files" \
    "$3"
  )" || return 1

  @concat "$1" "$__imports__edges_of_language__edges"
}

: <<'DOC'
Prints the paths in the language <lines> whose language is <language>, one
per line.

Usage: __imports__files_of_language <lines> <language>
DOC
__imports__files_of_language() {
  printf '%s\n' "$1" \
    | awk \
      -v language="$2" \
      -f "$__imports__FILES_OF_LANGUAGE"
}

: <<'DOC'
Prints the edges the provider <id> reads among <files> (one per line,
$PROJ-relative), resolved against the <tracked> files (struct array).

Usage: __imports__edges_read_by <id> <files> <tracked>
DOC
__imports__edges_read_by() {
  __imports__edges_read_by__targets="$(imports_scan_targets \
    "$PROJ" \
    "$(imports_provider_loaders "$1")" \
    "$2"
  )" || return 1
  __imports__edges_read_by__lines="$(@split "$__imports__edges_read_by__targets")" || return 1

  # The tracked tree is as large as the repository, past what one jq argument
  # may hold, so it follows the lines on the filter's stdin as a second document.
  @jq "$__imports__EDGES" "$__imports__edges_read_by__lines$__imports__NL$3" \
    --argjson roots "$(imports_provider_roots "$1")" \
    --arg proj "$PROJ"
}
