#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets protected ranges: a range with a lock, listed, set and lifted.
The header row of a tracker is the first use.

A protection either warns, when the options say warning_only, so anyone
editing sees a prompt and may go on, or restricts editing to the account
that set it, which is Google's default when no editors are named. A
lifted protection comes back through the spreadsheet's version history,
which is what lets an agent lift one.
FRAGMENT

__google__sheets__protected__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'PUB_FUN'
Prints the protected ranges of spreadsheet $1 as the account in options
$2, one row each across every tab: {protectedRangeId, tab, description,
warningOnly, range}, the range as Google's grid indexes.

    google__sheets__list_protected_ranges 1OtM "$opts"  ->  [{"protectedRangeId":1926,"tab":"Roles","description":"Header","warningOnly":true,"range":{"sheetId":7,"startRowIndex":0,"endRowIndex":1}}]
PUB_FUN
google__sheets__list_protected_ranges() {
  __google__sheets__list_protected_ranges__fields="$(google__fields "$__google__sheets__protected__DIR/protected.fields")"
  __google__sheets__list_protected_ranges__opts="$(@set "$2" '.fields' "$__google__sheets__list_protected_ranges__fields")"
  __google__sheets__list_protected_ranges__spreadsheet="$(google__sheets__get "$1" "$__google__sheets__list_protected_ranges__opts")" || return 1
  @jq "$__google__sheets__protected__DIR/protected.jq" "$__google__sheets__list_protected_ranges__spreadsheet" -c
}

: <<'PUB_FUN'
Protects A1 range $2 of spreadsheet $1 under description $3 as the
account in options $4, warning only when the options say warning_only
and restricted to the account otherwise, and prints the protected range
Google made: {protectedRangeId, range, description, warningOnly, …}.

    google__sheets__protect_range 1OtM "'Roles'!1:1" "Header" "$(@set "$opts" '.warning_only' true)"  ->  {"protectedRangeId":1926,"range":{…},"description":"Header","warningOnly":true}
PUB_FUN
google__sheets__protect_range() {
  __google__sheets__protect_range__grid="$(google__sheets__grid_range "$1" "$2" "$4")" || return 1
  __google__sheets__protect_range__warning="$(@get "$4" '.warning_only' false)"
  __google__sheets__protect_range__request="$(@obj \
    '.addProtectedRange.protectedRange.range' "$__google__sheets__protect_range__grid" \
    '.addProtectedRange.protectedRange.description' "$3" \
    '.addProtectedRange.protectedRange.warningOnly' "$__google__sheets__protect_range__warning"
  )"
  __google__sheets__protect_range__reply="$(google__sheets__update "$1" "$__google__sheets__protect_range__request" "$4")" || return 1
  @get "$__google__sheets__protect_range__reply" '.addProtectedRange.protectedRange'
}

: <<'PUB_FUN'
Lifts protection $2 off spreadsheet $1 as the account in options $3, the
lock only and never the cells. Prints nothing.

    google__sheets__unprotect_range 1OtM 1926 "$opts"
PUB_FUN
google__sheets__unprotect_range() {
  __google__sheets__unprotect_range__request="$(@obj '.deleteProtectedRange.protectedRangeId' "$2")"
  google__sheets__update "$1" "$__google__sheets__unprotect_range__request" "$3" > /dev/null
}
