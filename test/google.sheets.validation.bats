#!/usr/bin/env bats
# Covers lib/google/sheets/validation.sh, and the grid range the ranges
# module reads an A1 range back into: the one setDataValidation request
# each verb sends, the checkbox and dropdown rules, a caller's own rule,
# and the clear. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/validation.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}},{"properties":{"sheetId":9,"title":"Q3 '"'"'26","index":1,"gridProperties":{"rowCount":10,"columnCount":5}}}]}'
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

@test "google__sheets__grid_range: a block, columns, rows, one cell, a column from a row down, and the tab alone, from the tab's id" {
  for _ in 1 2 3 4 5 6; do http_mock_enqueue "$TABS"; done
  [ "$(@compact "$(google__sheets__grid_range 1OtM "'Roles'!A2:B200" "$OPTS")")" = '{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":0,"endColumnIndex":2}' ]
  [ "$(@compact "$(google__sheets__grid_range 1OtM "'Roles'!A:B" "$OPTS")")" = '{"sheetId":7,"startColumnIndex":0,"endColumnIndex":2}' ]
  [ "$(@compact "$(google__sheets__grid_range 1OtM "'Roles'!2:3" "$OPTS")")" = '{"sheetId":7,"startRowIndex":1,"endRowIndex":3}' ]
  [ "$(@compact "$(google__sheets__grid_range 1OtM "'Roles'!b2" "$OPTS")")" = '{"sheetId":7,"startRowIndex":1,"endRowIndex":2,"startColumnIndex":1,"endColumnIndex":2}' ]
  [ "$(@compact "$(google__sheets__grid_range 1OtM "'Roles'!AA2:AB" "$OPTS")")" = '{"sheetId":7,"startRowIndex":1,"startColumnIndex":26,"endColumnIndex":28}' ]
  [ "$(@compact "$(google__sheets__grid_range 1OtM "'Q3 ''26'" "$OPTS")")" = '{"sheetId":9}' ]
}

@test "google__sheets__grid_range: an unknown tab is refused by name" {
  http_mock_enqueue "$TABS"
  run google__sheets__grid_range 1OtM "'Nope'!A1" "$OPTS"
  assert_failure
  assert_output --partial "no tab titled 'Nope'"
}

@test "google__sheets__set_checkbox: one setDataValidation with a strict boolean rule shown as the control" {
  lookup_then_reply
  google__sheets__set_checkbox 1OtM "'Roles'!Q2:R200" "$OPTS"
  [ "$(body 2)" = '{"requests":[{"setDataValidation":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":16,"endColumnIndex":18},"rule":{"condition":{"type":"BOOLEAN"},"strict":true,"showCustomUi":true}}}]}' ]
}

@test "google__sheets__set_dropdown: one setDataValidation with the list as strings, numbers included, strict unless the options say otherwise" {
  lookup_then_reply
  lookup_then_reply
  google__sheets__set_dropdown 1OtM "'Roles'!W2:W200" "$(@arr 'Not started' Applied)" "$OPTS"
  google__sheets__set_dropdown 1OtM "'Roles'!W2:W200" "$(@arr 1 2)" "$(@set "$OPTS" '.strict' false)"
  [ "$(body 2)" = '{"requests":[{"setDataValidation":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":22,"endColumnIndex":23},"rule":{"condition":{"type":"ONE_OF_LIST","values":[{"userEnteredValue":"Not started"},{"userEnteredValue":"Applied"}]},"strict":true,"showCustomUi":true}}}]}' ]
  [ "$(body 4)" = '{"requests":[{"setDataValidation":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":22,"endColumnIndex":23},"rule":{"condition":{"type":"ONE_OF_LIST","values":[{"userEnteredValue":"1"},{"userEnteredValue":"2"}]},"strict":false,"showCustomUi":true}}}]}' ]
}

@test "google__sheets__set_validation and google__sheets__clear_validation: the caller's rule as given, and no rule at all" {
  lookup_then_reply
  lookup_then_reply
  rule="$(@obj '.condition.type' NUMBER_GREATER '.condition.values' "$(@arr "$(@obj '.userEnteredValue' "$(@wrap 0)")")" '.strict' true)"
  google__sheets__set_validation 1OtM "'Roles'!I2:I200" "$rule" "$OPTS"
  google__sheets__clear_validation 1OtM "'Roles'!I2:I200" "$OPTS"
  [ "$(body 2)" = '{"requests":[{"setDataValidation":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":8,"endColumnIndex":9},"rule":{"condition":{"type":"NUMBER_GREATER","values":[{"userEnteredValue":"0"}]},"strict":true}}}]}' ]
  [ "$(body 4)" = '{"requests":[{"setDataValidation":{"range":{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":8,"endColumnIndex":9}}}]}' ]
}
