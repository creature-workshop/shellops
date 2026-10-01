#!/bin/sh
. "$SHELLOPS_DIR/lib/stdout/api.sh"

USAGE="$(cat <<HELP
A stand-in for the LikeC4 CLI, for tests that must not drive a browser. It
keeps the two behaviours the module guards against:

  likec4 validate <dir>
      fails when <dir> holds a file named broken.c4, passes otherwise.
  likec4 export png --output <out> --flat --seq --filter <glob> <dir>
      writes <out>/<id>.png for every "view <id>" in <dir>'s .c4 files whose
      id matches <glob>, and exits clean even when that is none of them.
HELP
)"

main() {
  case "$1" in
    validate) validate "$2" ;;
    export) export_png "$@" ;;
    *) usage ;;
  esac
}

usage() {
  println "$USAGE" >&2
  exit 2
}

validate() {
  [ ! -f "$1/broken.c4" ]
}

export_png() {
  while [ "$#" -gt 1 ]; do
    case "$1" in
      --output) __likec4__export_png__out="$2"; shift ;;
      --filter) __likec4__export_png__filter="$2"; shift ;;
    esac
    shift
  done
  __likec4__export_png__dir="$1"

  for __likec4__export_png__view in $(view_ids "$__likec4__export_png__dir"); do
    # shellcheck disable=SC2254  # the filter is a glob, matched as one
    case "$__likec4__export_png__view" in
      $__likec4__export_png__filter) : > "$__likec4__export_png__out/$__likec4__export_png__view.png" ;;
    esac
  done
}

view_ids() {
  cat "$1"/*.c4 2>/dev/null | awk -f "$SHELLOPS_DIR/lib/likec4/view_ids.awk"
}

main "$@"
