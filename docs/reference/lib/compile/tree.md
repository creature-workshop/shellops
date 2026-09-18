# lib/compile/tree.sh (fragment)

A library module's tree: the compiled document help and the reference render
from (ADR 000034), written beside the module's compiled copy as
<path>.tree.json. The tree is produced by lib/compile/tree.awk, the shell-side
lowering that stands in until the engine lowers library modules; the engine
takes it over by shadow, one producer of record at a time.

  compile__tree_path lib/git/api.sh  ->  .ops/__compiled__/lib/git/api.tree.json

## Public functions

### `compile__tree_path`

Prints the path, relative to PROJ, the tree of the module <file> is written
to: the compiled copy's path with .sh as .tree.json.

### `compile__tree_text`

Prints the tree of the module <file>: one JSON document, the module node
with a node per root function and per documented root constant or variable,
each carrying its doc leaf and its contract.

### `compile__has_tree`

Prints true when the source <file> has a tree, false otherwise: a module
does; a type plugin does not, since its roles' docs are the kind's to carry,
and a template for an entrypoint does not, since it is no module.

## Private functions


