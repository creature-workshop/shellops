#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets rows and columns: things with a position and a size, inserted,
deleted, moved, sized and frozen.

A caller speaks the way the sheet reads: rows count from 1 and columns go
by letter, and the translation to the indexes Google counts from 0
happens here once. Inserted rows or columns take the formatting of the
one before them, except at the top or the left, where there is none.
Deleting rows or columns is recoverable through the spreadsheet's version
history, which is what lets an agent do it, but references into them
break. A move names the row or column the moved ones come to rest before,
counted before the move.
FRAGMENT

: <<'PUB_FUN'
Prints the index Google counts column $1 by, A being 0, Z 25, AA 26, in
either case.

    google__sheets__column_index AZ  ->  51
PUB_FUN
google__sheets__column_index() {
  __google__sheets__column_index__letters="$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]')"
  __google__sheets__column_index__index=0
  # structs-lint: allow -- the loop is consuming the letters
  while [ -n "$__google__sheets__column_index__letters" ]; do
    __google__sheets__column_index__rest="${__google__sheets__column_index__letters#?}"
    __google__sheets__column_index__letter="${__google__sheets__column_index__letters%"$__google__sheets__column_index__rest"}"
    __google__sheets__column_index__code="$(printf '%d' "'$__google__sheets__column_index__letter")"
    __google__sheets__column_index__index=$((__google__sheets__column_index__index * 26 + __google__sheets__column_index__code - 64))
    __google__sheets__column_index__letters="$__google__sheets__column_index__rest"
  done
  printf '%s\n' "$((__google__sheets__column_index__index - 1))"
}

: <<'PUB_FUN'
Prints struct $1 with the index of the column its column letter names
beside it, under index, for a spec or criterion Google keys by index.

    google__sheets__with_column_index "$(@obj '.column' R '.equals' TRUE)"  ->  {"column":"R","equals":"TRUE","index":17}
PUB_FUN
google__sheets__with_column_index() {
  __google__sheets__with_column_index__column="$(@get "$1" '.column')"
  __google__sheets__with_column_index__index="$(google__sheets__column_index "$__google__sheets__with_column_index__column")"
  @set "$1" '.index' "$__google__sheets__with_column_index__index"
}

: <<'FUN'
Prints the range Google addresses: $3 through $4 of dimension $2 (ROWS or
COLUMNS) on tab $1, the end exclusive, as a struct.
FUN
__google__sheets__dimensions__range() {
  @obj \
    '.sheetId' "$1" \
    '.dimension' "$2" \
    '.startIndex' "$3" \
    '.endIndex' "$4"
}

: <<'FUN'
Prints the range of $4 rows of tab $2 in spreadsheet $1 starting at row
$3, as the sheet counts, as the account in options $5.
FUN
__google__sheets__dimensions__rows() {
  __google__sheets__dimensions__rows__id="$(google__sheets__tab_id "$1" "$2" "$5")" || return 1
  __google__sheets__dimensions__rows__start=$(($3 - 1))
  __google__sheets__dimensions__range "$__google__sheets__dimensions__rows__id" ROWS "$__google__sheets__dimensions__rows__start" "$((__google__sheets__dimensions__rows__start + $4))"
}

: <<'FUN'
Prints the range of $4 columns of tab $2 in spreadsheet $1 starting at
column $3, a letter, as the account in options $5.
FUN
__google__sheets__dimensions__columns() {
  __google__sheets__dimensions__columns__id="$(google__sheets__tab_id "$1" "$2" "$5")" || return 1
  __google__sheets__dimensions__columns__start="$(google__sheets__column_index "$3")"
  __google__sheets__dimensions__range "$__google__sheets__dimensions__columns__id" COLUMNS "$__google__sheets__dimensions__columns__start" "$((__google__sheets__dimensions__columns__start + $4))"
}

: <<'FUN'
Inserts the rows or columns range $2 names into spreadsheet $1 as the
account in options $3, formatted like the one before them when there is
one.
FUN
__google__sheets__dimensions__insert() {
  __google__sheets__dimensions__insert__inherit=false
  if [ "$(@get "$2" '.startIndex')" -gt 0 ]; then
    __google__sheets__dimensions__insert__inherit=true
  fi
  __google__sheets__dimensions__insert__request="$(@obj \
    '.insertDimension.range' "$2" \
    '.insertDimension.inheritFromBefore' "$__google__sheets__dimensions__insert__inherit"
  )"
  google__sheets__update "$1" "$__google__sheets__dimensions__insert__request" "$3" > /dev/null
}

: <<'FUN'
Deletes the rows or columns range $2 names from spreadsheet $1 as the
account in options $3.
FUN
__google__sheets__dimensions__delete() {
  google__sheets__update "$1" "$(@obj '.deleteDimension.range' "$2")" "$3" > /dev/null
}

: <<'FUN'
Moves the rows or columns range $2 names in spreadsheet $1 to rest before
index $3, counted before the move, as the account in options $4.
FUN
__google__sheets__dimensions__move() {
  __google__sheets__dimensions__move__request="$(@obj \
    '.moveDimension.source' "$2" \
    '.moveDimension.destinationIndex' "$3"
  )"
  google__sheets__update "$1" "$__google__sheets__dimensions__move__request" "$4" > /dev/null
}

: <<'FUN'
Sizes the rows or columns range $2 names in spreadsheet $1 to $3 pixels
as the account in options $4.
FUN
__google__sheets__dimensions__resize() {
  __google__sheets__dimensions__resize__request="$(@obj \
    '.updateDimensionProperties.range' "$2" \
    '.updateDimensionProperties.properties.pixelSize' "$3" \
    '.updateDimensionProperties.fields' pixelSize
  )"
  google__sheets__update "$1" "$__google__sheets__dimensions__resize__request" "$4" > /dev/null
}

: <<'PUB_FUN'
Inserts $4 rows before row $3 of tab $2 in spreadsheet $1 as the account
in options $5.

    google__sheets__insert_rows 1OtM Roles 2 3 "$opts"
PUB_FUN
google__sheets__insert_rows() {
  __google__sheets__insert_rows__range="$(__google__sheets__dimensions__rows "$1" "$2" "$3" "$4" "$5")" || return 1
  __google__sheets__dimensions__insert "$1" "$__google__sheets__insert_rows__range" "$5"
}

: <<'PUB_FUN'
Deletes $4 rows from row $3 of tab $2 in spreadsheet $1 as the account in
options $5.

    google__sheets__delete_rows 1OtM Roles 72 1 "$opts"
PUB_FUN
google__sheets__delete_rows() {
  __google__sheets__delete_rows__range="$(__google__sheets__dimensions__rows "$1" "$2" "$3" "$4" "$5")" || return 1
  __google__sheets__dimensions__delete "$1" "$__google__sheets__delete_rows__range" "$5"
}

: <<'PUB_FUN'
Moves $4 rows from row $3 of tab $2 in spreadsheet $1 to rest before row
$5, counted before the move, as the account in options $6.

    google__sheets__move_rows 1OtM Roles 40 1 2 "$opts"
PUB_FUN
google__sheets__move_rows() {
  __google__sheets__move_rows__range="$(__google__sheets__dimensions__rows "$1" "$2" "$3" "$4" "$6")" || return 1
  __google__sheets__dimensions__move "$1" "$__google__sheets__move_rows__range" "$(($5 - 1))" "$6"
}

: <<'PUB_FUN'
Inserts $4 columns before column $3, a letter, of tab $2 in spreadsheet $1
as the account in options $5.

    google__sheets__insert_columns 1OtM Roles D 1 "$opts"
PUB_FUN
google__sheets__insert_columns() {
  __google__sheets__insert_columns__range="$(__google__sheets__dimensions__columns "$1" "$2" "$3" "$4" "$5")" || return 1
  __google__sheets__dimensions__insert "$1" "$__google__sheets__insert_columns__range" "$5"
}

: <<'PUB_FUN'
Deletes $4 columns from column $3, a letter, of tab $2 in spreadsheet $1
as the account in options $5.

    google__sheets__delete_columns 1OtM Roles Z 2 "$opts"
PUB_FUN
google__sheets__delete_columns() {
  __google__sheets__delete_columns__range="$(__google__sheets__dimensions__columns "$1" "$2" "$3" "$4" "$5")" || return 1
  __google__sheets__dimensions__delete "$1" "$__google__sheets__delete_columns__range" "$5"
}

: <<'PUB_FUN'
Moves $4 columns from column $3 of tab $2 in spreadsheet $1 to rest before
column $5, both letters counted before the move, as the account in
options $6.

    google__sheets__move_columns 1OtM Roles Q 2 B "$opts"
PUB_FUN
google__sheets__move_columns() {
  __google__sheets__move_columns__range="$(__google__sheets__dimensions__columns "$1" "$2" "$3" "$4" "$6")" || return 1
  __google__sheets__move_columns__to="$(google__sheets__column_index "$5")"
  __google__sheets__dimensions__move "$1" "$__google__sheets__move_columns__range" "$__google__sheets__move_columns__to" "$6"
}

: <<'PUB_FUN'
Sets row $3 of tab $2 in spreadsheet $1 to $4 pixels high as the account
in options $5.

    google__sheets__set_row_height 1OtM Roles 1 42 "$opts"
PUB_FUN
google__sheets__set_row_height() {
  __google__sheets__set_row_height__range="$(__google__sheets__dimensions__rows "$1" "$2" "$3" 1 "$5")" || return 1
  __google__sheets__dimensions__resize "$1" "$__google__sheets__set_row_height__range" "$4" "$5"
}

: <<'PUB_FUN'
Sets column $3, a letter, of tab $2 in spreadsheet $1 to $4 pixels wide
as the account in options $5.

    google__sheets__set_column_width 1OtM Roles B 240 "$opts"
PUB_FUN
google__sheets__set_column_width() {
  __google__sheets__set_column_width__range="$(__google__sheets__dimensions__columns "$1" "$2" "$3" 1 "$5")" || return 1
  __google__sheets__dimensions__resize "$1" "$__google__sheets__set_column_width__range" "$4" "$5"
}

: <<'FUN'
Prints the first letter of column span $1, A:Y or a lone C.
FUN
__google__sheets__dimensions__span_from() {
  printf '%s\n' "${1%%:*}"
}

: <<'FUN'
Prints the last letter of column span $1, A:Y or a lone C.
FUN
__google__sheets__dimensions__span_to() {
  printf '%s\n' "${1##*:}"
}

: <<'PUB_FUN'
Fits the columns of span $3, A:Y or a lone C, on tab $2 in spreadsheet $1
to their contents as the account in options $4.

    google__sheets__auto_resize 1OtM Roles A:Y "$opts"
PUB_FUN
google__sheets__auto_resize() {
  __google__sheets__auto_resize__from="$(__google__sheets__dimensions__span_from "$3")"
  __google__sheets__auto_resize__to="$(__google__sheets__dimensions__span_to "$3")"
  __google__sheets__auto_resize__first="$(google__sheets__column_index "$__google__sheets__auto_resize__from")"
  __google__sheets__auto_resize__last="$(google__sheets__column_index "$__google__sheets__auto_resize__to")"
  __google__sheets__auto_resize__count=$((__google__sheets__auto_resize__last - __google__sheets__auto_resize__first + 1))
  __google__sheets__auto_resize__range="$(__google__sheets__dimensions__columns "$1" "$2" "$__google__sheets__auto_resize__from" "$__google__sheets__auto_resize__count" "$4")" || return 1
  google__sheets__update "$1" "$(@obj '.autoResizeDimensions.dimensions' "$__google__sheets__auto_resize__range")" "$4" > /dev/null
}

: <<'PUB_FUN'
Freezes the first $3 rows and $4 columns of tab $2 in spreadsheet $1 as
the account in options $5, so a header and a leading column stay put
while the rest scrolls; 0 of either unfreezes it.

    google__sheets__freeze 1OtM Roles 1 3 "$opts"
PUB_FUN
google__sheets__freeze() {
  __google__sheets__freeze__id="$(google__sheets__tab_id "$1" "$2" "$5")" || return 1
  __google__sheets__freeze__request="$(@obj \
    '.updateSheetProperties.properties.sheetId' "$__google__sheets__freeze__id" \
    '.updateSheetProperties.properties.gridProperties.frozenRowCount' "$3" \
    '.updateSheetProperties.properties.gridProperties.frozenColumnCount' "$4" \
    '.updateSheetProperties.fields' 'gridProperties.frozenRowCount,gridProperties.frozenColumnCount'
  )"
  google__sheets__update "$1" "$__google__sheets__freeze__request" "$5" > /dev/null
}
