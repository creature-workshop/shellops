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
sourced is its compiled copy under that owner's .ops/__compiled__/ (ADR 000013,
ADR 000033): the engine's output, or a shim sourcing the module itself. A
missing copy fails naming it, never a silent read of the source. A plugin,
*.op.sh, and a path outside a library are sourced as given.

### `import_compiled_path`

Sets __import_compiled_path__path to the compiled copy of the library
module <path>: <owner>/.ops/__compiled__/<path relative to the owner>, the owner
being SHELLOPS_DIR when the path sits under it and PROJ otherwise. Empty
when the path is under neither owner's lib/. Sets a variable rather than
printing, so a load forks nothing.

  import_compiled_path "$SHELLOPS_DIR/lib/git/api.sh"
    ->  $SHELLOPS_DIR/.ops/__compiled__/lib/git/api.sh

Usage: import_compiled_path <path>

### `import_glob`

*Undocumented.*

## Private functions

`__import__each`, `__import__resolve`, `__import__untraced`

