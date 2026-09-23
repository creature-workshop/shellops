# lib/google/sheets/pivots.sh (fragment)

Sheets pivot tables: a summary of a range, written into the cell it
anchors on and rendered from there. A pivot's spec is the API's own,
read from a file through google__sheets__spec_file and passed through; the client
writes it into the cell an A1 address names under a fields mask of
pivotTable alone, so the cell's value and look stay as they are, and
clears it the same way.

## Public functions

### `google__sheets__set_pivot`

Writes the pivot table with the spec in file $3 into the cell A1
address $2 of spreadsheet $1 names, as the account in options $4.
Prints nothing.

    google__sheets__set_pivot 1OtM "'Dashboard'!F2" by-status.json "$opts"

### `google__sheets__clear_pivot`

Takes the pivot table off the cell A1 address $2 of spreadsheet $1
names, as the account in options $3, leaving the cell's own value and
look. Prints nothing.

    google__sheets__clear_pivot 1OtM "'Dashboard'!F2" "$opts"

## Private functions

- `__google__sheets__pivots__request`

