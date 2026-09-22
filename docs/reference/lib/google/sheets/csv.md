# lib/google/sheets/csv.sh (module)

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

## Public functions

### `google__sheets__put_csv`

Replaces the tab titled $2 in spreadsheet $1 with the table in CSV file $3
as the account in options $4, adding the tab when it is missing and
clearing what it held, and prints the size written. The tab keeps its id,
so every range, formula and thread that points at it still does.

    google__sheets__put_csv 1OtM Roles job_targets.csv "$opts"  ->  71 rows, 25 columns

### `google__sheets__get_csv`

Writes the table on the tab titled $2 in spreadsheet $1 to CSV file $3
as the account in options $4, cells as the sheet shows them, and prints
the size written: the inverse of google__sheets__put_csv.

    google__sheets__get_csv 1OtM Roles job_targets.csv "$opts"  ->  71 rows, 25 columns

## Private functions

- `__google__sheets__csv__size`

