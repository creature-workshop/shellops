#!/bin/sh
# shellcheck disable=SC2044

import() {
  for __import__script in "$@"; do
    [ -f "$__import__script" ] || { echo "import: not found: $__import__script" >&2; return 1; }

    . "$__import__script"
  done
}

import_glob() {
  __import_glob__dir="$1"
  __import_glob__pattern="$2"

  [ -d "$__import_glob__dir" ] || return 0

  for __import_glob__file in $(find "$__import_glob__dir" -name "$__import_glob__pattern" 2>/dev/null); do
    import "$__import_glob__file" || return $?
  done
}
