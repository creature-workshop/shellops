# lib/testing/imports/cargo/manifests.sh (fragment)

Reading the crates a Cargo manifest depends on, from the manifest alone.

One awk pass over every manifest (manifest_deps.awk) records each dependency
that names a path, each that defers to the workspace, and each path the
workspace root declares; edges.jq then resolves every one to the manifest it
names, so no cargo has to be installed to read the graph.

## Public functions

### `testing__imports__cargo__edges`

Prints the dependencies among the manifests in <files> (one per line,
$PROJ-relative) as a struct array of {from, to} edges between manifests,
project-relative and unique. A dependency fetched from a registry, or a
`workspace = true` one the root declares without a path, carries no edge.

  testing__imports__cargo__edges 'engine/Cargo.toml
  engine/cli/Cargo.toml
  engine/parser/Cargo.toml'
  ->  [{"from": "engine/cli/Cargo.toml", "to": "engine/parser/Cargo.toml"}]

Usage: testing__imports__cargo__edges <files>

## Private functions

- `__testing__imports__cargo__awk`

