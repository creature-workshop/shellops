#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/spec.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets pivot tables: a summary of a range, written into the cell it
anchors on and rendered from there. A pivot's spec is the API's own,
read from a file through google__sheets__spec_file and passed through; the client
writes it into the cell an A1 address names under a fields mask of
pivotTable alone, so the cell's value and look stay as they are, and
clears it the same way.
FRAGMENT

: <<'FUN'
Prints the updateCells request that writes cell value $2 into the cell
at GridCoordinate $1 under the pivotTable mask: a pivot table to set
one, an empty cell to clear one.
FUN
__google__sheets__pivots__request() {
  __google__sheets__pivots__request__row="$(@obj '.values' "$(@arr "$2")")"
  @obj \
    '.updateCells.rows' "$(@arr "$__google__sheets__pivots__request__row")" \
    '.updateCells.fields' pivotTable \
    '.updateCells.start' "$1"
}

: <<'PUB_FUN'
Writes the pivot table with the spec in file $3 into the cell A1
address $2 of spreadsheet $1 names, as the account in options $4.
Prints nothing.

    google__sheets__set_pivot 1OtM "'Dashboard'!F2" by-status.json "$opts"
PUB_FUN
google__sheets__set_pivot() {
  __google__sheets__set_pivot__spec="$(google__sheets__spec_file "$3")" || return 1
  __google__sheets__set_pivot__start="$(google__sheets__anchor_cell "$1" "$2" "$4")" || return 1
  __google__sheets__set_pivot__cell="$(@obj '.pivotTable' "$__google__sheets__set_pivot__spec")"
  __google__sheets__set_pivot__request="$(__google__sheets__pivots__request "$__google__sheets__set_pivot__start" "$__google__sheets__set_pivot__cell")"
  google__sheets__update "$1" "$__google__sheets__set_pivot__request" "$4" > /dev/null
}

: <<'PUB_FUN'
Takes the pivot table off the cell A1 address $2 of spreadsheet $1
names, as the account in options $3, leaving the cell's own value and
look. Prints nothing.

    google__sheets__clear_pivot 1OtM "'Dashboard'!F2" "$opts"
PUB_FUN
google__sheets__clear_pivot() {
  __google__sheets__clear_pivot__start="$(google__sheets__anchor_cell "$1" "$2" "$3")" || return 1
  __google__sheets__clear_pivot__request="$(__google__sheets__pivots__request "$__google__sheets__clear_pivot__start" "$(@obj)")"
  google__sheets__update "$1" "$__google__sheets__clear_pivot__request" "$3" > /dev/null
}
