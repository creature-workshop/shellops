#!/bin/sh

: <<'MODULE'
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
MODULE

# The heredoc delimiter every file in a bundle is written from. A file
# holding it as a line of its own cannot be bundled, and packing says so.
__self__bundle__DELIMITER='__OPS_BUNDLE__'

# The function a bundle writes its files with, __self__bundle__write below.
__self__bundle__WRITE='__self__bundle__write'

# The packer and unpacker, awk programs over the codes they share
# (**awk/composition**): the invocation is named once here, in
# __self__bundle__compress and __self__bundle__expand.
__self__bundle__AWK="$SHELLOPS_DIR/lib/self/bundle"

# Where an owner keeps its bundle: the one file under .ops (ADR 000011) that
# is generated and tracked, named with the character the structs API and the
# op adaptors already mark themselves with (ADR 000038).
__self__bundle__FILE='.ops/@'

: <<'PUB_FUN'
Sets __self__bundle__path__file to the bundle of the owner <dir>:
<dir>/.ops/@. Sets a variable rather than printing, so the question every
shell asks at startup forks nothing.

  self__bundle__path "$SHELLOPS_DIR"  ->  $SHELLOPS_DIR/.ops/@

Usage: self__bundle__path <owner>
PUB_FUN
self__bundle__path() {
  __self__bundle__path__file="$1/$__self__bundle__FILE"
}

: <<'PUB_FUN'
Prints every file under the tree <dir>, one per line, as a path relative to
<dir> in LC_ALL=C order, the order a bundle carries them in. Prints nothing
when <dir> does not exist.

  self__bundle__files .ops/__unp@cked__
    ->  lib/structs/types/bool.type.sh
        lib/structs/types/int.type.sh

Usage: self__bundle__files <dir>
PUB_FUN
self__bundle__files() {
  [ -d "$1" ] || return 0
  (cd "$1" && find . -type f) \
    | sed 's|^\./||' \
    | LC_ALL=C sort
}

: <<'PUB_FUN'
Prints every file under the tree <dir> a bundle cannot carry, one per line
as a path relative to <dir>: the files holding the heredoc delimiter as a
line of their own. Prints nothing when every file can be carried.

Usage: self__bundle__collisions <dir>
PUB_FUN
self__bundle__collisions() {
  [ -d "$1" ] || return 0
  find "$1" -type f -exec grep -lxF -- "$__self__bundle__DELIMITER" {} + \
    | sed "s|^$1/||" \
    | LC_ALL=C sort
}

: <<'PUB_FUN'
Prints the bundle of the tree <dir> as the shell program it is, before
compression. Fails, naming each file and the delimiter, when a file holds
the heredoc delimiter as a line of its own.

Usage: self__bundle__pack <dir>
PUB_FUN
self__bundle__pack() {
  __self__bundle__pack__collisions="$(self__bundle__collisions "$1")"
  if @defined "$__self__bundle__pack__collisions"; then
    error "bundle: a file holding $__self__bundle__DELIMITER as a line of its own cannot be carried:"
    log "$__self__bundle__pack__collisions"
    return 1
  fi

  __self__bundle__pack__dir=""
  while IFS= read -r __self__bundle__pack__rel; do
    [ -n "$__self__bundle__pack__rel" ] || continue
    __self__bundle__entry "$1" "$__self__bundle__pack__rel" "$__self__bundle__pack__dir"
    __self__bundle__pack__dir="$__self__bundle__dir_of__dir"
  done <<EOF
$(self__bundle__files "$1")
EOF
}

: <<'FUN'
Prints the bundle's entry for the file <path> of the tree <dir>: the
directory it needs, unless <last> is that directory already, then the
writer call and the file's text in a quoted heredoc. Leaves the file's
directory in __self__bundle__dir_of__dir for the caller to carry to the
next.

  __self__bundle__entry .ops/__unp@cked__ lib/greet.sh ""
    ->  mkdir -p 'lib'
        __self__bundle__write 'lib/greet.sh' <<'__OPS_BUNDLE__'
        hello() { :; }
        __OPS_BUNDLE__

Usage: __self__bundle__entry <dir> <path> <last>
FUN
__self__bundle__entry() {
  __self__bundle__dir_of "$2"
  if [ "$__self__bundle__dir_of__dir" != "$3" ]; then
    printf "mkdir -p '%s'\n" "$__self__bundle__dir_of__dir"
  fi
  printf "%s '%s' <<'%s'\n" "$__self__bundle__WRITE" "$2" "$__self__bundle__DELIMITER"
  cat "$1/$2"
  __self__bundle__close_line "$1/$2"
  printf '%s\n' "$__self__bundle__DELIMITER"
}

: <<'FUN'
Sets __self__bundle__dir_of__dir to the directory of the relative path
<path>, '.' when it names a file at the tree's root. Sets a variable rather
than printing, so a pack forks nothing per file for it.

  __self__bundle__dir_of lib/greet.sh  ->  lib
  __self__bundle__dir_of about.sh      ->  .
FUN
__self__bundle__dir_of() {
  case "$1" in
    */*) __self__bundle__dir_of__dir="${1%/*}" ;;
    *) __self__bundle__dir_of__dir="." ;;
  esac
}

: <<'FUN'
Prints a newline when the file <path> does not end on one, so the heredoc
delimiter that follows its text sits on a line of its own.
FUN
__self__bundle__close_line() {
  if @defined "$(tail -c 1 "$1")"; then
    printf '\n'
  fi
}

: <<'PUB_FUN'
Writes the bundle of the tree <dir> to <file>, compressed. Fails, writing
nothing, when the tree cannot be packed.

Usage: self__bundle__bake <dir> <file>
PUB_FUN
self__bundle__bake() {
  __self__bundle__bake__text="$1.text.$$"
  if ! self__bundle__pack "$1" > "$__self__bundle__bake__text"; then
    rm -f "$__self__bundle__bake__text"
    return 1
  fi
  __self__bundle__compress < "$__self__bundle__bake__text" > "$2"
  rm -f "$__self__bundle__bake__text"
}

: <<'FUN'
Compresses the bundle text on stdin to the code stream on stdout, byte
for byte the same wherever it runs.
FUN
__self__bundle__compress() {
  LC_ALL=C awk \
    -f "$__self__bundle__AWK/codes.awk" \
    -f "$__self__bundle__AWK/pack.awk"
}

: <<'FUN'
Expands the code stream on stdin to the bundle text on stdout. Fails,
saying what it met, on a stream that is no bundle.
FUN
__self__bundle__expand() {
  LC_ALL=C awk \
    -f "$__self__bundle__AWK/codes.awk" \
    -f "$__self__bundle__AWK/unpack.awk"
}

: <<'FUN'
Writes the lines on stdin to the file <path>, with the shell's builtins
alone: what a bundle calls once per file, so an unpack starts no subprocess
for one.

Usage: __self__bundle__write <path> <<'DELIMITER'
FUN
__self__bundle__write() {
  while IFS= read -r __self__bundle__write__line; do
    printf '%s\n' "$__self__bundle__write__line"
  done > "$1"
}

: <<'PUB_FUN'
Replaces the tree at <dir> with the files the bundle <file> carries. The
bundle runs in a fresh directory that takes the tree's place only once it
is whole, so an unpack that dies leaves the tree as it was, and one that
finishes leaves nothing an earlier unpack wrote. Two shells unpacking the
same bundle at once each end with the same whole tree.

Usage: self__bundle__unpack <file> <dir>
PUB_FUN
self__bundle__unpack() {
  __self__bundle__extract "$1" "$2.$$" || return 1
  __self__bundle__place "$2.$$" "$2"
}

: <<'FUN'
Runs the bundle <file>, expanded beside it, in the fresh directory <fresh>,
which it creates, and removes both again when the file does not expand or
the bundle dies partway.

Usage: __self__bundle__extract <file> <fresh>
FUN
__self__bundle__extract() {
  __self__bundle__absolute "$2.sh"
  __self__bundle__extract__script="$__self__bundle__absolute__path"
  rm -rf "$2" "$__self__bundle__extract__script"
  mkdir -p "$2"
  if ! __self__bundle__expand < "$1" > "$__self__bundle__extract__script" 2>/dev/null; then
    rm -rf "$2" "$__self__bundle__extract__script"
    error "$1: is not a bundle; ops compile writes one"
    return 1
  fi
  if ! (cd "$2" && set -e && . "$__self__bundle__extract__script"); then
    rm -rf "$2" "$__self__bundle__extract__script"
    error "$1: did not unpack; the tree it was for is as it was"
    return 1
  fi
  rm -f "$__self__bundle__extract__script"
}

: <<'FUN'
Puts the whole tree <fresh> in place as <dir>: the standing tree moves
aside with one rename and <fresh> moves in with another, so no reader meets
a half-written tree. A copy whose rename still finds <dir> standing, another
shell's having just moved in, lands inside it and is removed.

Usage: __self__bundle__place <fresh> <dir>
FUN
__self__bundle__place() {
  __self__bundle__place__aside="$2.aside.$$"
  mv "$2" "$__self__bundle__place__aside" 2>/dev/null || true
  mv "$1" "$2"
  if [ -d "$2/${1##*/}" ]; then
    rm -rf "${2:?}/${1##*/}"
  fi
  rm -rf "$__self__bundle__place__aside"
}

: <<'FUN'
Sets __self__bundle__absolute__path to <path> as an absolute path, so the
expanded bundle can be sourced from inside the directory it unpacks into.
FUN
__self__bundle__absolute() {
  case "$1" in
    /*) __self__bundle__absolute__path="$1" ;;
    *) __self__bundle__absolute__path="$PWD/$1" ;;
  esac
}

: <<'PUB_FUN'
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
PUB_FUN
self__bundle__ensure() {
  self__bundle__path "$SHELLOPS_DIR"
  if [ ! -f "$__self__bundle__path__file" ]; then
    error "shellops carries no bundle at $__self__bundle__path__file; it is tracked, so 'git checkout -- .ops/@' restores it, and 'ops compile' rebuilds it from lib/"
    return 1
  fi
  __self__bundle__ensure_owner "$SHELLOPS_DIR" || return 1
  if [ "$PROJ" != "$SHELLOPS_DIR" ]; then
    __self__bundle__ensure_owner "$PROJ" || return 1
  fi
}

: <<'FUN'
Unpacks the owner <dir>'s bundle unless its compiled tree already stands
and is no older than the bundle. An owner with no bundle is left alone.

Usage: __self__bundle__ensure_owner <owner>
FUN
__self__bundle__ensure_owner() {
  self__bundle__path "$1"
  [ -f "$__self__bundle__path__file" ] || return 0
  import__compiled_root "$1"
  __self__bundle__current "$__self__bundle__path__file" "$__import__compiled_root__path" && return 0  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks

  __self__bundle__ensure_owner__fresh="$__import__compiled_root__path.$$"  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
  __self__bundle__extract "$__self__bundle__path__file" "$__self__bundle__ensure_owner__fresh" || return 1
  if __self__bundle__current "$__self__bundle__path__file" "$__import__compiled_root__path"; then  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
    rm -rf "$__self__bundle__ensure_owner__fresh"
    return 0
  fi
  __self__bundle__place "$__self__bundle__ensure_owner__fresh" "$__import__compiled_root__path"  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
}

: <<'FUN'
Succeeds when a tree stands at <dir> and is no older than the bundle
<file>, so nothing needs laying down; fails otherwise. Asked once before an
unpack and once after the fresh tree is built, so a shell that finds
another's tree laid down meanwhile drops its own. A status, not a printed
answer, because .envrc asks on every shell and a printed answer is read
through a fork.

Usage: __self__bundle__current <file> <dir>
FUN
# shellcheck disable=SC3013  # -nt is a test every sh in use answers, and the one that costs no fork
__self__bundle__current() {
  [ -d "$2" ] && [ ! "$1" -nt "$2" ]
}
