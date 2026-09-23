#!/usr/bin/env bats
# Covers lib/google/sheets/sort.sh: a range sorted by one spec or several,
# each a column index and an order, asc unless said, and an order that is
# neither refused before any request. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/sort.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__sort_range: one sortRange over the grid range, by one spec or several, asc unless said" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  google__sheets__sort_range 1OtM "'Roles'!A2:Y200" "$(@obj '.column' W)" "$OPTS"
  google__sheets__sort_range 1OtM "'Roles'!A2:Y200" "$(@arr "$(@obj '.column' W)" "$(@obj '.column' I '.order' DESC)")" "$OPTS"
  [ "$(body 2)" = '{"requests":[{"sortRange":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":0,"endColumnIndex":25},"sortSpecs":[{"dimensionIndex":22,"sortOrder":"ASCENDING"}]}}]}' ]
  [ "$(body 4)" = '{"requests":[{"sortRange":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":0,"endColumnIndex":25},"sortSpecs":[{"dimensionIndex":22,"sortOrder":"ASCENDING"},{"dimensionIndex":8,"sortOrder":"DESCENDING"}]}}]}' ]
}

@test "google__sheets__sort_range: an order that is neither asc nor desc is refused before any request" {
  http_mock_enqueue "$TABS"
  run google__sheets__sort_range 1OtM "'Roles'!A2:Y200" "$(@obj '.column' W '.order' sideways)" "$OPTS"
  assert_failure
  assert_output --partial "asc or desc, not 'sideways'"
  [ "$(http_mock_request_log | wc -l)" -eq 2 ]
}
