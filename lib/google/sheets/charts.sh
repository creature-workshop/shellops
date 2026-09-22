#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/spec.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets charts: a derived view of a range, embedded in a tab. A chart's
spec is the API's own, read from a file through sheets_spec_file and
passed through; the client adds the cell the chart is anchored on, the
one an A1 address names. Listed, added, given a new spec, and deleted;
a deleted chart comes back through the spreadsheet's version history,
which is what lets an agent delete one.
FRAGMENT

__google__sheets__charts__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'FUN'
Prints the charts of tab $2, its sheetId, in spreadsheet $1 as the
account in options $3.
FUN
__google__sheets__charts__of() {
  __google__sheets__charts__of__fields="$(google_fields "$__google__sheets__charts__DIR/charts.fields")"
  __google__sheets__charts__of__opts="$(@set "$3" '.fields' "$__google__sheets__charts__of__fields")"
  __google__sheets__charts__of__spreadsheet="$(sheets_get "$1" "$__google__sheets__charts__of__opts")" || return 1
  @jq "$__google__sheets__charts__DIR/charts.jq" "$__google__sheets__charts__of__spreadsheet" -c --argjson sheet_id "$2"
}

: <<'PUB_FUN'
Prints the charts embedded in the tab titled $2 of spreadsheet $1 as the
account in options $3: each {chartId, title, anchor}, the anchor the row
and column the chart sits on, counted from 0.

    sheets_list_charts 1OtM Dashboard "$opts"  ->  [{"chartId":1928374650,"title":"Applications per week","anchor":{"rowIndex":1,"columnIndex":1}}]
PUB_FUN
sheets_list_charts() {
  __google__sheets__list_charts__id="$(sheets_tab_id "$1" "$2" "$3")" || return 1
  __google__sheets__charts__of "$1" "$__google__sheets__list_charts__id" "$3"
}

: <<'PUB_FUN'
Embeds a chart with the spec in file $2 in spreadsheet $1, anchored on
the cell A1 address $3 names, as the account in options $4, and prints
its id.

    sheets_add_chart 1OtM per-week.json "'Dashboard'!B2" "$opts"  ->  1928374650
PUB_FUN
sheets_add_chart() {
  __google__sheets__add_chart__spec="$(sheets_spec_file "$2")" || return 1
  __google__sheets__add_chart__anchor="$(sheets_anchor_cell "$1" "$3" "$4")" || return 1
  __google__sheets__add_chart__request="$(@obj \
    '.addChart.chart.spec' "$__google__sheets__add_chart__spec" \
    '.addChart.chart.position.overlayPosition.anchorCell' "$__google__sheets__add_chart__anchor"
  )"
  __google__sheets__add_chart__reply="$(sheets_update "$1" "$__google__sheets__add_chart__request" "$4")" || return 1
  @get "$__google__sheets__add_chart__reply" '.addChart.chart.chartId'
}

: <<'PUB_FUN'
Gives chart $2 of spreadsheet $1 the spec in file $3 as the account in
options $4, keeping where it sits. Prints nothing.

    sheets_update_chart 1OtM 1928374650 per-week.json "$opts"
PUB_FUN
sheets_update_chart() {
  __google__sheets__update_chart__spec="$(sheets_spec_file "$3")" || return 1
  __google__sheets__update_chart__request="$(@obj \
    '.updateChartSpec.chartId' "$2" \
    '.updateChartSpec.spec' "$__google__sheets__update_chart__spec"
  )"
  sheets_update "$1" "$__google__sheets__update_chart__request" "$4" > /dev/null
}

: <<'PUB_FUN'
Deletes chart $2 from spreadsheet $1 as the account in options $3, the
chart only and never the cells it reads. Prints nothing.

    sheets_delete_chart 1OtM 1928374650 "$opts"
PUB_FUN
sheets_delete_chart() {
  __google__sheets__delete_chart__request="$(@obj '.deleteEmbeddedObject.objectId' "$2")"
  sheets_update "$1" "$__google__sheets__delete_chart__request" "$3" > /dev/null
}
