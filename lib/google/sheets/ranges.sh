#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets ranges: the cells an A1 range names, read, written, appended to
and cleared, one range or several in a call.

Cells travel as an array of rows, each row an array of cells, the shape
Google's values endpoints speak. A read answers cells typed, numbers and
booleans as themselves, unless the options name a valueRenderOption, and
dates as serial numbers unless they name a dateTimeRenderOption. A write
types cells the way a person typing them would, so TRUE, 12 and a date
arrive as a boolean, a number and a date, unless the options name RAW
under valueInputOption for text that must stay text; that text goes in
as a struct string, @wrap where it looks like a number, since @arr types
a bare 007 as 7 before Sheets sees it. A null cell in a write leaves the
sheet's cell alone; an empty string clears it.

A range is written as Google reads it and passed through untouched: a
block (A1:C3), whole columns (A:A, A:C), whole rows (1:1, 2:3), a column
from a row down (B2:C), a row from a column across (B2:2), one cell, R1C1
(R2C2:R3C3), or the tab alone for every cell on it, corners in either
order and either case. Google refuses an open end with nothing after the
colon (A2:), a union (A1:B2,C3), and a tab it cannot find. A range names
its tab in quotes, and google__sheets__a1 builds one so a caller never hand-quotes
a title with a space in it; google__sheets__grid_range reads one back into the
tab's id and the indexes a structural request takes.
FRAGMENT

__google__sheets__ranges__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'PUB_FUN'
Prints the A1 range for cells $2 on the tab titled $1, the title quoted
and an apostrophe in it doubled, the way Sheets reads a title; no cells
names the whole tab.

    google__sheets__a1 "Over cap" A1:Y  ->  'Over cap'!A1:Y
    google__sheets__a1 Roles ""         ->  'Roles'
PUB_FUN
google__sheets__a1() {
  __google__sheets__a1__title="$(printf '%s' "$1" | sed "s/'/''/g")"
  if @defined "$2"; then
    printf "'%s'!%s\n" "$__google__sheets__a1__title" "$2"
  else
    printf "'%s'\n" "$__google__sheets__a1__title"
  fi
}

: <<'FUN'
Prints the title of the tab A1 range $1 names, its quotes and doubled
apostrophes undone; empty when the range names no tab.

    __google__sheets__ranges__title "'Q3 ''26'!A1:B2"  ->  Q3 '26
FUN
__google__sheets__ranges__title() {
  case "$1" in
    *!*) __google__sheets__ranges__title__tab="${1%!*}" ;;
    *)   __google__sheets__ranges__title__tab="$1" ;;
  esac
  case "$__google__sheets__ranges__title__tab" in
    "'"*"'")
      __google__sheets__ranges__title__tab="${__google__sheets__ranges__title__tab#\'}"
      __google__sheets__ranges__title__tab="${__google__sheets__ranges__title__tab%\'}"
      printf '%s\n' "$__google__sheets__ranges__title__tab" | sed "s/''/'/g"
      ;;
    *)
      printf '%s\n' "$__google__sheets__ranges__title__tab"
      ;;
  esac
}

: <<'FUN'
Prints the cells of A1 range $1, the part after the tab's name; empty
when the range is the tab alone.

    __google__sheets__ranges__cells "'Roles'!A2:B200"  ->  A2:B200
FUN
__google__sheets__ranges__cells() {
  case "$1" in
    *!*) printf '%s\n' "${1#*!}" ;;
    *)   printf '\n' ;;
  esac
}

: <<'PUB_FUN'
Prints the grid range Google addresses for A1 range $2 in spreadsheet $1
as the account in options $3: the tab's id, and its rows and columns as
indexes from 0 with ends exclusive, each side left out where the range
is open that way. The range must name its tab.

    google__sheets__grid_range 1OtM "'Roles'!A2:B200" "$opts"  ->  {"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":0,"endColumnIndex":2}
    google__sheets__grid_range 1OtM "'Roles'" "$opts"          ->  {"sheetId":7}
PUB_FUN
google__sheets__grid_range() {
  __google__sheets__grid_range__title="$(__google__sheets__ranges__title "$2")"
  __google__sheets__grid_range__id="$(google__sheets__tab_id "$1" "$__google__sheets__grid_range__title" "$3")" || return 1
  __google__sheets__grid_range__cells="$(__google__sheets__ranges__cells "$2")"
  __google__sheets__grid_range__grid="$(@obj '.sheetId' "$__google__sheets__grid_range__id")"
  if ! @defined "$__google__sheets__grid_range__cells"; then
    printf '%s\n' "$__google__sheets__grid_range__grid"
    return 0
  fi
  __google__sheets__grid_range__indexes="$(printf '%s\n' "$__google__sheets__grid_range__cells" | awk -f "$__google__sheets__ranges__DIR/grid.awk")"
  @merge "$__google__sheets__grid_range__grid" "$__google__sheets__grid_range__indexes"
}

: <<'PUB_FUN'
Prints the cell A1 range $2 of spreadsheet $1 starts on as Google's
GridCoordinate, as the account in options $3: the tab, and the row and
column counted from 0; where a chart is anchored or a pivot is written.

    google__sheets__anchor_cell 1OtM "'Dashboard'!B2" "$opts"  ->  {"sheetId":7,"rowIndex":1,"columnIndex":1}
PUB_FUN
google__sheets__anchor_cell() {
  __google__sheets__anchor_cell__grid="$(google__sheets__grid_range "$1" "$2" "$3")" || return 1
  @jq "$__google__sheets__ranges__DIR/anchor.jq" "$__google__sheets__anchor_cell__grid" -c
}

: <<'FUN'
Prints the path of range $2 in spreadsheet $1 on the values endpoint, the
range percent-encoded so it stands as one segment of the URL.

    __google__sheets__ranges__path 1OtM "'Over cap'!A1:Y"  ->  spreadsheets/1OtM/values/%27Over%20cap%27%21A1%3AY
FUN
__google__sheets__ranges__path() {
  __google__sheets__ranges__path__range="$(http__encode "$2")"
  printf 'spreadsheets/%s/values/%s\n' "$1" "$__google__sheets__ranges__path__range"
}

: <<'FUN'
Prints the query a read sends as the account in options $1: how cells
render, UNFORMATTED_VALUE unless the options name a valueRenderOption,
and how dates render when they name a dateTimeRenderOption.
FUN
__google__sheets__ranges__read_query() {
  @let "$1" __google__sheets__ranges__read_query__ valueRenderOption dateTimeRenderOption
  @defined "$__google__sheets__ranges__read_query__valueRenderOption" || __google__sheets__ranges__read_query__valueRenderOption=UNFORMATTED_VALUE
  __google__sheets__ranges__read_query__query="$(@obj '.valueRenderOption' "$__google__sheets__ranges__read_query__valueRenderOption")"
  if @defined "$__google__sheets__ranges__read_query__dateTimeRenderOption"; then
    __google__sheets__ranges__read_query__query="$(@set "$__google__sheets__ranges__read_query__query" '.dateTimeRenderOption' "$__google__sheets__ranges__read_query__dateTimeRenderOption")"
  fi
  printf '%s\n' "$__google__sheets__ranges__read_query__query"
  @unlet __google__sheets__ranges__read_query__ valueRenderOption dateTimeRenderOption
}

: <<'FUN'
Prints how a write types its cells as the account in options $1:
USER_ENTERED unless the options name a valueInputOption.
FUN
__google__sheets__ranges__input_option() {
  @get "$1" '.valueInputOption' 'USER_ENTERED'
}

: <<'FUN'
Prints the query a write sends as the account in options $1: the
valueInputOption alone.
FUN
__google__sheets__ranges__write_query() {
  __google__sheets__ranges__write_query__input="$(__google__sheets__ranges__input_option "$1")"
  @obj '.valueInputOption' "$__google__sheets__ranges__write_query__input"
}

: <<'PUB_FUN'
Prints the cells of range $2 in spreadsheet $1 as the account in options
$3: an array of rows, empty when the range holds nothing.

    google__sheets__get_range 1OtM "'Roles'!Q2:R3" "$opts"  ->  [[true,false],[true,false]]
PUB_FUN
google__sheets__get_range() {
  __google__sheets__get_range__path="$(__google__sheets__ranges__path "$1" "$2")"
  __google__sheets__get_range__query="$(__google__sheets__ranges__read_query "$3")"
  __google__sheets__get_range__answer="$(google__get sheets "$__google__sheets__get_range__path" "$__google__sheets__get_range__query" "$3")" || return 1
  @get "$__google__sheets__get_range__answer" '.values' "$(@arr)"
}

: <<'PUB_FUN'
Writes rows $3 into range $2 of spreadsheet $1 as the account in options
$3, and prints what changed: the range written and its counts of rows,
columns and cells.

    google__sheets__put_range 1OtM "'Roles'!A1:C1" "$(@arr "$(@arr Company Role Fit)")" "$opts"  ->  {"spreadsheetId":"1OtM…","updatedRange":"Roles!A1:C1","updatedRows":1,"updatedColumns":3,"updatedCells":3}
PUB_FUN
google__sheets__put_range() {
  __google__sheets__put_range__path="$(__google__sheets__ranges__path "$1" "$2")"
  __google__sheets__put_range__query="$(__google__sheets__ranges__write_query "$4")"
  __google__sheets__put_range__body="$(@obj '.values' "$3")" || return 1
  google__put sheets "$__google__sheets__put_range__path" "$__google__sheets__put_range__body" "$__google__sheets__put_range__query" "$4"
}

: <<'PUB_FUN'
Appends rows $3 after the last row of the table that range $2 of
spreadsheet $1 lies in, as the account in options $4, and prints what
changed: the range written and its counts. Google finds the table from
the range, so a tab's name alone appends to the table on it.

    google__sheets__append_rows 1OtM "'Roles'" "$(@arr "$(@arr Acme "Staff engineer" true)")" "$opts"  ->  {"updatedRange":"Roles!A72:C72","updatedRows":1,"updatedColumns":3,"updatedCells":3}
PUB_FUN
google__sheets__append_rows() {
  __google__sheets__append_rows__path="$(__google__sheets__ranges__path "$1" "$2")"
  __google__sheets__append_rows__query="$(__google__sheets__ranges__write_query "$4")"
  __google__sheets__append_rows__body="$(@obj '.values' "$3")" || return 1
  __google__sheets__append_rows__answer="$(google__post sheets "$__google__sheets__append_rows__path:append" "$__google__sheets__append_rows__body" "$__google__sheets__append_rows__query" "$4")" || return 1
  @get "$__google__sheets__append_rows__answer" '.updates'
}

: <<'PUB_FUN'
Clears the cells of range $2 in spreadsheet $1 as the account in options
$3, leaving their formatting, and prints the range cleared.

    google__sheets__clear_range 1OtM "'Roles'!A2:Y" "$opts"  ->  {"spreadsheetId":"1OtM…","clearedRange":"Roles!A2:Y1000"}
PUB_FUN
google__sheets__clear_range() {
  __google__sheets__clear_range__path="$(__google__sheets__ranges__path "$1" "$2")"
  google__post sheets "$__google__sheets__clear_range__path:clear" "$(@obj)" "$(@obj)" "$3"
}

: <<'PUB_FUN'
Prints the cells of every range in $2, an array of A1 ranges, in
spreadsheet $1 as the account in options $3, one array of rows per range
in the order asked, in one call.

    google__sheets__batch_get 1OtM "$(@arr "'Roles'!A1:B1" "'Over cap'!A1")" "$opts"  ->  [[["Company","Role"]],[]]
PUB_FUN
google__sheets__batch_get() {
  __google__sheets__batch_get__query="$(__google__sheets__ranges__read_query "$3")"
  __google__sheets__batch_get__query="$(@set "$__google__sheets__batch_get__query" '.ranges' "$2")"
  __google__sheets__batch_get__answer="$(google__get sheets "spreadsheets/$1/values:batchGet" "$__google__sheets__batch_get__query" "$3")" || return 1
  @jq "$__google__sheets__ranges__DIR/value_ranges.jq" "$__google__sheets__batch_get__answer"
}

: <<'PUB_FUN'
Writes every entry of $2, an array of {range, values}, into spreadsheet $1
as the account in options $3 in one call, and prints what changed: the
totals and one answer per range.

    google__sheets__batch_put 1OtM "$(@arr "$(@obj '.range' "'Roles'!A1:B1" '.values' "$(@arr "$(@arr Company Role)")")")" "$opts"  ->  {"spreadsheetId":"1OtM…","totalUpdatedRows":1,…,"responses":[…]}
PUB_FUN
google__sheets__batch_put() {
  __google__sheets__batch_put__input="$(__google__sheets__ranges__input_option "$3")"
  __google__sheets__batch_put__body="$(@obj '.valueInputOption' "$__google__sheets__batch_put__input" '.data' "$2")"
  google__post sheets "spreadsheets/$1/values:batchUpdate" "$__google__sheets__batch_put__body" "$(@obj)" "$3"
}
