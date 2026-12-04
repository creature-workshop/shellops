#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/args/lines.sh" \
  "$SHELLOPS_DIR/lib/os/symlink.sh"

: <<'MODULE'
The symbolic links that a repository asks for with the `symlink` key of an
entry for a git tree (ADR 000069). Each link is inside the repository and
leads to the tree in the repository's cache. The target is relative, so
the repository can move with its cache.

The boot calls this module after the structs library loads, with the
records that the pins files gave (lib/self/pins.sh). A record is one line,
"<root>|<path>|<tree>": the repository, the path inside it, and the tree.

  self__symlinks__ensure '/p|src/workshop-style|/p/.ops/cache/workshop-style/61a6...'
    ->  /p/src/workshop-style -> ../.ops/cache/workshop-style/61a6...
MODULE

: <<'PUB_FUN'
Makes the symbolic link that each line of <records> asks for, and leaves a
link that is already right as it is. Fails, saying why, when a path is not
inside its repository or has something that is not a symbolic link.

Usage: self__symlinks__ensure <records>
PUB_FUN
self__symlinks__ensure() {
  args__call_with_lines __self__symlinks__each "$1"
}

: <<'FUN'
Makes the symbolic link of each record in turn, and stops at the first
one that fails.

Usage: __self__symlinks__each [record...]
FUN
__self__symlinks__each() {
  for __self__symlinks__each__record in "$@"; do
    args__call_with_fields __self__symlinks__one "$__self__symlinks__each__record" '|' || return 1
  done
}

: <<'FUN'
Makes <path> inside the repository <root> a symbolic link to <tree>.

Usage: __self__symlinks__one <root> <path> <tree>
FUN
__self__symlinks__one() {
  __self__symlinks__inside __self__symlinks__one__inside "$2"
  if @is_false "$__self__symlinks__one__inside"; then
    error "A tree cannot be linked at $2: the path has to be inside the repository, with no .. in it (ADR 000069)"
    return 1
  fi
  __self__symlinks__target __self__symlinks__one__target "$1" "$2" "$3"
  os__symlink__ensure "$__self__symlinks__one__target" "$1/$2"
}

: <<'FUN'
Writes true into the variable named first when the path <path> names a
place inside the directory it is relative to, and false otherwise. Such a
path is not empty, not absolute, and has no ".." segment.

  __self__symlinks__inside inside src/workshop-style  ->  inside=true
  __self__symlinks__inside inside ../workshop-style   ->  inside=false
FUN
__self__symlinks__inside() {
  case "$2" in
    ''|/*|..|../*|*/..|*/../*) @false "$1" ;;
    *) @true "$1" ;;
  esac
}

: <<'FUN'
Writes into the variable named first the target of a link at <path> inside
<root> that leads to <tree>, a directory under <root>, as a relative path.

  __self__symlinks__target target /p src/workshop-style /p/.ops/cache/workshop-style/61a6...
    ->  target=../.ops/cache/workshop-style/61a6...

Usage: __self__symlinks__target <register> <root> <path> <tree>
FUN
__self__symlinks__target() {
  __self__symlinks__target__rest="$3"
  __self__symlinks__target__climb=""
  while [ "${__self__symlinks__target__rest#*/}" != "$__self__symlinks__target__rest" ]; do
    __self__symlinks__target__climb="$__self__symlinks__target__climb../"
    __self__symlinks__target__rest="${__self__symlinks__target__rest#*/}"
  done
  @copy "$1" "$__self__symlinks__target__climb${4#"$2"/}"
}
