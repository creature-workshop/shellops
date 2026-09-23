# lib/google/sheets/dimensions.sh (fragment)

Sheets rows and columns: things with a position and a size, inserted,
deleted, moved, sized and frozen.

A caller speaks the way the sheet reads: rows count from 1 and columns go
by letter, and the translation to the indexes Google counts from 0
happens here once. Inserted rows or columns take the formatting of the
one before them, except at the top or the left, where there is none.
Deleting rows or columns is recoverable through the spreadsheet's version
history, which is what lets an agent do it, but references into them
break. A move names the row or column the moved ones come to rest before,
counted before the move.

## Public functions

### `google__sheets__column_index`

Prints the index Google counts column $1 by, A being 0, Z 25, AA 26, in
either case.

    google__sheets__column_index AZ  ->  51

### `google__sheets__with_column_index`

Prints struct $1 with the index of the column its column letter names
beside it, under index, for a spec or criterion Google keys by index.

    google__sheets__with_column_index "$(@obj '.column' R '.equals' TRUE)"  ->  {"column":"R","equals":"TRUE","index":17}

### `google__sheets__insert_rows`

Inserts $4 rows before row $3 of tab $2 in spreadsheet $1 as the account
in options $5.

    google__sheets__insert_rows 1OtM Roles 2 3 "$opts"

### `google__sheets__delete_rows`

Deletes $4 rows from row $3 of tab $2 in spreadsheet $1 as the account in
options $5.

    google__sheets__delete_rows 1OtM Roles 72 1 "$opts"

### `google__sheets__move_rows`

Moves $4 rows from row $3 of tab $2 in spreadsheet $1 to rest before row
$5, counted before the move, as the account in options $6.

    google__sheets__move_rows 1OtM Roles 40 1 2 "$opts"

### `google__sheets__insert_columns`

Inserts $4 columns before column $3, a letter, of tab $2 in spreadsheet $1
as the account in options $5.

    google__sheets__insert_columns 1OtM Roles D 1 "$opts"

### `google__sheets__delete_columns`

Deletes $4 columns from column $3, a letter, of tab $2 in spreadsheet $1
as the account in options $5.

    google__sheets__delete_columns 1OtM Roles Z 2 "$opts"

### `google__sheets__move_columns`

Moves $4 columns from column $3 of tab $2 in spreadsheet $1 to rest before
column $5, both letters counted before the move, as the account in
options $6.

    google__sheets__move_columns 1OtM Roles Q 2 B "$opts"

### `google__sheets__set_row_height`

Sets row $3 of tab $2 in spreadsheet $1 to $4 pixels high as the account
in options $5.

    google__sheets__set_row_height 1OtM Roles 1 42 "$opts"

### `google__sheets__set_column_width`

Sets column $3, a letter, of tab $2 in spreadsheet $1 to $4 pixels wide
as the account in options $5.

    google__sheets__set_column_width 1OtM Roles B 240 "$opts"

### `google__sheets__auto_resize`

Fits the columns of span $3, A:Y or a lone C, on tab $2 in spreadsheet $1
to their contents as the account in options $4.

    google__sheets__auto_resize 1OtM Roles A:Y "$opts"

### `google__sheets__freeze`

Freezes the first $3 rows and $4 columns of tab $2 in spreadsheet $1 as
the account in options $5, so a header and a leading column stay put
while the rest scrolls; 0 of either unfreezes it.

    google__sheets__freeze 1OtM Roles 1 3 "$opts"

## Private functions

- `__google__sheets__dimensions__range`
- `__google__sheets__dimensions__rows`
- `__google__sheets__dimensions__columns`
- `__google__sheets__dimensions__insert`
- `__google__sheets__dimensions__delete`
- `__google__sheets__dimensions__move`
- `__google__sheets__dimensions__resize`
- `__google__sheets__dimensions__span_from`
- `__google__sheets__dimensions__span_to`

