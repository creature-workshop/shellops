#!/usr/bin/env bats
# Covers lib/google/sheets/ranges.sh: the A1 builder's quoting, the request
# each range verb puts on the wire with the range encoded into its path,
# the render and input options with their defaults, the rows a read
# answers, and the batch calls over several ranges. Every request goes to
# the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/ranges.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  VALUES_URL="https://sheets.googleapis.com/v4/spreadsheets/1OtM/values"
  ROWS='[["Company","Role"],["Acme","Staff engineer"]]'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__a1: quotes the title, doubles an apostrophe in it, and names the whole tab without cells" {
  [ "$(google__sheets__a1 "Over cap" A1:Y)" = "'Over cap'!A1:Y" ]
  [ "$(google__sheets__a1 Roles Q2:R3)" = "'Roles'!Q2:R3" ]
  [ "$(google__sheets__a1 "Q3 '26" A1)" = "'Q3 ''26'!A1" ]
  [ "$(google__sheets__a1 Roles "")" = "'Roles'" ]
}

@test "google__sheets__anchor_cell: the cell a range starts on as a GridCoordinate, 0 for an open side" {
  http_mock_enqueue '{"sheets":[{"properties":{"sheetId":7,"title":"Dashboard","index":0,"gridProperties":{"rowCount":100,"columnCount":26}}}]}'
  http_mock_enqueue '{"sheets":[{"properties":{"sheetId":7,"title":"Dashboard","index":0,"gridProperties":{"rowCount":100,"columnCount":26}}}]}'
  [ "$(google__sheets__anchor_cell 1OtM "'Dashboard'!B2" "$OPTS")" = '{"sheetId":7,"rowIndex":1,"columnIndex":1}' ]
  [ "$(google__sheets__anchor_cell 1OtM "'Dashboard'!C:C" "$OPTS")" = '{"sheetId":7,"rowIndex":0,"columnIndex":2}' ]
}

@test "google__sheets__get_range: the rows a read answers, typed unless the options say otherwise, and none for an empty range" {
  http_mock_enqueue '{"range":"Roles!Q2:R3","majorDimension":"ROWS","values":[[true,false],[true,12]]}'
  http_mock_enqueue '{"range":"Roles!Z9","majorDimension":"ROWS"}'
  http_mock_enqueue '{"values":[["9/9/2026"]]}'
  run google__sheets__get_range 1OtM "'Roles'!Q2:R3" "$OPTS"
  assert_success
  [ "$(@compact "$output")" = '[[true,false],[true,12]]' ]
  empty="$(google__sheets__get_range 1OtM "'Roles'!Z9" "$OPTS")"
  [ "$(@compact "$empty")" = "[]" ]
  formatted="$(@set "$OPTS" '.valueRenderOption' 'FORMATTED_VALUE' '.dateTimeRenderOption' 'FORMATTED_STRING')"
  google__sheets__get_range 1OtM "'Roles'!D2" "$formatted" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "GET $VALUES_URL/'Roles'!Q2:R3?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 3p)" = "GET $VALUES_URL/'Roles'!D2?valueRenderOption=FORMATTED_VALUE&dateTimeRenderOption=FORMATTED_STRING" ]
}

@test "google__sheets__get_range: every spelling of a range Google reads passes through untouched, whole columns and rows included" {
  for _ in 1 2 3 4 5 6 7 8; do
    http_mock_enqueue '{"values":[["a"]]}'
  done
  google__sheets__get_range 1OtM "$(google__sheets__a1 Roles A:A)" "$OPTS" > /dev/null
  google__sheets__get_range 1OtM "$(google__sheets__a1 Roles 1:1)" "$OPTS" > /dev/null
  google__sheets__get_range 1OtM "$(google__sheets__a1 Roles 2:3)" "$OPTS" > /dev/null
  google__sheets__get_range 1OtM "$(google__sheets__a1 Roles B2:C)" "$OPTS" > /dev/null
  google__sheets__get_range 1OtM "$(google__sheets__a1 Roles B2:2)" "$OPTS" > /dev/null
  google__sheets__get_range 1OtM "$(google__sheets__a1 Roles R2C2:R3C3)" "$OPTS" > /dev/null
  google__sheets__get_range 1OtM "$(google__sheets__a1 Roles "")" "$OPTS" > /dev/null
  google__sheets__get_range 1OtM "A1:B2" "$OPTS" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "GET $VALUES_URL/'Roles'!A:A?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $VALUES_URL/'Roles'!1:1?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 3p)" = "GET $VALUES_URL/'Roles'!2:3?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 4p)" = "GET $VALUES_URL/'Roles'!B2:C?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 5p)" = "GET $VALUES_URL/'Roles'!B2:2?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 6p)" = "GET $VALUES_URL/'Roles'!R2C2:R3C3?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 7p)" = "GET $VALUES_URL/'Roles'?valueRenderOption=UNFORMATTED_VALUE" ]
  [ "$(requests_after_token | sed -n 8p)" = "GET $VALUES_URL/A1:B2?valueRenderOption=UNFORMATTED_VALUE" ]
}

@test "google__sheets__put_range: a PUT of the rows under USER_ENTERED, or RAW for a wrapped string when the options say so, the range encoded in the path" {
  http_mock_enqueue '{"spreadsheetId":"1OtM","updatedRange":"Roles!A1:B2","updatedRows":2,"updatedColumns":2,"updatedCells":4}'
  http_mock_enqueue '{"updatedCells":1}'
  run google__sheets__put_range 1OtM "'Roles'!A1:B2" "$ROWS" "$OPTS"
  assert_success
  [ "$(@get "$output" '.updatedCells')" = "4" ]
  code="$(@wrap 007)"
  google__sheets__put_range 1OtM "'Over cap'!A1" "$(@arr "$(@arr "$code")")" "$(@set "$OPTS" '.valueInputOption' 'RAW')" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "PUT $VALUES_URL/'Roles'!A1:B2?valueInputOption=USER_ENTERED" ]
  [ "$(http_mock_request_log | sed -n 2p)" = "PUT $VALUES_URL/%27Roles%27%21A1%3AB2?valueInputOption=USER_ENTERED" ]
  [ "$(requests_after_token | sed -n 2p)" = "PUT $VALUES_URL/'Over cap'!A1?valueInputOption=RAW" ]
  [ "$(body 1)" = "{\"values\":$ROWS}" ]
  [ "$(body 2)" = '{"values":[["007"]]}' ]
}

@test "google__sheets__append_rows: a POST to :append after the table the range lies in, printing what changed" {
  http_mock_enqueue '{"spreadsheetId":"1OtM","tableRange":"Roles!A1:B71","updates":{"updatedRange":"Roles!A72:B72","updatedRows":1,"updatedColumns":2,"updatedCells":2}}'
  run google__sheets__append_rows 1OtM "'Roles'" "$(@arr "$(@arr Acme "Staff engineer")")" "$OPTS"
  assert_success
  [ "$(@get "$output" '.updatedRange')" = "Roles!A72:B72" ]
  [ "$(requests_after_token)" = "POST $VALUES_URL/'Roles':append?valueInputOption=USER_ENTERED" ]
  [ "$(body 1)" = '{"values":[["Acme","Staff engineer"]]}' ]
}

@test "google__sheets__clear_range: a POST to :clear with an empty body, printing the range cleared" {
  http_mock_enqueue '{"spreadsheetId":"1OtM","clearedRange":"Roles!A2:Y1000"}'
  run google__sheets__clear_range 1OtM "'Roles'!A2:Y" "$OPTS"
  assert_success
  [ "$(@get "$output" '.clearedRange')" = "Roles!A2:Y1000" ]
  [ "$(requests_after_token)" = "POST $VALUES_URL/'Roles'!A2:Y:clear" ]
  [ "$(body 1)" = '{}' ]
}

@test "google__sheets__batch_get: one GET naming every range, answering one array of rows per range in order, empty where a range is bare" {
  http_mock_enqueue '{"spreadsheetId":"1OtM","valueRanges":[{"range":"Roles!A1:B1","values":[["Company","Role"]]},{"range":"'"'"'Over cap'"'"'!A1"}]}'
  run google__sheets__batch_get 1OtM "$(@arr "'Roles'!A1:B1" "'Over cap'!A1")" "$OPTS"
  assert_success
  [ "$(@compact "$output")" = '[[["Company","Role"]],[]]' ]
  [ "$(requests_after_token)" = "GET $VALUES_URL:batchGet?valueRenderOption=UNFORMATTED_VALUE&ranges='Roles'!A1:B1&ranges='Over cap'!A1" ]
}

@test "google__sheets__batch_put: one POST to :batchUpdate carrying the input option and every range's rows" {
  http_mock_enqueue '{"spreadsheetId":"1OtM","totalUpdatedRows":2,"totalUpdatedCells":3,"responses":[{"updatedCells":2},{"updatedCells":1}]}'
  data="$(@arr "$(@obj '.range' "'Roles'!A1:B1" '.values' "$(@arr "$(@arr Company Role)")")" "$(@obj '.range' "'Over cap'!A1" '.values' "$(@arr "$(@arr 12)")")")"
  run google__sheets__batch_put 1OtM "$data" "$OPTS"
  assert_success
  [ "$(@get "$output" '.totalUpdatedCells')" = "3" ]
  [ "$(requests_after_token)" = "POST $VALUES_URL:batchUpdate" ]
  [ "$(body 1)" = "{\"valueInputOption\":\"USER_ENTERED\",\"data\":$data}" ]
}
