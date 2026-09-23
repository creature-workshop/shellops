#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/csv/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Sheets tables as CSV: a whole tab replaced from a file on disk, and a tab
written out to one.

The file is read and written by lib/csv. Going up, every cell is text and
the sheet types it the way a person typing it would, so TRUE, 12 and
2026-09-09 become a boolean, a number and a date, and 007 becomes 7.
Coming down, cells are asked for as the strings the sheet shows, so a
boolean reads TRUE and a date reads as it was entered, and the file comes
back as it went up apart from what typing changed; the sheet drops a
row's trailing empty cells, and the writer pads them back. A tab's grid
must hold the table, or Google refuses the write naming the limit.
MODULE

: <<'FUN'
Prints the size of the table rows $1 make, as a caller reads it.

    __google__sheets__csv__size '[["a","b"],["c"]]'  ->  2 rows, 2 columns
FUN
__google__sheets__csv__size() {
  __google__sheets__csv__size__rows="$(@len "$1")"
  __google__sheets__csv__size__columns="$(csv__width "$1")"
  printf '%s rows, %s columns\n' "$__google__sheets__csv__size__rows" "$__google__sheets__csv__size__columns"
}

: <<'PUB_FUN'
Replaces the tab titled $2 in spreadsheet $1 with the table in CSV file $3
as the account in options $4, adding the tab when it is missing and
clearing what it held, and prints the size written. The tab keeps its id,
so every range, formula and thread that points at it still does.

    google__sheets__put_csv 1OtM Roles job_targets.csv "$opts"  ->  71 rows, 25 columns
PUB_FUN
google__sheets__put_csv() {
  __google__sheets__put_csv__rows="$(csv__rows "$3")" || return 1
  google__sheets__ensure_tab "$1" "$2" "$4" > /dev/null || return 1
  __google__sheets__put_csv__whole="$(google__sheets__a1 "$2" "")"
  google__sheets__clear_range "$1" "$__google__sheets__put_csv__whole" "$4" > /dev/null || return 1
  google__sheets__put_range "$1" "$__google__sheets__put_csv__whole" "$__google__sheets__put_csv__rows" "$4" > /dev/null || return 1
  __google__sheets__csv__size "$__google__sheets__put_csv__rows"
}

: <<'PUB_FUN'
Writes the table on the tab titled $2 in spreadsheet $1 to CSV file $3
as the account in options $4, cells as the sheet shows them, and prints
the size written: the inverse of google__sheets__put_csv.

    google__sheets__get_csv 1OtM Roles job_targets.csv "$opts"  ->  71 rows, 25 columns
PUB_FUN
google__sheets__get_csv() {
  __google__sheets__get_csv__shown="$(@set "$4" \
    '.valueRenderOption' 'FORMATTED_VALUE' \
    '.dateTimeRenderOption' 'FORMATTED_STRING'
  )"
  __google__sheets__get_csv__whole="$(google__sheets__a1 "$2" "")"
  __google__sheets__get_csv__rows="$(google__sheets__get_range "$1" "$__google__sheets__get_csv__whole" "$__google__sheets__get_csv__shown")" || return 1
  csv__lines "$__google__sheets__get_csv__rows" > "$3" || return 1
  __google__sheets__csv__size "$__google__sheets__get_csv__rows"
}
