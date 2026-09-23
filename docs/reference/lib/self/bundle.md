# lib/self/bundle.sh (module)

The compiled bundle: an owner's compiled tree as one POSIX shell program,
compressed, at <owner>/.ops/@, tracked in place of the tree, and written
back under <owner>/.ops/__unp@cked__/ by running it through this module
(ADR 000038).

A bundle is the tree and nothing else: each file in LC_ALL=C path order, as
the directory it needs, once per directory, and a call that writes the file's
text from a quoted heredoc. The writer is this module's, defined in the shell
that runs the bundle, and it uses the shell's builtins alone, so an unpack
starts a subprocess per directory and none per file. No mode, owner or time
is recorded, and the compression is this module's own, an LZW in awk
(lib/self/bundle/codes.awk says what it speaks), so one tree bakes to the
same bytes under every awk on every machine and nothing outside POSIX is
needed to read a bundle. A file ends on one newline when it is written
back, whatever it ended on when packed, and a compiled path holds no quote.

  self__bundle__pack .ops/__unp@cked__
    ->  mkdir -p 'lib/structs/types'
        __self__bundle__write 'lib/structs/types/bool.type.sh' <<'__OPS_BUNDLE__'
        ...
        __OPS_BUNDLE__
  self__bundle__bake .ops/__unp@cked__ .ops/@   ->  that, compressed, at .ops/@

.envrc loads this module before the structs library, whose scalars are
themselves bundled, so it speaks in paths and plain shell alone.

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

- `__self__bundle__entry`
- `__self__bundle__dir_of`
- `__self__bundle__close_line`
- `__self__bundle__compress`
- `__self__bundle__expand`
- `__self__bundle__write`
- `__self__bundle__extract`
- `__self__bundle__place`
- `__self__bundle__absolute`
- `__self__bundle__ensure_owner`
- `__self__bundle__current`

