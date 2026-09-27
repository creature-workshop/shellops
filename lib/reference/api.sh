#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/compile/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
The reference: one markdown page per library module, rendered from the tree
ops compile writes and from nothing else (ADR 000039), plus an index that
lists every page. The renderer is lib/reference/page.jq for a page and
index.jq for the index; the shell here only finds the trees and writes what
the renderers print.

  reference__page .ops/__compiled__/lib/time/api.tree.json  ->  the page for lib/time/api.sh
MODULE

# CONST: The page renderer, a jq program over one module node.
__reference__PAGE="$SHELLOPS_DIR/lib/reference/page.jq"

# CONST: The index renderer, a jq program over the list of module nodes.
__reference__INDEX="$SHELLOPS_DIR/lib/reference/index.jq"

: <<'PUB_FUN'
Prints the trees under PROJ's compiled lib/, one path per line, in byte
order, so the pages and the index list modules the same way on every
machine.
PUB_FUN
reference__trees() {
  self__compiled__ensure || true
  __reference__trees__root="$(compile__compiled_lib)"
  [ -d "$__reference__trees__root" ] || return 0
  find "$__reference__trees__root" -type f -name '*.tree.json' | LC_ALL=C sort
}

: <<'PUB_FUN'
Prints the reference page of the module whose tree is at <tree>.
PUB_FUN
reference__page() {
  @jq "$__reference__PAGE" "$(cat "$1")" -r
}

: <<'PUB_FUN'
Prints the index page over the trees given one path per line in <trees>.
PUB_FUN
reference__index() {
  __reference__index__nodes="$(__reference__collect "$1")"
  @jq "$__reference__INDEX" "$__reference__index__nodes" -r
}

: <<'FUN'
Prints the module nodes of the trees given one path per line in <trees>, as
one struct array, in the order given.
FUN
__reference__collect() {
  __reference__collect__nodes="$(@arr)"
  while IFS= read -r __reference__collect__tree; do
    [ -n "$__reference__collect__tree" ] || continue
    __reference__collect__nodes="$(@push "$__reference__collect__nodes" "$(cat "$__reference__collect__tree")")"
  done <<EOF
$1
EOF
  printf '%s\n' "$__reference__collect__nodes"
}

: <<'PUB_FUN'
Prints the page path, relative to the reference's root, the tree at <tree>
renders to: the module's path under lib/ with .sh as .md.

  reference__page_path .ops/__compiled__/lib/time/api.tree.json  ->  lib/time/api.md
PUB_FUN
reference__page_path() {
  __reference__page_path__rel="${1#"$(compile__compiled_lib)"/}"
  printf 'lib/%s\n' "${__reference__page_path__rel%.tree.json}.md"
}

: <<'PUB_FUN'
Writes every module's page and the index under <dir>, naming each file it
writes. Pages of modules that are gone are left where they are; a caller
that wants a clean set empties <dir> first.
PUB_FUN
reference__write() {
  __reference__write__trees="$(reference__trees)"
  @defined "$__reference__write__trees" || return 0
  __reference__write_pages "$1" "$__reference__write__trees"
  reference__index "$__reference__write__trees" > "$1/README.md"
  log "wrote $1/README.md"
}

: <<'FUN'
Writes the page of each tree given one path per line in <trees> under
<dir>, naming each.
FUN
__reference__write_pages() {
  while IFS= read -r __reference__write_pages__tree; do
    [ -n "$__reference__write_pages__tree" ] || continue
    __reference__write_pages__out="$1/$(reference__page_path "$__reference__write_pages__tree")"
    mkdir -p "$(dirname "$__reference__write_pages__out")"
    reference__page "$__reference__write_pages__tree" > "$__reference__write_pages__out"
    log "wrote $__reference__write_pages__out"
  done <<EOF
$2
EOF
}
