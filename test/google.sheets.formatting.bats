#!/usr/bin/env bats
# Covers lib/google/sheets/formatting.sh: a colour read into Google's
# shares, a format's request carrying only what it names with a mask to
# match, a format naming nothing refused, the clear, and the header
# composite keeping the tab's frozen columns. Every request goes to the
# http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/formatting.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26,"frozenColumnCount":3}}}]}'
}

# Queues the tab listing a verb reads, then the empty reply its request gets.
lookup_then_reply() {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__color: a #rrggbb colour as red, green and blue shares of 255" {
  [ "$(google__sheets__color '#e8eaed')" = '{"red":0.91,"green":0.918,"blue":0.929}' ]
  [ "$(google__sheets__color '#000000')" = '{"red":0,"green":0,"blue":0}' ]
  [ "$(google__sheets__color '#FFFFFF')" = '{"red":1,"green":1,"blue":1}' ]
}

@test "google__sheets__cell_format: the look alone as a CellFormat, an empty struct for a format naming nothing" {
  [ "$(@compact "$(google__sheets__cell_format "$(@obj '.bold' true '.background' '#e8f5e9')")")" = '{"textFormat":{"bold":true},"backgroundColor":{"red":0.91,"green":0.961,"blue":0.914}}' ]
  [ "$(@compact "$(google__sheets__cell_format "$(@obj)")")" = '{}' ]
}

@test "google__sheets__format_range: one repeatCell carrying only what the format names, the mask to match" {
  lookup_then_reply
  lookup_then_reply
  google__sheets__format_range 1OtM "'Roles'!I2:L200" "$(@obj '.number_format' '$#,##0' '.number_type' CURRENCY)" "$OPTS"
  google__sheets__format_range 1OtM "'Roles'!A1:Y1" "$(@obj '.bold' true '.wrap' false '.background' '#e8eaed' '.horizontal' CENTER '.vertical' MIDDLE)" "$OPTS"
  [ "$(body 2)" = '{"requests":[{"repeatCell":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":8,"endColumnIndex":12},"cell":{"userEnteredFormat":{"numberFormat":{"type":"CURRENCY","pattern":"$#,##0"}}},"fields":"userEnteredFormat.numberFormat"}}]}' ]
  [ "$(body 4)" = '{"requests":[{"repeatCell":{"range":{"sheetId":7,"startRowIndex":0,"endRowIndex":1,"startColumnIndex":0,"endColumnIndex":25},"cell":{"userEnteredFormat":{"textFormat":{"bold":true},"wrapStrategy":"OVERFLOW_CELL","backgroundColor":{"red":0.91,"green":0.918,"blue":0.929},"horizontalAlignment":"CENTER","verticalAlignment":"MIDDLE"}},"fields":"userEnteredFormat.textFormat.bold,userEnteredFormat.wrapStrategy,userEnteredFormat.backgroundColor,userEnteredFormat.horizontalAlignment,userEnteredFormat.verticalAlignment"}}]}' ]
}

@test "google__sheets__format_range: a format naming nothing is refused before any request" {
  run google__sheets__format_range 1OtM "'Roles'!A1" "$(@obj)" "$OPTS"
  assert_failure
  assert_output --partial "names nothing to set"
  [ "$(http_mock_request_log | wc -l)" -eq 0 ]
}

@test "google__sheets__clear_format: one repeatCell with an empty format under the whole userEnteredFormat mask" {
  lookup_then_reply
  google__sheets__clear_format 1OtM "'Roles'!A1:Y1" "$OPTS"
  [ "$(body 2)" = '{"requests":[{"repeatCell":{"range":{"sheetId":7,"startRowIndex":0,"endRowIndex":1,"startColumnIndex":0,"endColumnIndex":25},"cell":{"userEnteredFormat":{}},"fields":"userEnteredFormat"}}]}' ]
}

@test "google__sheets__style_header: the header row bold, filled and wrapped, then frozen with the tab's frozen columns kept" {
  lookup_then_reply
  http_mock_enqueue "$TABS"
  lookup_then_reply
  google__sheets__style_header 1OtM Roles "$OPTS"
  [ "$(body 2)" = '{"requests":[{"repeatCell":{"range":{"sheetId":7,"startRowIndex":0,"endRowIndex":1},"cell":{"userEnteredFormat":{"textFormat":{"bold":true},"wrapStrategy":"WRAP","backgroundColor":{"red":0.91,"green":0.918,"blue":0.929}}},"fields":"userEnteredFormat.textFormat.bold,userEnteredFormat.wrapStrategy,userEnteredFormat.backgroundColor"}}]}' ]
  [ "$(body 5)" = '{"requests":[{"updateSheetProperties":{"properties":{"sheetId":7,"gridProperties":{"frozenRowCount":1,"frozenColumnCount":3}},"fields":"gridProperties.frozenRowCount,gridProperties.frozenColumnCount"}}]}' ]
}
