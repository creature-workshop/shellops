#!/bin/sh
# shellcheck disable=SC2044

: <<'DOC'
Loading libraries: import sources each file it is given, in order, and fails
on the first one that does not exist.

A library load is definitions, not steps, so a DEBUG trap has nothing to
report about one. Under functrace (set -T, which bats turns on so its trap can
report a stack trace) import lifts the trap for the duration of the load and
puts both back before returning; without functrace it touches nothing.

A library module is named by its path under an owner's lib/, and what is
sourced is its compiled copy under that owner's .ops/__compiled__/ (ADR 000013,
ADR 000033): the engine's output where the module is compiled, and a shim
that sources the module itself where it is not. ops compile keeps that tree
complete, so a module with no compiled copy is a drift failure named as such,
never a silent read of the source. A plugin, *.op.sh, is loaded by its kind
and sourced as given until the engine compiles it; a path outside a library
is sourced as given.
DOC
import() {
  case "$-" in
    *T*) __import__untraced "$@" ;;
    *) __import__each "$@" ;;
  esac
}

__import__COMPILED=".ops/__compiled__"

: <<'DOC'
Sets __import_compiled_path__path to the compiled copy of the library
module <path>: <owner>/.ops/__compiled__/<path relative to the owner>, the owner
being SHELLOPS_DIR when the path sits under it and PROJ otherwise. Empty
when the path is under neither owner's lib/. Sets a variable rather than
printing, so a load forks nothing.

  import_compiled_path "$SHELLOPS_DIR/lib/git/api.sh"
    ->  $SHELLOPS_DIR/.ops/__compiled__/lib/git/api.sh

Usage: import_compiled_path <path>
DOC
import_compiled_path() {
  __import_compiled_path__path=""
  case "$1" in
    "$SHELLOPS_DIR"/lib/*)
      __import_compiled_path__path="$SHELLOPS_DIR/$__import__COMPILED/${1#"$SHELLOPS_DIR"/}"
      ;;
    "${PROJ:-/dev/null}"/lib/*)
      __import_compiled_path__path="$PROJ/$__import__COMPILED/${1#"$PROJ"/}"
      ;;
  esac
}

: <<'DOC'
Source each file in "$@" in order, each through what __import__resolve
picks for it; fail on the first that resolves to nothing.
DOC
__import__each() {
  for __import__script in "$@"; do
    __import__resolve "$__import__script" || return 1
    . "$__import__resolve__file"
  done
}

: <<'DOC'
Sets __import__resolve__file to the file import sources for <path>: the
compiled copy of a library module, the file itself for a plugin (*.op.sh)
or a path outside a library. Fails naming the module and the copy when a
module's compiled copy is missing, and naming the path when it does not
exist.
DOC
__import__resolve() {
  __import__resolve__file="$1"
  case "$1" in
    *.op.sh) ;;
    *)
      import_compiled_path "$1"
      __import__resolve__file="${__import_compiled_path__path:-$1}"
      ;;
  esac
  if [ -f "$__import__resolve__file" ]; then
    return 0
  fi
  if [ "$__import__resolve__file" != "$1" ]; then
    echo "import: $1 has no compiled copy at $__import__resolve__file; run ops compile" >&2
  else
    echo "import: not found: $1" >&2
  fi
  return 1
}

: <<'DOC'
Source each file in "$@" with the DEBUG trap and functrace off, then put both
back and pass the load's exit status through. Only reached with functrace on,
which no POSIX sh has, so the set -T here never runs under one.
DOC
# shellcheck disable=SC3041,SC3045,SC3047
__import__untraced() {
  __import__untraced__trap="$(trap -p DEBUG)"
  __import__untraced__status=0

  trap - DEBUG
  set +T
  __import__each "$@" || __import__untraced__status=$?
  set -T
  eval "$__import__untraced__trap"

  return "$__import__untraced__status"
}

import_glob() {
  __import_glob__dir="$1"
  __import_glob__pattern="$2"

  [ -d "$__import_glob__dir" ] || return 0

  for __import_glob__file in $(find "$__import_glob__dir" -name "$__import_glob__pattern" 2>/dev/null); do
    import "$__import_glob__file" || return $?
  done
}
