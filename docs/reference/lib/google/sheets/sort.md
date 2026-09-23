# lib/google/sheets/sort.sh (fragment)

Sheets sorting: the rows of a range put in order once, by one column or
several. A sort moves the cells and is not a view, so it stands apart
from the filters and leaves them alone. A spec names a column by letter
and an order, asc or desc, asc unless said; specs are one spec or an
array of them, the first deciding and the rest breaking ties.

## Public functions

### `google__sheets__sort_range`

Sorts the rows of A1 range $2 in spreadsheet $1 by specs $3, one spec or
an array of them, as the account in options $4. Prints nothing.

    google__sheets__sort_range 1OtM "'Roles'!A2:Y200" "$(@arr "$(@obj '.column' W)" "$(@obj '.column' I '.order' desc)")" "$opts"

## Private functions

- `__google__sheets__sort__specs`

