#!/usr/bin/env bats
# Covers lib/google/sheets/spreadsheet.sh and google__sheets__get: a create made
# under the options' parent through the Drive file client with its first
# tabs named in one batchUpdate, one with no tabs named, one refused for
# want of a parent, the read under the spreadsheet fields or the ones the
# options name, the rename as one batchUpdate request, and the delete that
# is absent because removal is the Drive file's trash. Every request goes
# to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/spreadsheet.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  SHEETS_URL="https://sheets.googleapis.com/v4/spreadsheets"
  FILES_URL="https://www.googleapis.com/drive/v3/files"
  TAB_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/tabs.fields")"
  SPREADSHEET_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/spreadsheet.fields")"
  MADE='{"id":"19wK","webViewLink":"https://docs.google.com/spreadsheets/d/19wK/edit?usp=drivesdk"}'
  ONE_TAB='{"sheets":[{"properties":{"sheetId":0,"title":"Sheet1","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__create: a Google type made under the options' parent, its first tabs named in one batchUpdate, printing id and URL" {
  http_mock_enqueue "$MADE"
  http_mock_enqueue "$ONE_TAB"
  http_mock_enqueue '{"replies":[{},{"addSheet":{"properties":{"sheetId":77,"title":"Calls"}}}]}'
  created="$(google__sheets__create "Pipeline Outreach (BIZ-18)" "$(@arr Leads Calls)" "$(@set "$OPTS" '.parent' 1M3D)")"
  [ "$(@compact "$created")" = '{"spreadsheetId":"19wK","spreadsheetUrl":"https://docs.google.com/spreadsheets/d/19wK/edit?usp=drivesdk"}' ]
  [ "$(requests_after_token | sed -n 1p)" = "POST $FILES_URL?fields=id,webViewLink&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"name":"Pipeline Outreach (BIZ-18)","mimeType":"application/vnd.google-apps.spreadsheet","parents":["1M3D"]}' ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $SHEETS_URL/19wK?fields=$TAB_FIELDS" ]
  [ "$(requests_after_token | sed -n 3p)" = "POST $SHEETS_URL/19wK:batchUpdate" ]
  [ "$(body 3)" = '{"requests":[{"updateSheetProperties":{"properties":{"sheetId":0,"title":"Leads"},"fields":"title"}},{"addSheet":{"properties":{"title":"Calls"}}}]}' ]
}

@test "google__sheets__create: no tabs named is the one create, and no parent is refused before any request" {
  http_mock_enqueue "$MADE"
  created="$(google__sheets__create "Scratch" "" "$(@set "$OPTS" '.parent' 1M3D)")"
  [ "$(@get "$created" '.spreadsheetId')" = 19wK ]
  [ "$(requests_after_token | wc -l)" -eq 1 ]
  run google__sheets__create "Scratch" "" "$OPTS"
  assert_failure
  assert_output --partial "needs the folder it belongs in"
  [ "$(requests_after_token | wc -l)" -eq 1 ]
}

@test "google__sheets__get: the spreadsheet under the spreadsheet fields, or the ones the options name" {
  http_mock_enqueue '{"spreadsheetId":"1OtM","properties":{"title":"Job Targets (BIZ-29)"}}'
  http_mock_enqueue '{"properties":{"title":"Job Targets (BIZ-29)"}}'
  whole="$(google__sheets__get 1OtM "$OPTS")"
  [ "$(@get "$whole" '.properties.title')" = "Job Targets (BIZ-29)" ]
  google__sheets__get 1OtM "$(@set "$OPTS" '.fields' 'properties.title')" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "GET $SHEETS_URL/1OtM?fields=$SPREADSHEET_FIELDS" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $SHEETS_URL/1OtM?fields=properties.title" ]
}

@test "google__sheets__rename: one updateSpreadsheetProperties request naming the title" {
  http_mock_enqueue '{"replies":[{}]}'
  google__sheets__rename 1OtM "Job Targets (BIZ-29), 2026 Q4" "$OPTS"
  [ "$(requests_after_token)" = "POST $SHEETS_URL/1OtM:batchUpdate" ]
  [ "$(body 1)" = '{"requests":[{"updateSpreadsheetProperties":{"properties":{"title":"Job Targets (BIZ-29), 2026 Q4"},"fields":"title"}}]}' ]
}

@test "sheets_delete: absent, since removal is the Drive file's trash" {
  run ! command -v sheets_delete
}
