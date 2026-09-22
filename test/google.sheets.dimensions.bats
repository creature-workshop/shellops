#!/usr/bin/env bats
# Covers lib/google/sheets/dimensions.sh: the column letter arithmetic, and
# the one batchUpdate request each row and column verb sends, with the
# sheet's row numbers and column letters turned into Google's indexes.
# Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/dimensions.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
  BATCH_URL="POST https://sheets.googleapis.com/v4/spreadsheets/1OtM:batchUpdate"
}

# Queues the tab listing a verb reads, then the empty reply its request gets.
lookup_then_reply() {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__column_index: A is 0, Z 25, AA 26, AZ 51, BA 52, in either case" {
  [ "$(google__sheets__column_index A)" = 0 ]
  [ "$(google__sheets__column_index Z)" = 25 ]
  [ "$(google__sheets__column_index AA)" = 26 ]
  [ "$(google__sheets__column_index az)" = 51 ]
  [ "$(google__sheets__column_index BA)" = 52 ]
}

@test "google__sheets__with_column_index: the column letter's index set beside it under index" {
  [ "$(@compact "$(google__sheets__with_column_index "$(@obj '.column' R '.equals' TRUE)")")" = '{"column":"R","equals":"TRUE","index":17}' ]
}

@test "google__sheets__insert_rows: one insertDimension over the rows from the sheet's number, inheriting from before unless at the top" {
  lookup_then_reply
  lookup_then_reply
  google__sheets__insert_rows 1OtM Roles 2 3 "$OPTS"
  google__sheets__insert_rows 1OtM Roles 1 1 "$OPTS"
  [ "$(requests_after_token | sed -n 2p)" = "$BATCH_URL" ]
  [ "$(body 2)" = '{"requests":[{"insertDimension":{"range":{"sheetId":7,"dimension":"ROWS","startIndex":1,"endIndex":4},"inheritFromBefore":true}}]}' ]
  [ "$(body 4)" = '{"requests":[{"insertDimension":{"range":{"sheetId":7,"dimension":"ROWS","startIndex":0,"endIndex":1},"inheritFromBefore":false}}]}' ]
}

@test "google__sheets__delete_rows and google__sheets__delete_columns: one deleteDimension each, columns by letter" {
  lookup_then_reply
  lookup_then_reply
  google__sheets__delete_rows 1OtM Roles 72 1 "$OPTS"
  google__sheets__delete_columns 1OtM Roles Z 2 "$OPTS"
  [ "$(body 2)" = '{"requests":[{"deleteDimension":{"range":{"sheetId":7,"dimension":"ROWS","startIndex":71,"endIndex":72}}}]}' ]
  [ "$(body 4)" = '{"requests":[{"deleteDimension":{"range":{"sheetId":7,"dimension":"COLUMNS","startIndex":25,"endIndex":27}}}]}' ]
}

@test "google__sheets__move_rows and google__sheets__move_columns: one moveDimension each, the destination counted before the move" {
  lookup_then_reply
  lookup_then_reply
  google__sheets__move_rows 1OtM Roles 40 1 2 "$OPTS"
  google__sheets__move_columns 1OtM Roles Q 2 B "$OPTS"
  [ "$(body 2)" = '{"requests":[{"moveDimension":{"source":{"sheetId":7,"dimension":"ROWS","startIndex":39,"endIndex":40},"destinationIndex":1}}]}' ]
  [ "$(body 4)" = '{"requests":[{"moveDimension":{"source":{"sheetId":7,"dimension":"COLUMNS","startIndex":16,"endIndex":18},"destinationIndex":1}}]}' ]
}

@test "google__sheets__insert_columns: one insertDimension over the columns from the letter" {
  lookup_then_reply
  google__sheets__insert_columns 1OtM Roles D 1 "$OPTS"
  [ "$(body 2)" = '{"requests":[{"insertDimension":{"range":{"sheetId":7,"dimension":"COLUMNS","startIndex":3,"endIndex":4},"inheritFromBefore":true}}]}' ]
}

@test "google__sheets__set_row_height and google__sheets__set_column_width: one updateDimensionProperties each, naming pixelSize" {
  lookup_then_reply
  lookup_then_reply
  google__sheets__set_row_height 1OtM Roles 1 42 "$OPTS"
  google__sheets__set_column_width 1OtM Roles B 240 "$OPTS"
  [ "$(body 2)" = '{"requests":[{"updateDimensionProperties":{"range":{"sheetId":7,"dimension":"ROWS","startIndex":0,"endIndex":1},"properties":{"pixelSize":42},"fields":"pixelSize"}}]}' ]
  [ "$(body 4)" = '{"requests":[{"updateDimensionProperties":{"range":{"sheetId":7,"dimension":"COLUMNS","startIndex":1,"endIndex":2},"properties":{"pixelSize":240},"fields":"pixelSize"}}]}' ]
}

@test "google__sheets__auto_resize: one autoResizeDimensions over a column span, or one column" {
  lookup_then_reply
  lookup_then_reply
  google__sheets__auto_resize 1OtM Roles A:Y "$OPTS"
  google__sheets__auto_resize 1OtM Roles C "$OPTS"
  [ "$(body 2)" = '{"requests":[{"autoResizeDimensions":{"dimensions":{"sheetId":7,"dimension":"COLUMNS","startIndex":0,"endIndex":25}}}]}' ]
  [ "$(body 4)" = '{"requests":[{"autoResizeDimensions":{"dimensions":{"sheetId":7,"dimension":"COLUMNS","startIndex":2,"endIndex":3}}}]}' ]
}

@test "google__sheets__freeze: one updateSheetProperties naming both frozen counts" {
  lookup_then_reply
  google__sheets__freeze 1OtM Roles 1 3 "$OPTS"
  [ "$(body 2)" = '{"requests":[{"updateSheetProperties":{"properties":{"sheetId":7,"gridProperties":{"frozenRowCount":1,"frozenColumnCount":3}},"fields":"gridProperties.frozenRowCount,gridProperties.frozenColumnCount"}}]}' ]
}

@test "dimensions: an unknown tab is refused by name before any request goes out" {
  http_mock_enqueue "$TABS"
  run google__sheets__insert_rows 1OtM Nope 2 1 "$OPTS"
  assert_failure
  assert_output --partial "no tab titled 'Nope'"
  [ "$(requests_after_token | wc -l)" -eq 1 ]
}
