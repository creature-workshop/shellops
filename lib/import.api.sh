#!/bin/sh
# shellcheck disable=SC2044

: <<'DOC'
Loading libraries: import sources each file it is given, in order, and fails
on the first one that does not exist.

A library load is definitions, not steps, so a DEBUG trap has nothing to
report about one. Under functrace (set -T, which bats turns on so its trap can
report a stack trace) import lifts the trap for the duration of the load and
puts both back before returning; without functrace it touches nothing.
DOC
import() {
  case "$-" in
    *T*) __import__untraced "$@" ;;
    *) __import__each "$@" ;;
  esac
}

: <<'DOC'
Source each file in "$@" in order; fail on the first one that does not exist.
DOC
__import__each() {
  for __import__script in "$@"; do
    [ -f "$__import__script" ] || { echo "import: not found: $__import__script" >&2; return 1; }

    . "$__import__script"
  done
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
