# lib/compile/api.sh (module)

The compile step: every library module has its compiled copy under the
owner's .ops/__compiled__/, the tree import resolves through (ADR 000013,
ADR 000033). A type plugin, <name>.type.op.sh, is lowered to its plain
functions; every other module gets a shim, one line sourcing the module
through its owner, until the engine compiles it, and its tree beside the
shim (tree.sh), the document help and the reference render from. A plugin
of another kind gets nothing: its kind loads it. The paths here are relative to PROJ, and
the compiled path of a source comes from the importer's placement, so the
two never disagree on where the tree is.

  compile__compiled_path lib/structs/types/int.type.op.sh
    ->  .ops/__compiled__/lib/structs/types/int.type.sh
  compile__compiled_path lib/git/api.sh
    ->  .ops/__compiled__/lib/git/api.sh

## Public functions

### `compile__source_kind`

Prints what the source <file> is to the compile: the enum's TYPE for a
type plugin, PLUGIN for a plugin of another kind, MODULE for any other
library file.

### `compile__sources`

Prints every source git tracks under PROJ/lib that the compile writes a
copy for, one per line: the modules and the type plugins, never a plugin of
another kind and never a test fixture, which a suite lowers for itself.

### `compile__compiled_path`

Prints the path, relative to PROJ, the compiled copy of the source <file>
is written to: where the importer places it, with .op.sh as .sh for a type
plugin.

### `compile__compiled_text`

Prints the compiled copy of the source <file>: the lowered form of a type
plugin, failing with the lowering's diagnostics when it does not lower, or
the shim of a module.

### `compile__plugin_name`

Prints the plugin name <file> carries: its filename without the directory
and the .type.op.sh suffix.

### `compile__shim`

Prints the shim for the module <file>, the template shim.sh.template with
the module, its owner's variable and its reason for staying a shim filled
in; the reason line goes when the module gives none.

  compile__shim lib/git/api.sh
    ->  . "$SHELLOPS_DIR/lib/git/api.sh", under the generated header

### `compile__shim_reason`

Prints the module <file>'s '# shim: <reason>' line when it has one.

### `compile__owner_variable`

Prints the name of the variable a shim sources its module through:
SHELLOPS_DIR when PROJ is the shellops tree itself, PROJ otherwise, so the
shim holds wherever the tree is checked out.

### `compile__shim_is_marked`

Prints true when the module <file> says why it stays a shim, false when it
does not; a type plugin is never a shim and prints true.

### `compile__unmarked_shims`

Prints every module among the lines of <files> that would be an unmarked
shim, one per line.

### `compile__write`

Writes the compiled copy of the source <file> under the compiled tree,
naming the file it wrote. Fails when the source does not compile.

### `compile__write_tree`

Writes the tree of the module <file> beside its compiled copy, naming the
file it wrote.

### `compile__check`

Fails naming the compiled copy of the source <file> when it is missing or
differs from what the source compiles to now.

### `compile__check_tree`

Fails naming the tree of the module <file> when it is missing or differs
from what the module lowers to now.

### `compile__left_behind`

Prints every file under the compiled tree's lib/ whose source is gone, one
per line: a module with no lib/ file of that path, a tree with no module,
or a lowered type with no plugin.

### `compile__compiled_lib`

Prints the compiled tree's lib/, relative to PROJ, where the importer
places it: .ops/__compiled__/lib.

### `compile__source_of`

Prints the source the compiled copy <file> was written from, when it still
exists: the module at the same path, the module a .tree.json is the tree of,
or the type plugin a .type.sh lowers.

### `compile__remove_left_behind`

Removes every compiled copy whose source is gone, naming each.

### `compile__check_left_behind`

Fails naming each compiled copy whose source is gone.

## Private functions


## Constants and variables

### `__compile__KIND` (private constant)

What a source under lib/ is to the compile.

