#!/usr/bin/env bats
# shellcheck disable=SC2034  # the retry knobs are read by the library under test
# Covers lib/google/sheets/api.sh: how tabs are listed and found by title,
# the one batchUpdate request each verb sends, and ensure_tab's two paths.
# Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  GOOGLE_API_BACKOFF_BASE_SECS=0
  GOOGLE_API_JITTER_MAX_SECS=0
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  TABS='{"sheets":[{"properties":{"sheetId":0,"title":"Targets","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}},{"properties":{"sheetId":77,"title":"Over cap","index":1,"hidden":true,"gridProperties":{"rowCount":50,"columnCount":8}}}]}'
  TAB_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/tabs.fields")"
  LIST_URL="GET https://sheets.googleapis.com/v4/spreadsheets/1OtM?fields=$TAB_FIELDS"
  BATCH_URL="POST https://sheets.googleapis.com/v4/spreadsheets/1OtM:batchUpdate"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__list_tabs: one flat row per tab, hidden false when Google leaves it unmarked" {
  http_mock_enqueue "$TABS"
  run google__sheets__list_tabs 1OtM "$OPTS"
  assert_success
  [ "$(@len "$output")" -eq 2 ]
  [ "$(@get "$output" '.[0]')" = "$(@obj '.sheetId' 0 '.title' 'Targets' '.index' 0 '.hidden' false '.rowCount' 1000 '.columnCount' 26 '.frozenRows' 0 '.frozenColumns' 0)" ]
  [ "$(@get "$output" '.[1].hidden')" = "true" ]
  [ "$(requests_after_token)" = "$LIST_URL" ]
}

@test "google__sheets__get_tab and google__sheets__tab_id: the row or the id for a title, and an unknown title is an error naming it" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$TABS"
  tab="$(google__sheets__get_tab 1OtM "Over cap" "$OPTS")"
  [ "$(@get "$tab" '.rowCount')" = "50" ]
  [ "$(google__sheets__tab_id 1OtM "Over cap" "$OPTS")" = "77" ]
  run google__sheets__tab_id 1OtM "Nope" "$OPTS"
  assert_failure
  assert_output --partial "no tab titled 'Nope' in spreadsheet 1OtM"
}

@test "google__sheets__batch_update: posts the requests to :batchUpdate and prints the replies" {
  http_mock_enqueue '{"spreadsheetId":"1OtM","replies":[{},{"addSheet":{"properties":{"sheetId":9}}}]}'
  delete_request="$(@obj '.deleteSheet.sheetId' 77)"
  add_request="$(@obj '.addSheet.properties.title' 'New')"
  requests="$(@arr "$delete_request" "$add_request")"
  run google__sheets__batch_update 1OtM "$requests" "$OPTS"
  assert_success
  [ "$(@get "$output" '.[1].addSheet.properties.sheetId')" = "9" ]
  [ "$(requests_after_token)" = "$BATCH_URL" ]
  [ "$(body 1)" = '{"requests":[{"deleteSheet":{"sheetId":77}},{"addSheet":{"properties":{"title":"New"}}}]}' ]
}

@test "google__sheets__add_tab: one addSheet request, printing the new tab's properties" {
  http_mock_enqueue '{"replies":[{"addSheet":{"properties":{"sheetId":1834721,"title":"Over cap","index":2}}}]}'
  run google__sheets__add_tab 1OtM "Over cap" "$OPTS"
  assert_success
  [ "$(@get "$output" '.sheetId')" = "1834721" ]
  [ "$(body 1)" = '{"requests":[{"addSheet":{"properties":{"title":"Over cap"}}}]}' ]
}

@test "google__sheets__ensure_tab: prints the id of a tab that exists, adds one that does not" {
  http_mock_enqueue "$TABS"
  [ "$(google__sheets__ensure_tab 1OtM "Over cap" "$OPTS")" = "77" ]
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{"addSheet":{"properties":{"sheetId":5,"title":"Fresh","index":2}}}]}'
  [ "$(google__sheets__ensure_tab 1OtM "Fresh" "$OPTS")" = "5" ]
  [ "$(requests_after_token | wc -l)" -eq 3 ]
  [ "$(body 3)" = '{"requests":[{"addSheet":{"properties":{"title":"Fresh"}}}]}' ]
}

@test "google__sheets__rename_tab, google__sheets__move_tab, google__sheets__hide_tab, google__sheets__show_tab: one updateSheetProperties each, with its fields mask" {
  for _ in 1 2 3 4; do
    http_mock_enqueue "$TABS"
    http_mock_enqueue '{"replies":[{}]}'
  done
  google__sheets__rename_tab 1OtM "Over cap" "Overflow" "$OPTS"
  google__sheets__move_tab 1OtM "Over cap" 0 "$OPTS"
  google__sheets__hide_tab 1OtM "Targets" "$OPTS"
  google__sheets__show_tab 1OtM "Over cap" "$OPTS"
  [ "$(body 2)" = '{"requests":[{"updateSheetProperties":{"properties":{"title":"Overflow","sheetId":77},"fields":"title"}}]}' ]
  [ "$(body 4)" = '{"requests":[{"updateSheetProperties":{"properties":{"index":0,"sheetId":77},"fields":"index"}}]}' ]
  [ "$(body 6)" = '{"requests":[{"updateSheetProperties":{"properties":{"hidden":true,"sheetId":0},"fields":"hidden"}}]}' ]
  [ "$(body 8)" = '{"requests":[{"updateSheetProperties":{"properties":{"hidden":false,"sheetId":77},"fields":"hidden"}}]}' ]
  [ "$(requests_after_token | sed -n 2p)" = "$BATCH_URL" ]
}

@test "google__sheets__duplicate_tab: copies the source right after itself under the new name" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{"duplicateSheet":{"properties":{"sheetId":905113,"title":"Targets (backup)","index":1}}}]}'
  run google__sheets__duplicate_tab 1OtM "Targets" "Targets (backup)" "$OPTS"
  assert_success
  [ "$(@get "$output" '.sheetId')" = "905113" ]
  [ "$(body 2)" = '{"requests":[{"duplicateSheet":{"sourceSheetId":0,"insertSheetIndex":1,"newSheetName":"Targets (backup)"}}]}' ]
}

@test "google__sheets__delete_tab: one deleteSheet request for the title's id; an unknown title never sends one" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  google__sheets__delete_tab 1OtM "Over cap" "$OPTS"
  [ "$(body 2)" = '{"requests":[{"deleteSheet":{"sheetId":77}}]}' ]
  http_mock_enqueue "$TABS"
  run google__sheets__delete_tab 1OtM "Nope" "$OPTS"
  assert_failure
  [ "$(requests_after_token | wc -l)" -eq 3 ]
}
