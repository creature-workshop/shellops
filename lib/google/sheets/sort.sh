#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/dimensions.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets sorting: the rows of a range put in order once, by one column or
several. A sort moves the cells and is not a view, so it stands apart
from the filters and leaves them alone. A spec names a column by letter
and an order, asc or desc, asc unless said; specs are one spec or an
array of them, the first deciding and the rest breaking ties.
FRAGMENT

__google__sheets__sort__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'FUN'
Prints specs $1, one spec or an array of them, as the sort specs Google
takes: each column's index and its order's name. An order that is
neither asc nor desc is refused.

    __google__sheets__sort__specs "$(@obj '.column' W '.order' desc)"  ->  [{"dimensionIndex":22,"sortOrder":"DESCENDING"}]
FUN
__google__sheets__sort__specs() {
  __google__sheets__sort__specs__many="$1"
  if [ "$(@typeof "$1")" = object ]; then
    __google__sheets__sort__specs__many="$(@arr "$1")"
  fi
  __google__sheets__sort__specs__indexed="$(@map google__sheets__with_column_index "$__google__sheets__sort__specs__many")"
  @jq "$__google__sheets__sort__DIR/sort_specs.jq" "$__google__sheets__sort__specs__indexed" -c
}

: <<'PUB_FUN'
Sorts the rows of A1 range $2 in spreadsheet $1 by specs $3, one spec or
an array of them, as the account in options $4. Prints nothing.

    google__sheets__sort_range 1OtM "'Roles'!A2:Y200" "$(@arr "$(@obj '.column' W)" "$(@obj '.column' I '.order' desc)")" "$opts"
PUB_FUN
google__sheets__sort_range() {
  __google__sheets__sort_range__grid="$(google__sheets__grid_range "$1" "$2" "$4")" || return 1
  __google__sheets__sort_range__specs="$(__google__sheets__sort__specs "$3")" || return 1
  __google__sheets__sort_range__request="$(@obj \
    '.sortRange.range' "$__google__sheets__sort_range__grid" \
    '.sortRange.sortSpecs' "$__google__sheets__sort_range__specs"
  )"
  google__sheets__update "$1" "$__google__sheets__sort_range__request" "$4" > /dev/null
}
