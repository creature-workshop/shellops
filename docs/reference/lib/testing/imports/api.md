# lib/testing/imports/api.sh (module)

The import graph of a project: which tracked file loads which, read from the
source by the provider registered for each file's language.

  testing__imports__import_edges   the edges among a set of tracked files

Usage:
  import "$SHELLOPS_DIR/lib/testing/imports/api.sh"

  testing__imports__import_edges "$(@split "$(git__tracked_files "$PROJ")")"

## Public functions

### `testing__imports__import_edges`

Prints the loads among the tracked <files> (a struct array of $PROJ-relative
paths) as a struct array of {from, to} edges, sorted and unique. Each
language with a provider is read in one pass by that provider, and an edge
to a file outside <files> is dropped; a file of a language with no provider
loads nothing as far as this graph knows.

  testing__imports__import_edges '["lib/git/api.sh", "lib/structs/api.sh", "engine/cli/Cargo.toml", "engine/parser/Cargo.toml"]'
  ->  [{"from": "engine/cli/Cargo.toml", "to": "engine/parser/Cargo.toml"},
       {"from": "lib/git/api.sh", "to": "lib/structs/api.sh"}]

Usage: testing__imports__import_edges <files>

## Private functions

- `__testing__imports__edges_of_language`
- `__testing__imports__files_of_language`

