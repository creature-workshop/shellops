# lib/self/bundle.sh

*Undocumented.*

## Public functions

### `self__bundle__path`

Sets __self__bundle__path__file to the bundle of the owner <dir>:
<dir>/.ops/@. Sets a variable rather than printing, so the question every
shell asks at startup forks nothing.

  self__bundle__path "$SHELLOPS_DIR"  ->  $SHELLOPS_DIR/.ops/@

Usage: self__bundle__path <owner>

### `self__bundle__files`

Prints every file under the tree <dir>, one per line, as a path relative to
<dir> in LC_ALL=C order, the order a bundle carries them in. Prints nothing
when <dir> does not exist.

  self__bundle__files .ops/__unp@cked__
    ->  lib/structs/types/bool.type.sh
        lib/structs/types/int.type.sh

Usage: self__bundle__files <dir>

### `self__bundle__collisions`

Prints every file under the tree <dir> a bundle cannot carry, one per line
as a path relative to <dir>: the files holding the heredoc delimiter as a
line of their own. Prints nothing when every file can be carried.

Usage: self__bundle__collisions <dir>

### `self__bundle__pack`

Prints the bundle of the tree <dir> as the shell program it is, before
compression. Fails, naming each file and the delimiter, when a file holds
the heredoc delimiter as a line of its own.

Usage: self__bundle__pack <dir>

### `self__bundle__bake`

Writes the bundle of the tree <dir> to <file>, compressed. Fails, writing
nothing, when the tree cannot be packed.

Usage: self__bundle__bake <dir> <file>

### `self__bundle__unpack`

Replaces the tree at <dir> with the files the bundle <file> carries. The
bundle runs in a fresh directory that takes the tree's place only once it
is whole, so an unpack that dies leaves the tree as it was, and one that
finishes leaves nothing an earlier unpack wrote. Two shells unpacking the
same bundle at once each end with the same whole tree.

Usage: self__bundle__unpack <file> <dir>

### `self__bundle__ensure`

Lays the compiled trees of shellops and of the project down where each is
missing or older than its bundle, and leaves the rest alone. What .envrc
runs before the structs library reads its scalars out of the tree, and so
what every entrypoint runs, ops install included: the first shell after a
checkout, a pull or a compile unpacks, and every shell after it asks the
disk one question per owner and forks nothing. A tree newer than its
bundle stands, which is what keeps one ops compile --unpacked wrote in
place.

Fails, saying how to get it back, when shellops itself carries no bundle:
its struct scalars are bundled, so no shell loads without it.

Usage: self__bundle__ensure

## Private functions

`__self__bundle__entry`, `__self__bundle__dir_of`, `__self__bundle__close_line`, `__self__bundle__compress`, `__self__bundle__expand`, `__self__bundle__write`, `__self__bundle__extract`, `__self__bundle__place`, `__self__bundle__absolute`, `__self__bundle__ensure_owner`, `__self__bundle__current`

