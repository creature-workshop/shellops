#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/dimensions.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets filters: the view a person gets when they open a tab.

A basic filter is the one filter a tab shows everyone, set over a range
with criteria per column and cleared. A filter view is a saved one under
a title, so "Possible clients" is a click and never re-filtered by hand:
listed, added, updated and deleted. A criterion names a column by letter
and one test of its cells: equals, contains, greater_than, less_than,
not_empty, empty, or hide, the values kept out of view; criteria are one
criterion or an array of them.
FRAGMENT

__sheets_filters__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'FUN'
Prints criteria $1, one criterion or an array of them, as the criteria
map a filter takes: each column's index to the condition its test names,
or to the values it hides. A criterion naming no test is refused.

    __sheets_filters__criteria "$(@obj '.column' R '.equals' TRUE)"  ->  {"17":{"condition":{"type":"TEXT_EQ","values":[{"userEnteredValue":"TRUE"}]}}}
FUN
__sheets_filters__criteria() {
  __sheets_filters__criteria__many="$1"
  if [ "$(@typeof "$1")" = object ]; then
    __sheets_filters__criteria__many="$(@arr "$1")"
  fi
  __sheets_filters__criteria__indexed="$(@map sheets_with_column_index "$__sheets_filters__criteria__many")"
  @jq "$__sheets_filters__DIR/criteria.jq" "$__sheets_filters__criteria__indexed" -c -L "$__sheets_filters__DIR"
}

: <<'FUN'
Prints the filter over grid range $1 under criteria $2, the criteria
left off when there are none.
FUN
__sheets_filters__filter() {
  __sheets_filters__filter__filter="$(@obj '.range' "$1")"
  if ! @defined "$2"; then
    printf '%s\n' "$__sheets_filters__filter__filter"
    return 0
  fi
  __sheets_filters__filter__criteria="$(__sheets_filters__criteria "$2")" || return 1
  @set "$__sheets_filters__filter__filter" '.criteria' "$__sheets_filters__filter__criteria"
}

: <<'PUB_FUN'
Sets the basic filter of the tab A1 range $2 names in spreadsheet $1
over that range, the tab alone for every cell on it, under criteria $3,
nothing for none, as the account in options $4. Prints nothing.

    sheets_set_basic_filter 1OtM "'Roles'!A1:Y200" "$(@obj '.column' R '.equals' TRUE)" "$opts"
PUB_FUN
sheets_set_basic_filter() {
  __sheets_set_basic_filter__grid="$(sheets_grid_range "$1" "$2" "$4")" || return 1
  __sheets_set_basic_filter__filter="$(__sheets_filters__filter "$__sheets_set_basic_filter__grid" "$3")" || return 1
  __sheets_set_basic_filter__request="$(@obj '.setBasicFilter.filter' "$__sheets_set_basic_filter__filter")"
  sheets_update "$1" "$__sheets_set_basic_filter__request" "$4" > /dev/null
}

: <<'PUB_FUN'
Clears the basic filter of the tab titled $2 in spreadsheet $1 as the
account in options $3. Prints nothing.

    sheets_clear_basic_filter 1OtM Roles "$opts"
PUB_FUN
sheets_clear_basic_filter() {
  __sheets_clear_basic_filter__id="$(sheets_tab_id "$1" "$2" "$3")" || return 1
  __sheets_clear_basic_filter__request="$(@obj '.clearBasicFilter.sheetId' "$__sheets_clear_basic_filter__id")"
  sheets_update "$1" "$__sheets_clear_basic_filter__request" "$3" > /dev/null
}

: <<'PUB_FUN'
Prints the filter views of spreadsheet $1 as the account in options $2,
one row each across every tab: {filterViewId, tab, title, range}.

    sheets_list_filter_views 1OtM "$opts"  ->  [{"filterViewId":1543,"tab":"Roles","title":"Possible clients","range":{"sheetId":7,…}}]
PUB_FUN
sheets_list_filter_views() {
  __sheets_list_filter_views__fields="$(google_fields "$__sheets_filters__DIR/filter_views.fields")"
  __sheets_list_filter_views__opts="$(@set "$2" '.fields' "$__sheets_list_filter_views__fields")"
  __sheets_list_filter_views__spreadsheet="$(sheets_get "$1" "$__sheets_list_filter_views__opts")" || return 1
  @jq "$__sheets_filters__DIR/filter_views.jq" "$__sheets_list_filter_views__spreadsheet" -c
}

: <<'PUB_FUN'
Saves a filter view titled $3 over A1 range $2 of spreadsheet $1, the
tab alone for every cell on it, under criteria $4, as the account in
options $5, and prints the view Google made: {filterViewId, title,
range, criteria}.

    sheets_add_filter_view 1OtM Roles "Possible clients" "$(@obj '.column' R '.equals' TRUE)" "$opts"  ->  {"filterViewId":1543,"title":"Possible clients",…}
PUB_FUN
sheets_add_filter_view() {
  __sheets_add_filter_view__grid="$(sheets_grid_range "$1" "$2" "$5")" || return 1
  __sheets_add_filter_view__filter="$(__sheets_filters__filter "$__sheets_add_filter_view__grid" "$4")" || return 1
  __sheets_add_filter_view__filter="$(@set "$__sheets_add_filter_view__filter" '.title' "$3")"
  __sheets_add_filter_view__request="$(@obj '.addFilterView.filter' "$__sheets_add_filter_view__filter")"
  __sheets_add_filter_view__reply="$(sheets_update "$1" "$__sheets_add_filter_view__request" "$5")" || return 1
  @get "$__sheets_add_filter_view__reply" '.addFilterView.filter'
}

: <<'PUB_FUN'
Gives filter view $2 of spreadsheet $1 the title $3 and, when there are
any, the criteria $4, keeping its range, as the account in options $5.
Prints nothing.

    sheets_update_filter_view 1OtM 1543 "Possible clients" "$(@obj '.column' R '.equals' TRUE)" "$opts"
PUB_FUN
sheets_update_filter_view() {
  __sheets_update_filter_view__filter="$(@obj '.filterViewId' "$2" '.title' "$3")"
  __sheets_update_filter_view__fields="title"
  if @defined "$4"; then
    __sheets_update_filter_view__criteria="$(__sheets_filters__criteria "$4")" || return 1
    __sheets_update_filter_view__filter="$(@set "$__sheets_update_filter_view__filter" '.criteria' "$__sheets_update_filter_view__criteria")"
    __sheets_update_filter_view__fields="title,criteria"
  fi
  __sheets_update_filter_view__request="$(@obj \
    '.updateFilterView.filter' "$__sheets_update_filter_view__filter" \
    '.updateFilterView.fields' "$__sheets_update_filter_view__fields"
  )"
  sheets_update "$1" "$__sheets_update_filter_view__request" "$5" > /dev/null
}

: <<'PUB_FUN'
Deletes filter view $2 of spreadsheet $1 as the account in options $3,
the saved view only and never the cells. Prints nothing.

    sheets_delete_filter_view 1OtM 1543 "$opts"
PUB_FUN
sheets_delete_filter_view() {
  __sheets_delete_filter_view__request="$(@obj '.deleteFilterView.filterId' "$2")"
  sheets_update "$1" "$__sheets_delete_filter_view__request" "$3" > /dev/null
}
