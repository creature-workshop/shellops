# lib/compile/api.sh (module)

The compile step: the type plugins git tracks under PROJ/lib, lowered to
their plain functions in a work tree, and every library module's tree
beside them, packed as PROJ's bundle, .ops/@, the one file the importer's
tree is unpacked from (ADR 000038). A type plugin, <name>.type.op.sh,
lowers to its path with .op.sh as .sh. A module compiles to its tree, the
document help and the reference render from, and is still imported from its
source until the engine compiles it. A plugin of another kind compiles to
nothing: its kind loads it. Beside them the bundle carries the owner's
seed, the number its OPX ids are drawn from, minted by the first compile
and carried by every one after, so a compile never changes an id (ADR
000035). A source path here is relative to PROJ, and a compiled path is
relative to the tree, the way the bundle carries it and the importer places
it.

  compile__compiled_path lib/structs/types/int.type.op.sh
    ->  lib/structs/types/int.type.sh
  compile__tree_path lib/git/api.sh
    ->  lib/git/api.tree.json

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

Prints the path, relative to the compiled tree, the type plugin <file>
lowers to: its own path with .op.sh as .sh. A module's path is itself, the
prefix compile__tree_path turns into the tree.

### `compile__source_of`

Prints the source the compiled copy <path> was written from: the type
plugin a .type.sh lowers, or the module a .tree.json is the tree of.

  compile__source_of lib/types/seconds.type.sh  ->  lib/types/seconds.type.op.sh
  compile__source_of lib/git/api.tree.json      ->  lib/git/api.sh

### `compile__compiled_text`

Prints the lowered form of the type plugin <file>, failing with the
lowering's diagnostics when it does not lower.

### `compile__plugin_name`

Prints the plugin name <file> carries: its filename without the directory
and the .type.op.sh suffix.

### `compile__write`

Writes what the source <file> compiles to under the work tree <tree>,
naming the path it wrote. A type plugin lowers; a module writes its tree.
Fails when a type plugin does not lower.

Usage: compile__write <file> <tree>

### `compile__write_type`

Writes the lowered form of the type plugin <file> under the work tree
<tree>, naming the path it wrote. Fails when the plugin does not lower.

Usage: compile__write_type <file> <tree>

### `compile__write_tree`

Writes the tree of the module <file> under the work tree <tree>, naming
the path it wrote.

Usage: compile__write_tree <file> <tree>

### `compile__compiled_lib`

Prints the compiled tree's lib/, relative to PROJ: .ops/__unp@cked__/lib,
where the bundle unpacks library files and the trees sit.

### `compile__bundle`

Sets __compile__bundle__file to PROJ's bundle: $PROJ/.ops/@.

### `compile__unpack_bundle`

Unpacks PROJ's bundle into the directory <dir>, and leaves it empty when
PROJ carries no bundle.

Usage: compile__unpack_bundle <dir>

### `compile__stage`

Fills the work tree <tree> a bundle is packed from. With the newline-separated
<files>, the bundle's own tree with those sources compiled over it; with
none, every module and type plugin git tracks under PROJ/lib compiled into
an empty tree, so a source that is gone leaves it. Fails when any source
does not compile, after trying them all.

Usage: compile__stage <tree> <files>

### `compile__seed`

Puts the owner's seed in the work tree <tree>: the one the bundle carries,
unpacked at <bundled>, or a fresh one when the bundle carries none. A seed
once minted is never minted again, so the ids drawn from it last.

Usage: compile__seed <tree> <bundled>

### `compile__each_source`

Compiles each line of <files> into the work tree <tree>; fails when any
run fails, after running them all.

Usage: compile__each_source <tree> <files>

### `compile__pack`

Bakes the work tree <tree> as PROJ's bundle, naming it, unless the bundle
already carries that tree, unpacked at <bundled>, in which case nothing is
written, so a compile that changes nothing leaves the bundle's bytes and
its time alone. A tree with nothing in it removes the bundle instead, so an
owner with nothing to compile carries none.

Usage: compile__pack <tree> <bundled>

### `compile__differs`

Prints true when the trees <bundled> and <tree> differ in any path or any
file's bytes, false when they carry the same files.

Usage: compile__differs <bundled> <tree>

### `compile__remove_bundle`

Removes PROJ's bundle when it carries one, saying so.

### `compile__place`

Puts the work tree <tree> in place as PROJ's compiled tree, where the
importer reads it, and leaves the bundle as it is.

Usage: compile__place <tree>

### `compile__check`

Fails naming each path the tree <bundled>, unpacked from PROJ's bundle, and
the fresh work tree <tree> disagree on: a path in the work tree alone is
not compiled, one in the bundle alone is left behind by a source that is
gone, and one in both that differs is stale. Every finding is named
before the verdict. A bundle that is missing while the work tree holds
anything fails naming the bundle itself, since that is what a deleted or
untracked .ops/@ looks like.

Usage: compile__check <bundled> <tree>

### `compile__paths_of_either`

Prints every path under either tree, once each, in LC_ALL=C order.

Usage: compile__paths_of_either <a> <b>

## Private functions

- `__compile__check_path`

## Constants and variables

### `__compile__KIND` (private constant)

What a source under lib/ is to the compile.

