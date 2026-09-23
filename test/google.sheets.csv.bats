#!/usr/bin/env bats
# Covers lib/google/sheets/csv.sh: the requests a put makes (the tab found
# or added, cleared, written from the file), the requests a get makes (the
# tab read as the sheet shows it, written padded), and the size each
# prints. The file itself is lib/csv's, covered in its own suite. Every
# request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/csv.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  FIXTURES="$SHELLOPS_DIR/lib/csv/fixtures"
  ROWS="$(@compact "$(cat "$FIXTURES/awkward.rows.json")")"
  TAB_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/tabs.fields")"
  SHEET_URL="https://sheets.googleapis.com/v4/spreadsheets/1OtM"
  WITH_ROLES='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
  WITHOUT_ROLES='{"sheets":[{"properties":{"sheetId":0,"title":"Sheet1","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__put_csv: a tab that exists is cleared and written from the file under USER_ENTERED, and the size is printed" {
  http_mock_enqueue "$WITH_ROLES"
  http_mock_enqueue '{"clearedRange":"Roles!A1:Z1000"}'
  http_mock_enqueue '{"updatedRange":"Roles!A1:G4","updatedRows":4,"updatedColumns":7,"updatedCells":28}'
  run google__sheets__put_csv 1OtM Roles "$FIXTURES/awkward.csv" "$OPTS"
  assert_success
  assert_output "4 rows, 7 columns"
  [ "$(requests_after_token | sed -n 1p)" = "GET $SHEET_URL?fields=$TAB_FIELDS" ]
  [ "$(requests_after_token | sed -n 2p)" = "POST $SHEET_URL/values/'Roles':clear" ]
  [ "$(requests_after_token | sed -n 3p)" = "PUT $SHEET_URL/values/'Roles'?valueInputOption=USER_ENTERED" ]
  [ "$(body 3)" = "{\"values\":$ROWS}" ]
}

@test "google__sheets__put_csv: a tab that is missing is added first, then cleared and written" {
  http_mock_enqueue "$WITHOUT_ROLES"
  http_mock_enqueue '{"replies":[{"addSheet":{"properties":{"sheetId":7,"title":"Roles","index":1}}}]}'
  http_mock_enqueue '{"clearedRange":"Roles!A1:Z1000"}'
  http_mock_enqueue '{"updatedRows":4,"updatedColumns":7}'
  run google__sheets__put_csv 1OtM Roles "$FIXTURES/awkward.csv" "$OPTS"
  assert_success
  [ "$(requests_after_token | sed -n 2p)" = "POST $SHEET_URL:batchUpdate" ]
  [ "$(body 2)" = '{"requests":[{"addSheet":{"properties":{"title":"Roles"}}}]}' ]
  [ "$(requests_after_token | sed -n 3p)" = "POST $SHEET_URL/values/'Roles':clear" ]
  [ "$(requests_after_token | sed -n 4p)" = "PUT $SHEET_URL/values/'Roles'?valueInputOption=USER_ENTERED" ]
}

@test "google__sheets__put_csv: a write Google refuses fails the verb and prints no size" {
  http_mock_enqueue "$WITH_ROLES"
  http_mock_enqueue '{"clearedRange":"Roles!A1:Z1000"}'
  http_mock_enqueue_error 400 '{"error":{"code":400,"message":"Invalid values","status":"INVALID_ARGUMENT"}}'
  run google__sheets__put_csv 1OtM Roles "$FIXTURES/awkward.csv" "$OPTS"
  assert_failure
  refute_output --partial "rows,"
}

@test "google__sheets__put_csv: a file with an open quote is refused before any request goes out" {
  run google__sheets__put_csv 1OtM Roles "$FIXTURES/unterminated.csv" "$OPTS"
  assert_failure
  [ "$(requests_after_token)" = "" ]
}

@test "google__sheets__get_csv: reads the tab as the sheet shows it, writes the file padded to the table's width, and prints the size" {
  http_mock_enqueue '{"range":"Roles!A1:Z1000","values":[["Company","Role","Fit"],["Acme","Staff engineer, platform","TRUE"],["Globex"]]}'
  run google__sheets__get_csv 1OtM Roles "$BATS_TEST_TMPDIR/roles.csv" "$OPTS"
  assert_success
  assert_output "3 rows, 3 columns"
  [ "$(cat "$BATS_TEST_TMPDIR/roles.csv")" = "$(printf 'Company,Role,Fit\nAcme,"Staff engineer, platform",TRUE\nGlobex,,')" ]
  [ "$(requests_after_token)" = "GET $SHEET_URL/values/'Roles'?valueRenderOption=FORMATTED_VALUE&dateTimeRenderOption=FORMATTED_STRING" ]
}
