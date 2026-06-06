#!/bin/sh

import() {
  for _import_script in "$@"; do
    [ -f "$_import_script" ] || { echo "import: not found: $_import_script" >&2; return 1; }

    . "$_import_script"
  done
}

import_glob() {
  _ig_dir="$1"
  _ig_pattern="$2"

  [ -d "$_ig_dir" ] || return 0

  # shellcheck disable=SC2044
  for _ig_file in $(find "$_ig_dir" -name "$_ig_pattern" 2>/dev/null); do
    import "$_ig_file" || return $?
  done
}
