#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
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
its tab in quotes, and sheets_a1 builds one so a caller never hand-quotes
a title with a space in it.
DOC

__sheets_ranges__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'DOC'
Prints the A1 range for cells $2 on the tab titled $1, the title quoted
and an apostrophe in it doubled, the way Sheets reads a title; no cells
names the whole tab.

    sheets_a1 "Over cap" A1:Y  ->  'Over cap'!A1:Y
    sheets_a1 Roles ""         ->  'Roles'
DOC
sheets_a1() {
  __sheets_a1__title="$(printf '%s' "$1" | sed "s/'/''/g")"
  if @defined "$2"; then
    printf "'%s'!%s\n" "$__sheets_a1__title" "$2"
  else
    printf "'%s'\n" "$__sheets_a1__title"
  fi
}

: <<'DOC'
Prints the path of range $2 in spreadsheet $1 on the values endpoint, the
range percent-encoded so it stands as one segment of the URL.

    __sheets_ranges__path 1OtM "'Over cap'!A1:Y"  ->  spreadsheets/1OtM/values/%27Over%20cap%27%21A1%3AY
DOC
__sheets_ranges__path() {
  __sheets_ranges__path__range="$(http_encode "$2")"
  printf 'spreadsheets/%s/values/%s\n' "$1" "$__sheets_ranges__path__range"
}

: <<'DOC'
Prints the query a read sends as the account in options $1: how cells
render, UNFORMATTED_VALUE unless the options name a valueRenderOption,
and how dates render when they name a dateTimeRenderOption.
DOC
__sheets_ranges__read_query() {
  __sheets_ranges__read_query__render="$(@get "$1" '.valueRenderOption' 'UNFORMATTED_VALUE')"
  __sheets_ranges__read_query__query="$(@obj '.valueRenderOption' "$__sheets_ranges__read_query__render")"
  __sheets_ranges__read_query__dates="$(@get "$1" '.dateTimeRenderOption' '')"
  if @defined "$__sheets_ranges__read_query__dates"; then
    __sheets_ranges__read_query__query="$(@set "$__sheets_ranges__read_query__query" '.dateTimeRenderOption' "$__sheets_ranges__read_query__dates")"
  fi
  printf '%s\n' "$__sheets_ranges__read_query__query"
}

: <<'DOC'
Prints how a write types its cells as the account in options $1:
USER_ENTERED unless the options name a valueInputOption.
DOC
__sheets_ranges__input_option() {
  @get "$1" '.valueInputOption' 'USER_ENTERED'
}

: <<'DOC'
Prints the query a write sends as the account in options $1: the
valueInputOption alone.
DOC
__sheets_ranges__write_query() {
  __sheets_ranges__write_query__input="$(__sheets_ranges__input_option "$1")"
  @obj '.valueInputOption' "$__sheets_ranges__write_query__input"
}

: <<'DOC'
Prints the cells of range $2 in spreadsheet $1 as the account in options
$3: an array of rows, empty when the range holds nothing.

    sheets_get_range 1OtM "'Roles'!Q2:R3" "$opts"  ->  [[true,false],[true,false]]
DOC
sheets_get_range() {
  __sheets_get_range__path="$(__sheets_ranges__path "$1" "$2")"
  __sheets_get_range__query="$(__sheets_ranges__read_query "$3")"
  __sheets_get_range__answer="$(google_get sheets "$__sheets_get_range__path" "$__sheets_get_range__query" "$3")" || return 1
  @get "$__sheets_get_range__answer" '.values' "$(@arr)"
}

: <<'DOC'
Writes rows $3 into range $2 of spreadsheet $1 as the account in options
$3, and prints what changed: the range written and its counts of rows,
columns and cells.

    sheets_put_range 1OtM "'Roles'!A1:C1" "$(@arr "$(@arr Company Role Fit)")" "$opts"  ->  {"spreadsheetId":"1OtM…","updatedRange":"Roles!A1:C1","updatedRows":1,"updatedColumns":3,"updatedCells":3}
DOC
sheets_put_range() {
  __sheets_put_range__path="$(__sheets_ranges__path "$1" "$2")"
  __sheets_put_range__query="$(__sheets_ranges__write_query "$4")"
  __sheets_put_range__body="$(@obj '.values' "$3")"
  google_put sheets "$__sheets_put_range__path" "$__sheets_put_range__body" "$__sheets_put_range__query" "$4"
}

: <<'DOC'
Appends rows $3 after the last row of the table that range $2 of
spreadsheet $1 lies in, as the account in options $4, and prints what
changed: the range written and its counts. Google finds the table from
the range, so a tab's name alone appends to the table on it.

    sheets_append_rows 1OtM "'Roles'" "$(@arr "$(@arr Acme "Staff engineer" true)")" "$opts"  ->  {"updatedRange":"Roles!A72:C72","updatedRows":1,"updatedColumns":3,"updatedCells":3}
DOC
sheets_append_rows() {
  __sheets_append_rows__path="$(__sheets_ranges__path "$1" "$2")"
  __sheets_append_rows__query="$(__sheets_ranges__write_query "$4")"
  __sheets_append_rows__body="$(@obj '.values' "$3")"
  __sheets_append_rows__answer="$(google_post sheets "$__sheets_append_rows__path:append" "$__sheets_append_rows__body" "$__sheets_append_rows__query" "$4")" || return 1
  @get "$__sheets_append_rows__answer" '.updates'
}

: <<'DOC'
Clears the cells of range $2 in spreadsheet $1 as the account in options
$3, leaving their formatting, and prints the range cleared.

    sheets_clear_range 1OtM "'Roles'!A2:Y" "$opts"  ->  {"spreadsheetId":"1OtM…","clearedRange":"Roles!A2:Y1000"}
DOC
sheets_clear_range() {
  __sheets_clear_range__path="$(__sheets_ranges__path "$1" "$2")"
  google_post sheets "$__sheets_clear_range__path:clear" "$(@obj)" "$(@obj)" "$3"
}

: <<'DOC'
Prints the cells of every range in $2, an array of A1 ranges, in
spreadsheet $1 as the account in options $3, one array of rows per range
in the order asked, in one call.

    sheets_batch_get 1OtM "$(@arr "'Roles'!A1:B1" "'Over cap'!A1")" "$opts"  ->  [[["Company","Role"]],[]]
DOC
sheets_batch_get() {
  __sheets_batch_get__query="$(__sheets_ranges__read_query "$3")"
  __sheets_batch_get__query="$(@set "$__sheets_batch_get__query" '.ranges' "$2")"
  __sheets_batch_get__answer="$(google_get sheets "spreadsheets/$1/values:batchGet" "$__sheets_batch_get__query" "$3")" || return 1
  @jq "$__sheets_ranges__DIR/value_ranges.jq" "$__sheets_batch_get__answer"
}

: <<'DOC'
Writes every entry of $2, an array of {range, values}, into spreadsheet $1
as the account in options $3 in one call, and prints what changed: the
totals and one answer per range.

    sheets_batch_put 1OtM "$(@arr "$(@obj '.range' "'Roles'!A1:B1" '.values' "$(@arr "$(@arr Company Role)")")")" "$opts"  ->  {"spreadsheetId":"1OtM…","totalUpdatedRows":1,…,"responses":[…]}
DOC
sheets_batch_put() {
  __sheets_batch_put__input="$(__sheets_ranges__input_option "$3")"
  __sheets_batch_put__body="$(@obj '.valueInputOption' "$__sheets_batch_put__input" '.data' "$2")"
  google_post sheets "spreadsheets/$1/values:batchUpdate" "$__sheets_batch_put__body" "$(@obj)" "$3"
}
