#!/usr/bin/env bats
# Covers lib/google/sheets/named.sh: the listing from spreadsheets.get, a
# name resolved to its id or refused, and the add, update and delete each
# as one batchUpdate request over the grid range the A1 range names. Every
# request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/named.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  SHEETS_URL="https://sheets.googleapis.com/v4/spreadsheets"
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
  GRID='{"sheetId":7,"startRowIndex":1,"endRowIndex":72,"startColumnIndex":0,"endColumnIndex":25}'
  NAMED="{\"namedRanges\":[{\"namedRangeId\":\"n1a2\",\"name\":\"Targets\",\"range\":$GRID}]}"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

# Queues the tab listing a verb reads, then the reply $1 its request gets.
lookup_then_reply() {
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$1"
}

@test "google__sheets__list_named_ranges and google__sheets__named_range_id: the named ranges from spreadsheets.get, and a name resolved to its id or refused" {
  http_mock_enqueue "$NAMED"
  http_mock_enqueue "$NAMED"
  http_mock_enqueue "$NAMED"
  listed="$(google__sheets__list_named_ranges 1OtM "$OPTS")"
  [ "$(@pluck "$listed" '.name')" = '["Targets"]' ]
  [ "$(google__sheets__named_range_id 1OtM Targets "$OPTS")" = "n1a2" ]
  run google__sheets__named_range_id 1OtM Leads "$OPTS"
  assert_failure
  assert_output --partial "no named range called 'Leads'"
  [ "$(requests_after_token | sed -n 1p)" = "GET $SHEETS_URL/1OtM?fields=namedRanges" ]
}

@test "google__sheets__add_named_range: one addNamedRange over the grid range, printing the named range made" {
  lookup_then_reply "{\"replies\":[{\"addNamedRange\":{\"namedRange\":{\"namedRangeId\":\"n1a2\",\"name\":\"Targets\",\"range\":$GRID}}}]}"
  added="$(google__sheets__add_named_range 1OtM Targets "'Roles'!A2:Y72" "$OPTS")"
  [ "$(@get "$added" '.namedRangeId')" = "n1a2" ]
  [ "$(requests_after_token | sed -n 2p)" = "POST $SHEETS_URL/1OtM:batchUpdate" ]
  [ "$(body 2)" = "{\"requests\":[{\"addNamedRange\":{\"namedRange\":{\"name\":\"Targets\",\"range\":$GRID}}}]}" ]
}

@test "google__sheets__update_named_range and google__sheets__delete_named_range: the name and range under a fields mask, and the delete by id" {
  lookup_then_reply '{"replies":[{}]}'
  http_mock_enqueue '{"replies":[{}]}'
  google__sheets__update_named_range 1OtM n1a2 Targets "'Roles'!A2:Y72" "$OPTS"
  google__sheets__delete_named_range 1OtM 1234 "$OPTS"
  [ "$(body 2)" = "{\"requests\":[{\"updateNamedRange\":{\"namedRange\":{\"namedRangeId\":\"n1a2\",\"name\":\"Targets\",\"range\":$GRID},\"fields\":\"name,range\"}}]}" ]
  [ "$(body 3)" = '{"requests":[{"deleteNamedRange":{"namedRangeId":"1234"}}]}' ]
}
