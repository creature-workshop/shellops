#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets cells: one value at one address, read, written and cleared.

A cell is a range of one, so every verb here rides the range verbs and
adds nothing to the wire: the read takes the first cell of the rows a
range read answers, the write sends one row of one cell. A value reads
back typed, a boolean as true, a number unformatted, a formula as its
result unless the options name FORMULA under valueRenderOption, the
same option a range read takes. A value goes in the way a person typing
it would, so =SUM(A1:A3), TRUE and 2026-09-15 arrive as a formula, a
boolean and a date, unless the options name RAW under valueInputOption
for text that must stay text; the value travels as text either way, so
007 under RAW stays 007. A range naming more than one cell reads or
writes its first.
FRAGMENT

: <<'PUB_FUN'
Prints the value of cell $2 in spreadsheet $1 as the account in options
$3, typed, or nothing for an empty cell.

    google__sheets__get_cell 1OtM "'Roles'!W3" "$opts"  ->  Applied
    google__sheets__get_cell 1OtM "'Roles'!R3" "$opts"  ->  true
PUB_FUN
google__sheets__get_cell() {
  __google__sheets__get_cell__rows="$(google__sheets__get_range "$1" "$2" "$3")" || return 1
  @get "$__google__sheets__get_cell__rows" '.[0][0]' ''
}

: <<'PUB_FUN'
Writes value $3 into cell $2 of spreadsheet $1 as the account in options
$3, typed as a person typing it would be unless the options say RAW.
Prints nothing.

    google__sheets__put_cell 1OtM "'Roles'!W3" Applied "$opts"
    google__sheets__put_cell 1OtM "'Roles'!S3" "=COUNTIF(R:R, TRUE)" "$opts"
PUB_FUN
google__sheets__put_cell() {
  __google__sheets__put_cell__value="$(@wrap "$3")"
  __google__sheets__put_cell__row="$(@arr "$__google__sheets__put_cell__value")"
  __google__sheets__put_cell__rows="$(@arr "$__google__sheets__put_cell__row")"
  google__sheets__put_range "$1" "$2" "$__google__sheets__put_cell__rows" "$4" > /dev/null
}

: <<'PUB_FUN'
Clears cell $2 of spreadsheet $1 as the account in options $3, leaving
its formatting. Prints nothing.

    google__sheets__clear_cell 1OtM "'Roles'!W3" "$opts"
PUB_FUN
google__sheets__clear_cell() {
  google__sheets__clear_range "$1" "$2" "$3" > /dev/null
}
