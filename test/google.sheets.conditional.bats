#!/usr/bin/env bats
# shellcheck disable=SC2016  # a formula's $W2 is a cell reference for Sheets, not the shell
# Covers lib/google/sheets/conditional.sh: a tab's rules listed with their
# index, a rule added over a range after the last one or at the index the
# options name, a rule replaced, a rule deleted with the rules left
# printed after, and a rule naming no look refused. Every request goes to
# the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/conditional.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  SHEETS_URL="https://sheets.googleapis.com/v4/spreadsheets"
  RULE_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/conditional.fields")"
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
  GRID='{"sheetId":7,"startRowIndex":1,"endRowIndex":200,"startColumnIndex":0,"endColumnIndex":25}'
  APPLIED='{"condition":{"type":"CUSTOM_FORMULA","values":[{"userEnteredValue":"=$W2=\"Applied\""}]},"format":{"backgroundColor":{"red":0.91,"green":0.961,"blue":0.914}}}'
  ONE_RULE="{\"sheets\":[{\"properties\":{\"sheetId\":7,\"title\":\"Roles\"},\"conditionalFormats\":[{\"ranges\":[$GRID],\"booleanRule\":$APPLIED}]}]}"
  NO_RULES='{"sheets":[{"properties":{"sheetId":7,"title":"Roles"}}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__sheets__list_conditional_formats: the tab's rules with their index, none for a tab without" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$ONE_RULE"
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$NO_RULES"
  [ "$(google__sheets__list_conditional_formats 1OtM Roles "$OPTS")" = "[{\"index\":0,\"ranges\":[$GRID],\"booleanRule\":$APPLIED}]" ]
  [ "$(google__sheets__list_conditional_formats 1OtM Roles "$OPTS")" = "[]" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $SHEETS_URL/1OtM?fields=$RULE_FIELDS" ]
}

@test "google__sheets__add_conditional_format: one addConditionalFormatRule after the tab's last rule, or at the index the options name, printing the index" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$ONE_RULE"
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  [ "$(google__sheets__add_conditional_format 1OtM "'Roles'!A2:Y200" "$(@obj '.formula' '=$W2="Applied"' '.background' '#e8f5e9')" "$OPTS")" = 1 ]
  [ "$(google__sheets__add_conditional_format 1OtM "'Roles'!A2:Y200" "$(@obj '.equals' Declined '.bold' true)" "$(@set "$OPTS" '.index' 0)")" = 0 ]
  [ "$(body 3)" = "{\"requests\":[{\"addConditionalFormatRule\":{\"rule\":{\"ranges\":[$GRID],\"booleanRule\":$APPLIED},\"index\":1}}]}" ]
  [ "$(body 5)" = "{\"requests\":[{\"addConditionalFormatRule\":{\"rule\":{\"ranges\":[$GRID],\"booleanRule\":{\"condition\":{\"type\":\"TEXT_EQ\",\"values\":[{\"userEnteredValue\":\"Declined\"}]},\"format\":{\"textFormat\":{\"bold\":true}}}},\"index\":0}}]}" ]
}

@test "google__sheets__update_conditional_format and google__sheets__delete_conditional_format: the rule replaced at its index, and one deleted with the rules left printed after" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue "$TABS"
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue "$NO_RULES"
  google__sheets__update_conditional_format 1OtM "'Roles'!A2:Y200" 0 "$(@obj '.formula' '=$W2="Applied"' '.background' '#e8f5e9')" "$OPTS"
  [ "$(google__sheets__delete_conditional_format 1OtM Roles 0 "$OPTS")" = "[]" ]
  [ "$(body 2)" = "{\"requests\":[{\"updateConditionalFormatRule\":{\"sheetId\":7,\"index\":0,\"rule\":{\"ranges\":[$GRID],\"booleanRule\":$APPLIED}}}]}" ]
  [ "$(body 4)" = '{"requests":[{"deleteConditionalFormatRule":{"sheetId":7,"index":0}}]}' ]
  [ "$(requests_after_token | sed -n 5p)" = "GET $SHEETS_URL/1OtM?fields=$RULE_FIELDS" ]
}

@test "google__sheets__add_conditional_format: a rule naming no look, or no test, is refused before any request" {
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$TABS"
  run google__sheets__add_conditional_format 1OtM "'Roles'!A2:Y200" "$(@obj '.formula' '=$W2="Applied"')" "$OPTS"
  assert_failure
  assert_output --partial "names no look to apply"
  run google__sheets__add_conditional_format 1OtM "'Roles'!A2:Y200" "$(@obj '.background' '#e8f5e9')" "$OPTS"
  assert_failure
  assert_output --partial "names no test"
  [ "$(http_mock_request_log | wc -l)" -eq 3 ]
}
