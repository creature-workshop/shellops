# lib/import.api.sh

*Undocumented.*

## Public functions

### `import`

Loading libraries: import sources each file it is given, in order, and fails
on the first one that does not exist.

A library load is definitions, not steps, so a DEBUG trap has nothing to
report about one. Under functrace (set -T, which bats turns on so its trap can
report a stack trace) import lifts the trap for the duration of the load and
puts both back before returning; without functrace it touches nothing.

A library module is named by its path under an owner's lib/, and what is
sourced is its compiled copy under that owner's .ops/__unp@cked__/ when the
engine has produced one (ADR 000013, ADR 000037, ADR 000038), and the module
itself otherwise: one builtin test per import, no fork. A plugin, *.op.sh, and
a path outside a library are sourced as given.

### `import__compiled_root`

Sets __import__compiled_root__path to the compiled tree of the owner <dir>:
<dir>/.ops/__unp@cked__. Sets a variable rather than printing, so a load
forks nothing.

  import__compiled_root "$SHELLOPS_DIR"  ->  $SHELLOPS_DIR/.ops/__unp@cked__

Usage: import__compiled_root <owner>

### `import__compiled_path`

Sets __import__compiled_path__path to the compiled copy of the library
module <path>: <owner>/.ops/__unp@cked__/<path relative to the owner>, the owner
being SHELLOPS_DIR when the path sits under it and PROJ otherwise. Empty
when the path is under neither owner's lib/. Sets a variable rather than
printing, so a load forks nothing.

  import__compiled_path "$SHELLOPS_DIR/lib/git/api.sh"
    ->  $SHELLOPS_DIR/.ops/__unp@cked__/lib/git/api.sh

Usage: import__compiled_path <path>

### `import__glob`

*Undocumented.*

## Private functions

- `__import__each`
- `__import__resolve`
- `__import__placed`
- `__import__untraced`

