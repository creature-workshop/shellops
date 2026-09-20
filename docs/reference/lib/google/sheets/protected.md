# lib/google/sheets/protected.sh (fragment)

Sheets protected ranges: a range with a lock, listed, set and lifted.
The header row of a tracker is the first use.

A protection either warns, when the options say warning_only, so anyone
editing sees a prompt and may go on, or restricts editing to the account
that set it, which is Google's default when no editors are named. A
lifted protection comes back through the spreadsheet's version history,
which is what lets an agent lift one.

## Public functions

### `sheets_list_protected_ranges`

Prints the protected ranges of spreadsheet $1 as the account in options
$2, one row each across every tab: {protectedRangeId, tab, description,
warningOnly, range}, the range as Google's grid indexes.

    sheets_list_protected_ranges 1OtM "$opts"  ->  [{"protectedRangeId":1926,"tab":"Roles","description":"Header","warningOnly":true,"range":{"sheetId":7,"startRowIndex":0,"endRowIndex":1}}]

### `sheets_protect_range`

Protects A1 range $2 of spreadsheet $1 under description $3 as the
account in options $4, warning only when the options say warning_only
and restricted to the account otherwise, and prints the protected range
Google made: {protectedRangeId, range, description, warningOnly, …}.

    sheets_protect_range 1OtM "'Roles'!1:1" "Header" "$(@set "$opts" '.warning_only' true)"  ->  {"protectedRangeId":1926,"range":{…},"description":"Header","warningOnly":true}

### `sheets_unprotect_range`

Lifts protection $2 off spreadsheet $1 as the account in options $3, the
lock only and never the cells. Prints nothing.

    sheets_unprotect_range 1OtM 1926 "$opts"

## Private functions


