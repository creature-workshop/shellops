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

    sheets_column_index AZ  ->  51
PUB_FUN
sheets_column_index() {
  __sheets_column_index__letters="$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]')"
  __sheets_column_index__index=0
  # structs-lint: allow -- the loop is consuming the letters
  while [ -n "$__sheets_column_index__letters" ]; do  # private-name-check: allow -- the name predates its module path
    __sheets_column_index__rest="${__sheets_column_index__letters#?}"
    __sheets_column_index__letter="${__sheets_column_index__letters%"$__sheets_column_index__rest"}"
    __sheets_column_index__code="$(printf '%d' "'$__sheets_column_index__letter")"
    __sheets_column_index__index=$((__sheets_column_index__index * 26 + __sheets_column_index__code - 64))
    __sheets_column_index__letters="$__sheets_column_index__rest"
  done
  printf '%s\n' "$((__sheets_column_index__index - 1))"
}

: <<'PUB_FUN'
Prints struct $1 with the index of the column its column letter names
beside it, under index, for a spec or criterion Google keys by index.

    sheets_with_column_index "$(@obj '.column' R '.equals' TRUE)"  ->  {"column":"R","equals":"TRUE","index":17}
PUB_FUN
sheets_with_column_index() {
  __sheets_with_column_index__column="$(@get "$1" '.column')"
  __sheets_with_column_index__index="$(sheets_column_index "$__sheets_with_column_index__column")"
  @set "$1" '.index' "$__sheets_with_column_index__index"
}

: <<'FUN'
Prints the range Google addresses: $3 through $4 of dimension $2 (ROWS or
COLUMNS) on tab $1, the end exclusive, as a struct.
FUN
__sheets_dimensions__range() {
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
__sheets_dimensions__rows() {
  __sheets_dimensions__rows__id="$(sheets_tab_id "$1" "$2" "$5")" || return 1
  __sheets_dimensions__rows__start=$(($3 - 1))
  __sheets_dimensions__range "$__sheets_dimensions__rows__id" ROWS "$__sheets_dimensions__rows__start" "$((__sheets_dimensions__rows__start + $4))"
}

: <<'FUN'
Prints the range of $4 columns of tab $2 in spreadsheet $1 starting at
column $3, a letter, as the account in options $5.
FUN
__sheets_dimensions__columns() {
  __sheets_dimensions__columns__id="$(sheets_tab_id "$1" "$2" "$5")" || return 1
  __sheets_dimensions__columns__start="$(sheets_column_index "$3")"
  __sheets_dimensions__range "$__sheets_dimensions__columns__id" COLUMNS "$__sheets_dimensions__columns__start" "$((__sheets_dimensions__columns__start + $4))"
}

: <<'FUN'
Inserts the rows or columns range $2 names into spreadsheet $1 as the
account in options $3, formatted like the one before them when there is
one.
FUN
__sheets_dimensions__insert() {
  __sheets_dimensions__insert__inherit=false
  if [ "$(@get "$2" '.startIndex')" -gt 0 ]; then
    __sheets_dimensions__insert__inherit=true
  fi
  __sheets_dimensions__insert__request="$(@obj \
    '.insertDimension.range' "$2" \
    '.insertDimension.inheritFromBefore' "$__sheets_dimensions__insert__inherit"
  )"
  sheets_update "$1" "$__sheets_dimensions__insert__request" "$3" > /dev/null
}

: <<'FUN'
Deletes the rows or columns range $2 names from spreadsheet $1 as the
account in options $3.
FUN
__sheets_dimensions__delete() {
  sheets_update "$1" "$(@obj '.deleteDimension.range' "$2")" "$3" > /dev/null
}

: <<'FUN'
Moves the rows or columns range $2 names in spreadsheet $1 to rest before
index $3, counted before the move, as the account in options $4.
FUN
__sheets_dimensions__move() {
  __sheets_dimensions__move__request="$(@obj \
    '.moveDimension.source' "$2" \
    '.moveDimension.destinationIndex' "$3"
  )"
  sheets_update "$1" "$__sheets_dimensions__move__request" "$4" > /dev/null
}

: <<'FUN'
Sizes the rows or columns range $2 names in spreadsheet $1 to $3 pixels
as the account in options $4.
FUN
__sheets_dimensions__resize() {
  __sheets_dimensions__resize__request="$(@obj \
    '.updateDimensionProperties.range' "$2" \
    '.updateDimensionProperties.properties.pixelSize' "$3" \
    '.updateDimensionProperties.fields' pixelSize
  )"
  sheets_update "$1" "$__sheets_dimensions__resize__request" "$4" > /dev/null
}

: <<'PUB_FUN'
Inserts $4 rows before row $3 of tab $2 in spreadsheet $1 as the account
in options $5.

    sheets_insert_rows 1OtM Roles 2 3 "$opts"
PUB_FUN
sheets_insert_rows() {
  __sheets_insert_rows__range="$(__sheets_dimensions__rows "$1" "$2" "$3" "$4" "$5")" || return 1
  __sheets_dimensions__insert "$1" "$__sheets_insert_rows__range" "$5"
}

: <<'PUB_FUN'
Deletes $4 rows from row $3 of tab $2 in spreadsheet $1 as the account in
options $5.

    sheets_delete_rows 1OtM Roles 72 1 "$opts"
PUB_FUN
sheets_delete_rows() {
  __sheets_delete_rows__range="$(__sheets_dimensions__rows "$1" "$2" "$3" "$4" "$5")" || return 1
  __sheets_dimensions__delete "$1" "$__sheets_delete_rows__range" "$5"
}

: <<'PUB_FUN'
Moves $4 rows from row $3 of tab $2 in spreadsheet $1 to rest before row
$5, counted before the move, as the account in options $6.

    sheets_move_rows 1OtM Roles 40 1 2 "$opts"
PUB_FUN
sheets_move_rows() {
  __sheets_move_rows__range="$(__sheets_dimensions__rows "$1" "$2" "$3" "$4" "$6")" || return 1
  __sheets_dimensions__move "$1" "$__sheets_move_rows__range" "$(($5 - 1))" "$6"
}

: <<'PUB_FUN'
Inserts $4 columns before column $3, a letter, of tab $2 in spreadsheet $1
as the account in options $5.

    sheets_insert_columns 1OtM Roles D 1 "$opts"
PUB_FUN
sheets_insert_columns() {
  __sheets_insert_columns__range="$(__sheets_dimensions__columns "$1" "$2" "$3" "$4" "$5")" || return 1
  __sheets_dimensions__insert "$1" "$__sheets_insert_columns__range" "$5"
}

: <<'PUB_FUN'
Deletes $4 columns from column $3, a letter, of tab $2 in spreadsheet $1
as the account in options $5.

    sheets_delete_columns 1OtM Roles Z 2 "$opts"
PUB_FUN
sheets_delete_columns() {
  __sheets_delete_columns__range="$(__sheets_dimensions__columns "$1" "$2" "$3" "$4" "$5")" || return 1
  __sheets_dimensions__delete "$1" "$__sheets_delete_columns__range" "$5"
}

: <<'PUB_FUN'
Moves $4 columns from column $3 of tab $2 in spreadsheet $1 to rest before
column $5, both letters counted before the move, as the account in
options $6.

    sheets_move_columns 1OtM Roles Q 2 B "$opts"
PUB_FUN
sheets_move_columns() {
  __sheets_move_columns__range="$(__sheets_dimensions__columns "$1" "$2" "$3" "$4" "$6")" || return 1
  __sheets_move_columns__to="$(sheets_column_index "$5")"
  __sheets_dimensions__move "$1" "$__sheets_move_columns__range" "$__sheets_move_columns__to" "$6"
}

: <<'PUB_FUN'
Sets row $3 of tab $2 in spreadsheet $1 to $4 pixels high as the account
in options $5.

    sheets_set_row_height 1OtM Roles 1 42 "$opts"
PUB_FUN
sheets_set_row_height() {
  __sheets_set_row_height__range="$(__sheets_dimensions__rows "$1" "$2" "$3" 1 "$5")" || return 1
  __sheets_dimensions__resize "$1" "$__sheets_set_row_height__range" "$4" "$5"
}

: <<'PUB_FUN'
Sets column $3, a letter, of tab $2 in spreadsheet $1 to $4 pixels wide
as the account in options $5.

    sheets_set_column_width 1OtM Roles B 240 "$opts"
PUB_FUN
sheets_set_column_width() {
  __sheets_set_column_width__range="$(__sheets_dimensions__columns "$1" "$2" "$3" 1 "$5")" || return 1
  __sheets_dimensions__resize "$1" "$__sheets_set_column_width__range" "$4" "$5"
}

: <<'FUN'
Prints the first letter of column span $1, A:Y or a lone C.
FUN
__sheets_dimensions__span_from() {
  printf '%s\n' "${1%%:*}"
}

: <<'FUN'
Prints the last letter of column span $1, A:Y or a lone C.
FUN
__sheets_dimensions__span_to() {
  printf '%s\n' "${1##*:}"
}

: <<'PUB_FUN'
Fits the columns of span $3, A:Y or a lone C, on tab $2 in spreadsheet $1
to their contents as the account in options $4.

    sheets_auto_resize 1OtM Roles A:Y "$opts"
PUB_FUN
sheets_auto_resize() {
  __sheets_auto_resize__from="$(__sheets_dimensions__span_from "$3")"
  __sheets_auto_resize__to="$(__sheets_dimensions__span_to "$3")"
  __sheets_auto_resize__first="$(sheets_column_index "$__sheets_auto_resize__from")"
  __sheets_auto_resize__last="$(sheets_column_index "$__sheets_auto_resize__to")"
  __sheets_auto_resize__count=$((__sheets_auto_resize__last - __sheets_auto_resize__first + 1))
  __sheets_auto_resize__range="$(__sheets_dimensions__columns "$1" "$2" "$__sheets_auto_resize__from" "$__sheets_auto_resize__count" "$4")" || return 1
  sheets_update "$1" "$(@obj '.autoResizeDimensions.dimensions' "$__sheets_auto_resize__range")" "$4" > /dev/null
}

: <<'PUB_FUN'
Freezes the first $3 rows and $4 columns of tab $2 in spreadsheet $1 as
the account in options $5, so a header and a leading column stay put
while the rest scrolls; 0 of either unfreezes it.

    sheets_freeze 1OtM Roles 1 3 "$opts"
PUB_FUN
sheets_freeze() {
  __sheets_freeze__id="$(sheets_tab_id "$1" "$2" "$5")" || return 1
  __sheets_freeze__request="$(@obj \
    '.updateSheetProperties.properties.sheetId' "$__sheets_freeze__id" \
    '.updateSheetProperties.properties.gridProperties.frozenRowCount' "$3" \
    '.updateSheetProperties.properties.gridProperties.frozenColumnCount' "$4" \
    '.updateSheetProperties.fields' 'gridProperties.frozenRowCount,gridProperties.frozenColumnCount'
  )"
  sheets_update "$1" "$__sheets_freeze__request" "$5" > /dev/null
}
