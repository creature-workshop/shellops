# lib/google/sheets/charts.sh (fragment)

Sheets charts: a derived view of a range, embedded in a tab. A chart's
spec is the API's own, read from a file through google__sheets__spec_file and
passed through; the client adds the cell the chart is anchored on, the
one an A1 address names. Listed, added, given a new spec, and deleted;
a deleted chart comes back through the spreadsheet's version history,
which is what lets an agent delete one.

## Public functions

### `google__sheets__list_charts`

Prints the charts embedded in the tab titled $2 of spreadsheet $1 as the
account in options $3: each {chartId, title, anchor}, the anchor the row
and column the chart sits on, counted from 0.

    google__sheets__list_charts 1OtM Dashboard "$opts"  ->  [{"chartId":1928374650,"title":"Applications per week","anchor":{"rowIndex":1,"columnIndex":1}}]

### `google__sheets__add_chart`

Embeds a chart with the spec in file $2 in spreadsheet $1, anchored on
the cell A1 address $3 names, as the account in options $4, and prints
its id.

    google__sheets__add_chart 1OtM per-week.json "'Dashboard'!B2" "$opts"  ->  1928374650

### `google__sheets__update_chart`

Gives chart $2 of spreadsheet $1 the spec in file $3 as the account in
options $4, keeping where it sits. Prints nothing.

    google__sheets__update_chart 1OtM 1928374650 per-week.json "$opts"

### `google__sheets__delete_chart`

Deletes chart $2 from spreadsheet $1 as the account in options $3, the
chart only and never the cells it reads. Prints nothing.

    google__sheets__delete_chart 1OtM 1928374650 "$opts"

## Private functions

- `__google__sheets__charts__of`

