# lib/reference/api.sh (module)

The reference: one markdown page per library module, rendered from the tree
ops compile writes and from nothing else (ADR 000039), plus an index that
lists every page. The renderer is lib/reference/page.jq for a page and
index.jq for the index; the shell here only finds the trees and writes what
the renderers print.

  reference__page .ops/__unp@cked__/lib/time/api.tree.json  ->  the page for lib/time/api.sh

## Public functions

### `reference__trees`

Prints the trees under PROJ's compiled lib/, one path per line, in byte
order, so the pages and the index list modules the same way on every
machine.

### `reference__page`

Prints the reference page of the module whose tree is at <tree>.

### `reference__index`

Prints the index page over the trees given one path per line in <trees>.

### `reference__page_path`

Prints the page path, relative to the reference's root, the tree at <tree>
renders to: the module's path under lib/ with .sh as .md.

  reference__page_path .ops/__unp@cked__/lib/time/api.tree.json  ->  lib/time/api.md

### `reference__write`

Writes every module's page and the index under <dir>, naming each file it
writes. Pages of modules that are gone are left where they are; a caller
that wants a clean set empties <dir> first.

## Private functions

- `__reference__collect`
- `__reference__write_pages`

## Constants and variables

### `__reference__PAGE` (private constant)

The page renderer, a jq program over one module node.

### `__reference__INDEX` (private constant)

The index renderer, a jq program over the list of module nodes.

