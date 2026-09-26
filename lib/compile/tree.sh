#!/bin/sh

import "$SHELLOPS_DIR/lib/compile/sources.sh"

: <<'FRAGMENT'
A library module's tree: the compiled document help and the reference render
from (ADR 000039), written into the compiled tree as <path>.tree.json. The
tree is produced by lib/compile/tree.awk, the shell-side lowering that stands
in until the engine lowers library modules; the engine takes it over by
shadow, one producer of record at a time. Plain shell over awk, so the tree
can be derived before the structs library loads (ADR 000047).

  compile__tree_path lib/git/api.sh  ->  lib/git/api.tree.json
FRAGMENT

: <<'PUB_FUN'
Prints the path, relative to the compiled tree, the tree of the module
<file> is written to: the compiled copy's path with .sh as .tree.json.
PUB_FUN
compile__tree_path() {
  __compile__tree_path__compiled="$(compile__compiled_path "$1")"
  printf '%s\n' "${__compile__tree_path__compiled%.sh}.tree.json"
}

: <<'PUB_FUN'
Prints the tree of the module <file>, a path relative to the current
directory: one JSON document, the module node with a node per root function
and per documented root constant or variable, each carrying its doc leaf and
its contract.
PUB_FUN
compile__tree_text() {
  awk \
    -v path="$1" \
    -f "$SHELLOPS_DIR/lib/lint/scan.awk" \
    -f "$SHELLOPS_DIR/lib/lint/comments/doc_block.awk" \
    -f "$SHELLOPS_DIR/lib/compile/tree.awk" \
    "$1"
}

: <<'PUB_FUN'
Prints true when the source <file> has a tree, false otherwise: a module
does; a type plugin does not, since its roles' docs are the kind's to carry,
and a template for an entrypoint does not, since it is no module.
PUB_FUN
compile__has_tree() {
  case "$1" in
    *.template.sh)
      printf 'false\n'  # structs-lint: allow -- plain shell, loaded before structs
      return 0
      ;;
  esac
  case "$(compile__source_kind "$1")" in
    "$__compile__sources__KIND_MODULE") printf 'true\n' ;;  # structs-lint: allow -- plain shell, loaded before structs
    *) printf 'false\n' ;;  # structs-lint: allow -- plain shell, loaded before structs
  esac
}
