#!/usr/bin/env bats
# Covers cli/google: each verb's arguments turned into the one client call
# it makes, the requests that call puts on the wire, what each prints, and
# the refusals for a missing or extra argument. Every request goes to the
# http mock.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/cli/google"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  CSV="$SHELLOPS_DIR/lib/csv/fixtures/awkward.csv"
  DRIVE_URL="https://www.googleapis.com/drive/v3"
  UPLOAD_URL="https://www.googleapis.com/upload/drive/v3"
  SHEET_URL="https://sheets.googleapis.com/v4/spreadsheets/1OtM"
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "drive push: a multipart create into the folder, named and converted as asked, printing the file" {
  http_mock_enqueue '{"id":"1OtM","name":"Job Targets","mimeType":"application/vnd.google-apps.spreadsheet","webViewLink":"https://docs.google.com/spreadsheets/d/1OtM"}'
  run main drive push "$CSV" --into 1Folder --as "Job Targets" --convert sheet
  assert_success
  [ "$(@get "$output" '.id')" = "1OtM" ]
  [ "$(@get "$output" '.webViewLink')" = "https://docs.google.com/spreadsheets/d/1OtM" ]
  [ "$(requests_after_token)" = "POST $UPLOAD_URL/files?uploadType=multipart&fields=id,name,mimeType,modifiedTime,webViewLink&supportsAllDrives=true" ]
  grep -q '"name":"Job Targets"' "$(http_mock_last_upload)"
  grep -q '"mimeType":"application/vnd.google-apps.spreadsheet"' "$(http_mock_last_upload)"
  grep -q '"parents":\["1Folder"\]' "$(http_mock_last_upload)"
}

@test "drive push: refuses a missing folder, an unknown conversion, and a stray argument before any request" {
  run main drive push "$CSV"
  assert_failure
  assert_output --partial "needs a --into <folderId>"
  run main drive push "$CSV" --into 1Folder --convert pdf
  assert_failure
  assert_output --partial "Unknown conversion: pdf"
  run main drive push "$CSV" extra --into 1Folder
  assert_failure
  assert_output --partial "Unexpected argument: extra"
  [ "$(requests_after_token)" = "" ]
}

@test "drive replace: a media PATCH of the file's bytes, printing the file" {
  http_mock_enqueue '{"id":"1OtM","modifiedTime":"2026-09-10T00:00:00.000Z","webViewLink":"https://docs.google.com/spreadsheets/d/1OtM"}'
  run main drive replace 1OtM "$CSV"
  assert_success
  [ "$(@get "$output" '.id')" = "1OtM" ]
  [ "$(requests_after_token)" = "PATCH $UPLOAD_URL/files/1OtM?uploadType=media&fields=id,name,mimeType,modifiedTime,webViewLink&supportsAllDrives=true" ]
  cmp "$(http_mock_last_upload)" "$CSV"
}

@test "drive comments: the file's threads, resolved marked" {
  http_mock_enqueue '{"comments":[{"id":"AAAB","content":"Split the comp column","replies":[]}]}'
  run main drive comments 1OtM
  assert_success
  [ "$(@compact "$output")" = '[{"id":"AAAB","content":"Split the comp column","replies":[],"resolved":false}]' ]
  [ "$(requests_after_token | cut -d'?' -f1)" = "GET $DRIVE_URL/files/1OtM/comments" ]
}

@test "drive reply: a reply behind the attribution, or a resolving one when asked" {
  http_mock_enqueue '{"id":"AAAE","content":"From the bizdev session: Noted."}'
  http_mock_enqueue '{"id":"AAAF","action":"resolve"}'
  run main drive reply 1OtM AAAB "Noted." --from "From the bizdev session:"
  assert_success
  [ "$(@get "$output" '.id')" = "AAAE" ]
  main drive reply 1OtM AAAB "Split in v2." --resolve > /dev/null
  [ "$(requests_after_token | sed -n 1p | cut -d'?' -f1)" = "POST $DRIVE_URL/files/1OtM/comments/AAAB/replies" ]
  [ "$(body 1)" = '{"content":"From the bizdev session: Noted."}' ]
  [ "$(body 2)" = '{"action":"resolve","content":"Split in v2."}' ]
}

@test "sheets put: the tab found, cleared and written from the file, printing the size" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"clearedRange":"Roles!A1:Z1000"}'
  http_mock_enqueue '{"updatedRows":4,"updatedColumns":7}'
  run main sheets put 1OtM Roles "$CSV"
  assert_success
  assert_output "4 rows, 7 columns"
  [ "$(requests_after_token | sed -n 2p)" = "POST $SHEET_URL/values/'Roles':clear" ]
  [ "$(requests_after_token | sed -n 3p)" = "PUT $SHEET_URL/values/'Roles'?valueInputOption=USER_ENTERED" ]
}

@test "sheets get: the tab as CSV on stdout, its size on stderr" {
  http_mock_enqueue '{"values":[["Company","Role"],["Acme","Staff engineer, platform"]]}'
  run --separate-stderr main sheets get 1OtM Roles
  assert_success
  [ "$output" = "$(printf 'Company,Role\nAcme,"Staff engineer, platform"')" ]
  [ "$stderr" = "2 rows, 2 columns" ]
  [ "$(requests_after_token)" = "GET $SHEET_URL/values/'Roles'?valueRenderOption=FORMATTED_VALUE&dateTimeRenderOption=FORMATTED_STRING" ]
}

@test "google: --help prints the usage, an unknown verb and a missing argument refuse with it" {
  run main --help
  assert_success
  assert_output --partial "Usage: ops google"
  run main drive delete 1OtM
  assert_failure
  assert_output --partial "Unknown verb: drive delete"
  run main sheets get 1OtM
  assert_failure
  assert_output --partial "sheets get needs a tab"
  run main drive comments 1OtM extra
  assert_failure
  assert_output --partial "drive comments does not take: extra"
}
