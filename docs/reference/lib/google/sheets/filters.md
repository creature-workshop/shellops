# lib/google/sheets/filters.sh (fragment)

Sheets filters: the view a person gets when they open a tab.

A basic filter is the one filter a tab shows everyone, set over a range
with criteria per column and cleared. A filter view is a saved one under
a title, so "Possible clients" is a click and never re-filtered by hand:
listed, added, updated and deleted. A criterion names a column by letter
and one test of its cells: equals, contains, greater_than, less_than,
not_empty, empty, or hide, the values kept out of view; criteria are one
criterion or an array of them.

## Public functions

### `google__sheets__set_basic_filter`

Sets the basic filter of the tab A1 range $2 names in spreadsheet $1
over that range, the tab alone for every cell on it, under criteria $3,
nothing for none, as the account in options $4. Prints nothing.

    google__sheets__set_basic_filter 1OtM "'Roles'!A1:Y200" "$(@obj '.column' R '.equals' TRUE)" "$opts"

### `google__sheets__clear_basic_filter`

Clears the basic filter of the tab titled $2 in spreadsheet $1 as the
account in options $3. Prints nothing.

    google__sheets__clear_basic_filter 1OtM Roles "$opts"

### `google__sheets__list_filter_views`

Prints the filter views of spreadsheet $1 as the account in options $2,
one row each across every tab: {filterViewId, tab, title, range}.

    google__sheets__list_filter_views 1OtM "$opts"  ->  [{"filterViewId":1543,"tab":"Roles","title":"Possible clients","range":{"sheetId":7,…}}]

### `google__sheets__add_filter_view`

Saves a filter view titled $3 over A1 range $2 of spreadsheet $1, the
tab alone for every cell on it, under criteria $4, as the account in
options $5, and prints the view Google made: {filterViewId, title,
range, criteria}.

    google__sheets__add_filter_view 1OtM Roles "Possible clients" "$(@obj '.column' R '.equals' TRUE)" "$opts"  ->  {"filterViewId":1543,"title":"Possible clients",…}

### `google__sheets__update_filter_view`

Gives filter view $2 of spreadsheet $1 the title $3 and, when there are
any, the criteria $4, keeping its range, as the account in options $5.
Prints nothing.

    google__sheets__update_filter_view 1OtM 1543 "Possible clients" "$(@obj '.column' R '.equals' TRUE)" "$opts"

### `google__sheets__delete_filter_view`

Deletes filter view $2 of spreadsheet $1 as the account in options $3,
the saved view only and never the cells. Prints nothing.

    google__sheets__delete_filter_view 1OtM 1543 "$opts"

## Private functions

- `__google__sheets__filters__criteria`
- `__google__sheets__filters__filter`

