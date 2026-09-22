#!/usr/bin/env bats
# Covers lib/google/sheets/pivots.sh: a pivot table written into the cell
# an A1 address names under the pivotTable mask, and cleared the same way
# with an empty cell. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/pivots.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  FIXTURES="$SHELLOPS_DIR/lib/google/sheets/fixtures"
  SPEC="$(jq -c . "$FIXTURES/pivot.json")"
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Dashboard","index":0,"gridProperties":{"rowCount":100,"columnCount":26}}}]}'
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__set_pivot and google__sheets__clear_pivot: the spec into the cell under the pivotTable mask, and an empty cell to clear it" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  [ "$(google__sheets__set_pivot 1OtM "'Dashboard'!F2" "$FIXTURES/pivot.json" "$OPTS")" = "" ]
  [ "$(google__sheets__clear_pivot 1OtM "'Dashboard'!F2" "$OPTS")" = "" ]
  [ "$(body 2)" = "{\"requests\":[{\"updateCells\":{\"rows\":[{\"values\":[{\"pivotTable\":$SPEC}]}],\"fields\":\"pivotTable\",\"start\":{\"sheetId\":7,\"rowIndex\":1,\"columnIndex\":5}}}]}" ]
  [ "$(body 4)" = '{"requests":[{"updateCells":{"rows":[{"values":[{}]}],"fields":"pivotTable","start":{"sheetId":7,"rowIndex":1,"columnIndex":5}}}]}' ]
}
