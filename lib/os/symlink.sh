#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Symbolic links that a caller keeps at a path. The caller gives the target
the link should have and the path of the link, and the module makes the
link, tests for it and removes it.

The module changes a path only when the path is free or already holds a
symbolic link, so it never replaces a regular file or a directory. It
removes a link only while the link still has the caller's target, so it
never removes a link that something else has repointed since.

A target is compared as the link records it. The module does not resolve
either path, so a relative target matches only the same relative text.

The module runs only commands that POSIX defines, so it behaves the same
on Linux and macOS. Whether a link can be made depends on the file system
that holds the path: FAT and exFAT have no symbolic links.

  os__symlink__ensure /opt/tool/bin/tool /home/me/bin/tool
    ->  /home/me/bin/tool -> /opt/tool/bin/tool
  os__symlink__present /opt/tool/bin/tool /home/me/bin/tool  ->  true
MODULE

: <<'PUB_FUN'
Prints true when <path> is a symbolic link whose target is <target>, false
otherwise.

  os__symlink__present /opt/tool/bin/tool /home/me/bin/tool  ->  true

args:
  $1  The target
  $2  The path of the link
PUB_FUN
os__symlink__present() {
  if [ -L "$2" ]; then
    @succeeds __os__symlink__present__out [ "$(readlink "$2")" = "$1" ]
  else
    @false __os__symlink__present__out
  fi
  println "$__os__symlink__present__out"
}

: <<'PUB_FUN'
Makes <path> a symbolic link to <target>, and creates the directory that
holds <path> when it is absent. Does nothing when the link already has
that target, and repoints a link that has any other target. Fails, naming
the path, when the path holds something that is not a symbolic link, and
leaves it as it is. Fails, naming the path and the target, when the link
cannot be made, as on a file system that has no symbolic links.

  os__symlink__ensure /opt/tool/bin/tool /home/me/bin/tool
    ->  /home/me/bin/tool -> /opt/tool/bin/tool

args:
  $1  The target
  $2  The path of the link
PUB_FUN
os__symlink__ensure() {
  if @is_true "$(os__symlink__present "$1" "$2")"; then
    return 0
  fi
  if @is_true "$(__os__symlink__taken "$2")"; then
    error "$2 exists and is not a symbolic link; move it or remove it first"
    return 1
  fi

  mkdir -p "$(dirname -- "$2")" || return 1
  rm -f "$2" || return 1
  if ! ln -s "$1" "$2"; then
    error "$2 could not be made a symbolic link to $1"
    return 1
  fi
  log "linked $2 -> $1"
}

: <<'PUB_FUN'
Removes <path> when it is a symbolic link whose target is <target>. Leaves
the path as it is in every other case: a link with another target belongs
to whatever made it.

  os__symlink__remove /opt/tool/bin/tool /home/me/bin/tool
    ->  /home/me/bin/tool is gone

args:
  $1  The target
  $2  The path of the link
PUB_FUN
os__symlink__remove() {
  if @is_true "$(os__symlink__present "$1" "$2")"; then
    rm "$2" || return 1
    log "unlinked $2"
  fi
}

: <<'FUN'
Prints true when <path> holds something that is not a symbolic link, such
as a regular file or a directory, false otherwise.

args:
  $1  The path
FUN
__os__symlink__taken() {
  if [ -L "$1" ]; then
    @false __os__symlink__taken__out
  else
    @succeeds __os__symlink__taken__out [ -e "$1" ]
  fi
  println "$__os__symlink__taken__out"
}
