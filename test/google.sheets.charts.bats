#!/usr/bin/env bats
# Covers lib/google/sheets/charts.sh and google__sheets__spec_file: a tab's charts
# listed with title and anchor, a chart added with the spec from a file
# anchored on a cell, a chart given a new spec and deleted, and a spec file
# that is missing or not an object refused. Every request goes to the http
# mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/charts.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  SHEETS_URL="https://sheets.googleapis.com/v4/spreadsheets"
  FIXTURES="$SHELLOPS_DIR/lib/google/sheets/fixtures"
  SPEC="$(jq -c . "$FIXTURES/chart.json")"
  CHART_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/charts.fields")"
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Dashboard","index":0,"gridProperties":{"rowCount":100,"columnCount":26}}}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__list_charts: the tab's charts with title and anchor, none for a tab without" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"sheets":[{"properties":{"sheetId":7,"title":"Dashboard"},"charts":[{"chartId":1928374650,"spec":{"title":"Applications per week"},"position":{"overlayPosition":{"anchorCell":{"sheetId":7,"rowIndex":1,"columnIndex":1}}}}]},{"properties":{"sheetId":9,"title":"Roles"}}]}'
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"sheets":[{"properties":{"sheetId":7,"title":"Dashboard"}}]}'
  [ "$(google__sheets__list_charts 1OtM Dashboard "$OPTS")" = '[{"chartId":1928374650,"title":"Applications per week","anchor":{"rowIndex":1,"columnIndex":1}}]' ]
  [ "$(google__sheets__list_charts 1OtM Dashboard "$OPTS")" = "[]" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $SHEETS_URL/1OtM?fields=$CHART_FIELDS" ]
}

@test "google__sheets__add_chart: one addChart with the file's spec anchored on the cell, printing the id" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{"addChart":{"chart":{"chartId":1928374650}}}]}'
  [ "$(google__sheets__add_chart 1OtM "$FIXTURES/chart.json" "'Dashboard'!B2" "$OPTS")" = 1928374650 ]
  [ "$(body 2)" = "{\"requests\":[{\"addChart\":{\"chart\":{\"spec\":$SPEC,\"position\":{\"overlayPosition\":{\"anchorCell\":{\"sheetId\":7,\"rowIndex\":1,\"columnIndex\":1}}}}}}]}" ]
}

@test "google__sheets__update_chart and google__sheets__delete_chart: the new spec by id, and the delete by id, printing nothing" {
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue '{"replies":[{}]}'
  [ "$(google__sheets__update_chart 1OtM 1928374650 "$FIXTURES/chart.json" "$OPTS")" = "" ]
  [ "$(google__sheets__delete_chart 1OtM 1928374650 "$OPTS")" = "" ]
  [ "$(body 1)" = "{\"requests\":[{\"updateChartSpec\":{\"chartId\":1928374650,\"spec\":$SPEC}}]}" ]
  [ "$(body 2)" = '{"requests":[{"deleteEmbeddedObject":{"objectId":1928374650}}]}' ]
}

@test "google__sheets__spec_file: a missing file, or one holding anything but an object, is refused before any request" {
  printf '[1,2]\n' > "$BATS_TEST_TMPDIR/list.json"
  run google__sheets__add_chart 1OtM "$BATS_TEST_TMPDIR/none.json" "'Dashboard'!B2" "$OPTS"
  assert_failure
  assert_output --partial "no spec file at"
  run google__sheets__add_chart 1OtM "$BATS_TEST_TMPDIR/list.json" "'Dashboard'!B2" "$OPTS"
  assert_failure
  assert_output --partial "is not a spec"
  [ "$(http_mock_request_log | wc -l)" -eq 0 ]
}
