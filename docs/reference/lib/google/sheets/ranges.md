# lib/google/sheets/ranges.sh (fragment)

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

## Public functions

### `google__sheets__a1`

Prints the A1 range for cells $2 on the tab titled $1, the title quoted
and an apostrophe in it doubled, the way Sheets reads a title; no cells
names the whole tab.

    google__sheets__a1 "Over cap" A1:Y  ->  'Over cap'!A1:Y
    google__sheets__a1 Roles ""         ->  'Roles'

### `google__sheets__grid_range`

Prints the grid range Google addresses for A1 range $2 in spreadsheet $1
as the account in options $3: the tab's id, and its rows and columns as
indexes from 0 with ends exclusive, each side left out where the range
is open that way. The range must name its tab.

    google__sheets__grid_range 1OtM "'Roles'!A2:B200" "$opts"  ->  {"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":0,"endColumnIndex":2}
    google__sheets__grid_range 1OtM "'Roles'" "$opts"          ->  {"sheetId":7}

### `google__sheets__anchor_cell`

Prints the cell A1 range $2 of spreadsheet $1 starts on as Google's
GridCoordinate, as the account in options $3: the tab, and the row and
column counted from 0; where a chart is anchored or a pivot is written.

    google__sheets__anchor_cell 1OtM "'Dashboard'!B2" "$opts"  ->  {"sheetId":7,"rowIndex":1,"columnIndex":1}

### `google__sheets__get_range`

Prints the cells of range $2 in spreadsheet $1 as the account in options
$3: an array of rows, empty when the range holds nothing.

    google__sheets__get_range 1OtM "'Roles'!Q2:R3" "$opts"  ->  [[true,false],[true,false]]

### `google__sheets__put_range`

Writes rows $3 into range $2 of spreadsheet $1 as the account in options
$3, and prints what changed: the range written and its counts of rows,
columns and cells.

    google__sheets__put_range 1OtM "'Roles'!A1:C1" "$(@arr "$(@arr Company Role Fit)")" "$opts"  ->  {"spreadsheetId":"1OtM…","updatedRange":"Roles!A1:C1","updatedRows":1,"updatedColumns":3,"updatedCells":3}

### `google__sheets__append_rows`

Appends rows $3 after the last row of the table that range $2 of
spreadsheet $1 lies in, as the account in options $4, and prints what
changed: the range written and its counts. Google finds the table from
the range, so a tab's name alone appends to the table on it.

    google__sheets__append_rows 1OtM "'Roles'" "$(@arr "$(@arr Acme "Staff engineer" true)")" "$opts"  ->  {"updatedRange":"Roles!A72:C72","updatedRows":1,"updatedColumns":3,"updatedCells":3}

### `google__sheets__clear_range`

Clears the cells of range $2 in spreadsheet $1 as the account in options
$3, leaving their formatting, and prints the range cleared.

    google__sheets__clear_range 1OtM "'Roles'!A2:Y" "$opts"  ->  {"spreadsheetId":"1OtM…","clearedRange":"Roles!A2:Y1000"}

### `google__sheets__batch_get`

Prints the cells of every range in $2, an array of A1 ranges, in
spreadsheet $1 as the account in options $3, one array of rows per range
in the order asked, in one call.

    google__sheets__batch_get 1OtM "$(@arr "'Roles'!A1:B1" "'Over cap'!A1")" "$opts"  ->  [[["Company","Role"]],[]]

### `google__sheets__batch_put`

Writes every entry of $2, an array of {range, values}, into spreadsheet $1
as the account in options $3 in one call, and prints what changed: the
totals and one answer per range.

    google__sheets__batch_put 1OtM "$(@arr "$(@obj '.range' "'Roles'!A1:B1" '.values' "$(@arr "$(@arr Company Role)")")")" "$opts"  ->  {"spreadsheetId":"1OtM…","totalUpdatedRows":1,…,"responses":[…]}

## Private functions

- `__google__sheets__ranges__title`
- `__google__sheets__ranges__cells`
- `__google__sheets__ranges__path`
- `__google__sheets__ranges__read_query`
- `__google__sheets__ranges__input_option`
- `__google__sheets__ranges__write_query`

