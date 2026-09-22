# lib/csv/api.sh (module)

CSV files as tables: a file read into rows, and rows written out as a file.

A table is an array of rows, each row an array of cells, and a CSV is
RFC 4180: a comma between cells, a cell quoted when it holds a comma, a
quote or a line break, a quote inside doubled. Reading keeps every cell
as the text it was, since a CSV carries no types; writing quotes only
where the rule demands it and pads every row to the widest, so a ragged
table comes out rectangular.

## Public functions

### `csv__rows`

Prints the rows of CSV file $1, each cell a string, or fails when a quoted
cell is left open at the end of the file.

    csv__rows job_targets.csv  ->  [["Company","Role"],["Acme","Staff engineer, platform"]]

### `csv__lines`

Prints rows $1 as CSV lines, a cell quoted only when it must be and every
row padded to the table's width.

    csv__lines '[["a","b, c"],["x"]]'  ->  a,"b, c"
                                          x,

### `csv__width`

Prints the width of the table rows $1 make: the cells in its widest row,
0 for no rows.

    csv__width '[["a","b"],["c"]]'  ->  2

## Private functions


