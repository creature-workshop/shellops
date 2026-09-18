#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/args/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Reading the crates a Cargo manifest depends on, from the manifest alone.

One awk pass over every manifest (manifest_deps.awk) records each dependency
that names a path, each that defers to the workspace, and each path the
workspace root declares; edges.jq then resolves every one to the manifest it
names, so no cargo has to be installed to read the graph.
FRAGMENT

__imports_cargo__DIR="$SHELLOPS_DIR/lib/testing/imports/cargo"

: <<'PUB_FUN'
Prints the dependencies among the manifests in <files> (one per line,
$PROJ-relative) as a struct array of {from, to} edges between manifests,
project-relative and unique. A dependency fetched from a registry, or a
`workspace = true` one the root declares without a path, carries no edge.

  imports_cargo_edges 'engine/Cargo.toml
  engine/cli/Cargo.toml
  engine/parser/Cargo.toml'
  ->  [{"from": "engine/cli/Cargo.toml", "to": "engine/parser/Cargo.toml"}]

Usage: imports_cargo_edges <files>
PUB_FUN
imports_cargo_edges() {
  __imports_cargo_edges__records="$(
    cd "$PROJ" || exit 1
    args_call_with_lines __imports_cargo__awk "$1"
  )" || return 1
  __imports_cargo_edges__lines="$(@split "$__imports_cargo_edges__records")" || return 1

  @jq "$__imports_cargo__DIR/edges.jq" "$__imports_cargo_edges__lines"
}

: <<'FUN'
Runs the manifest reader over <manifests...> in the current directory.
Prints nothing for no manifests.

Usage: __imports_cargo__awk [manifest...]
FUN
__imports_cargo__awk() {
  [ "$#" -gt 0 ] || return 0

  awk -f "$__imports_cargo__DIR/manifest_deps.awk" "$@"
}
