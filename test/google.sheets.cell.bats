#!/usr/bin/env bats
# Covers lib/google/sheets/cell.sh: a cell read as the first cell of the
# range read, typed, nothing for an empty one, and a formula as itself when
# the options ask; a cell written as one row of one cell, as text under RAW;
# and a cell cleared. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/cell.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  VALUES_URL="https://sheets.googleapis.com/v4/spreadsheets/1OtM/values"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__get_cell: the first cell of the range read, typed, nothing for an empty cell, and a formula as itself when asked" {
  http_mock_enqueue '{"range":"Roles!W3","values":[["Applied"]]}'
  http_mock_enqueue '{"range":"Roles!R3","values":[[true]]}'
  http_mock_enqueue '{"range":"Roles!I3","values":[[185000]]}'
  http_mock_enqueue '{"range":"Roles!Z9"}'
  http_mock_enqueue '{"range":"Roles!S3","values":[["=COUNTIF(R:R, TRUE)"]]}'
  [ "$(google__sheets__get_cell 1OtM "'Roles'!W3" "$OPTS")" = "Applied" ]
  [ "$(google__sheets__get_cell 1OtM "'Roles'!R3" "$OPTS")" = true ]
  [ "$(google__sheets__get_cell 1OtM "'Roles'!I3" "$OPTS")" = 185000 ]
  [ "$(google__sheets__get_cell 1OtM "'Roles'!Z9" "$OPTS")" = "" ]
  [ "$(google__sheets__get_cell 1OtM "'Roles'!S3" "$(@set "$OPTS" '.valueRenderOption' FORMULA)")" = "=COUNTIF(R:R, TRUE)" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $VALUES_URL/'Roles'!W3?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 5p)" = "GET $VALUES_URL/'Roles'!S3?valueRenderOption=FORMULA" ]
}

@test "google__sheets__put_cell: one row of one cell as the person typing it, or as text under RAW, printing nothing" {
  http_mock_enqueue '{"updatedRange":"Roles!W3","updatedCells":1}'
  http_mock_enqueue '{"updatedRange":"Roles!A7","updatedCells":1}'
  [ "$(google__sheets__put_cell 1OtM "'Roles'!W3" Applied "$OPTS")" = "" ]
  google__sheets__put_cell 1OtM "'Roles'!A7" 007 "$(@set "$OPTS" '.valueInputOption' RAW)"
  [ "$(requests_after_token | sed -n 1p)" = "PUT $VALUES_URL/'Roles'!W3?valueInputOption=USER_ENTERED" ]
  [ "$(body 1)" = '{"values":[["Applied"]]}' ]
  [ "$(requests_after_token | sed -n 2p)" = "PUT $VALUES_URL/'Roles'!A7?valueInputOption=RAW" ]
  [ "$(body 2)" = '{"values":[["007"]]}' ]
}

@test "google__sheets__clear_cell: the range clear of one cell, printing nothing" {
  http_mock_enqueue '{"clearedRange":"Roles!W3"}'
  [ "$(google__sheets__clear_cell 1OtM "'Roles'!W3" "$OPTS")" = "" ]
  [ "$(requests_after_token)" = "POST $VALUES_URL/'Roles'!W3:clear" ]
}
