#!/usr/bin/env bats
# Covers lib/google/sheets/protected.sh: the listing flattened to one row
# per protected range with its tab, a protection set as one batchUpdate
# request over the grid range, warning only or restricted, and a
# protection lifted by id. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/protected.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  SHEETS_URL="https://sheets.googleapis.com/v4/spreadsheets"
  PROTECTED_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/protected.fields")"
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
  HEADER='{"sheetId":7,"startRowIndex":0,"endRowIndex":1}'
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

@test "google__sheets__list_protected_ranges: one row per protected range across the tabs, with the tab it sits on" {
  http_mock_enqueue "{\"sheets\":[{\"properties\":{\"sheetId\":7,\"title\":\"Roles\"},\"protectedRanges\":[{\"protectedRangeId\":1926,\"description\":\"Header\",\"warningOnly\":true,\"range\":$HEADER}]},{\"properties\":{\"sheetId\":9,\"title\":\"Notes\"}}]}"
  listed="$(google__sheets__list_protected_ranges 1OtM "$OPTS")"
  [ "$listed" = "[{\"protectedRangeId\":1926,\"tab\":\"Roles\",\"description\":\"Header\",\"warningOnly\":true,\"range\":$HEADER}]" ]
  [ "$(requests_after_token)" = "GET $SHEETS_URL/1OtM?fields=$PROTECTED_FIELDS" ]
}

@test "google__sheets__protect_range: one addProtectedRange over the grid range, restricted unless the options say warning only, printing the protection made" {
  lookup_then_reply "{\"replies\":[{\"addProtectedRange\":{\"protectedRange\":{\"protectedRangeId\":1926,\"range\":$HEADER,\"description\":\"Header\"}}}]}"
  lookup_then_reply "{\"replies\":[{\"addProtectedRange\":{\"protectedRange\":{\"protectedRangeId\":1927,\"range\":$HEADER,\"description\":\"Header\",\"warningOnly\":true}}}]}"
  made="$(google__sheets__protect_range 1OtM "'Roles'!1:1" Header "$OPTS")"
  [ "$(@get "$made" '.protectedRangeId')" = 1926 ]
  warned="$(google__sheets__protect_range 1OtM "'Roles'!1:1" Header "$(@set "$OPTS" '.warning_only' true)")"
  [ "$(@get "$warned" '.warningOnly')" = true ]
  [ "$(body 2)" = "{\"requests\":[{\"addProtectedRange\":{\"protectedRange\":{\"range\":$HEADER,\"description\":\"Header\",\"warningOnly\":false}}}]}" ]
  [ "$(body 4)" = "{\"requests\":[{\"addProtectedRange\":{\"protectedRange\":{\"range\":$HEADER,\"description\":\"Header\",\"warningOnly\":true}}}]}" ]
}

@test "google__sheets__unprotect_range: one deleteProtectedRange by id, printing nothing" {
  http_mock_enqueue '{"replies":[{}]}'
  [ "$(google__sheets__unprotect_range 1OtM 1926 "$OPTS")" = "" ]
  [ "$(body 1)" = '{"requests":[{"deleteProtectedRange":{"protectedRangeId":1926}}]}' ]
}
