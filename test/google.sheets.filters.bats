#!/usr/bin/env bats
# Covers lib/google/sheets/filters.sh: a basic filter set over a range or
# a whole tab with criteria keyed by column index and without, cleared by
# tab; filter views listed with their tab, added with criteria, updated
# under a fields mask, and deleted; and a criterion naming no test
# refused. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/sheets/filters.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  SHEETS_URL="https://sheets.googleapis.com/v4/spreadsheets"
  VIEW_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/sheets/filter_views.fields")"
  TABS='{"sheets":[{"properties":{"sheetId":7,"title":"Roles","index":0,"gridProperties":{"rowCount":1000,"columnCount":26}}}]}'
  POSSIBLE='{"17":{"condition":{"type":"TEXT_EQ","values":[{"userEnteredValue":"TRUE"}]}}}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

# Queues the tab listing a verb reads, then the reply $1 its request gets.
lookup_then_reply() {
  http_mock_enqueue "$TABS"
  http_mock_enqueue "$1"
}

@test "google__sheets__set_basic_filter and google__sheets__clear_basic_filter: the filter over a range with criteria by column index, over a tab with none, and the clear by tab" {
  lookup_then_reply '{"replies":[{}]}'
  lookup_then_reply '{"replies":[{}]}'
  lookup_then_reply '{"replies":[{}]}'
  google__sheets__set_basic_filter 1OtM "'Roles'!A1:Y200" "$(@obj '.column' R '.equals' TRUE)" "$OPTS"
  google__sheets__set_basic_filter 1OtM "'Roles'" "" "$OPTS"
  google__sheets__clear_basic_filter 1OtM Roles "$OPTS"
  [ "$(body 2)" = "{\"requests\":[{\"setBasicFilter\":{\"filter\":{\"range\":{\"sheetId\":7,\"startRowIndex\":0,\"endRowIndex\":200,\"startColumnIndex\":0,\"endColumnIndex\":25},\"criteria\":$POSSIBLE}}}]}" ]
  [ "$(body 4)" = '{"requests":[{"setBasicFilter":{"filter":{"range":{"sheetId":7}}}}]}' ]
  [ "$(body 6)" = '{"requests":[{"clearBasicFilter":{"sheetId":7}}]}' ]
}

@test "__google__sheets__filters__criteria: every test and the hidden values, several criteria in one map, and a criterion naming no test refused" {
  many="$(@arr \
    "$(@obj '.column' A '.contains' Acme)" \
    "$(@obj '.column' I '.greater_than' 150000)" \
    "$(@obj '.column' J '.less_than' 9)" \
    "$(@obj '.column' W '.not_empty' true)" \
    "$(@obj '.column' X '.empty' true)" \
    "$(@obj '.column' Y '.hide' "$(@arr Declined Withdrawn)")"
  )"
  [ "$(__google__sheets__filters__criteria "$many")" = '{"0":{"condition":{"type":"TEXT_CONTAINS","values":[{"userEnteredValue":"Acme"}]}},"8":{"condition":{"type":"NUMBER_GREATER","values":[{"userEnteredValue":"150000"}]}},"9":{"condition":{"type":"NUMBER_LESS","values":[{"userEnteredValue":"9"}]}},"22":{"condition":{"type":"NOT_BLANK"}},"23":{"condition":{"type":"BLANK"}},"24":{"hiddenValues":["Declined","Withdrawn"]}}' ]
  run __google__sheets__filters__criteria "$(@obj '.column' R)"
  assert_failure
  assert_output --partial "names no test"
}

@test "google__sheets__list_filter_views and google__sheets__add_filter_view: one row per view with its tab, and a view added over a tab with its criteria, printing the view made" {
  http_mock_enqueue '{"sheets":[{"properties":{"sheetId":7,"title":"Roles"},"filterViews":[{"filterViewId":1543,"title":"Possible clients","range":{"sheetId":7}}]},{"properties":{"sheetId":9,"title":"Notes"}}]}'
  lookup_then_reply "{\"replies\":[{\"addFilterView\":{\"filter\":{\"filterViewId\":1543,\"title\":\"Possible clients\",\"range\":{\"sheetId\":7},\"criteria\":$POSSIBLE}}}]}"
  [ "$(google__sheets__list_filter_views 1OtM "$OPTS")" = '[{"filterViewId":1543,"tab":"Roles","title":"Possible clients","range":{"sheetId":7}}]' ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $SHEETS_URL/1OtM?fields=$VIEW_FIELDS" ]
  added="$(google__sheets__add_filter_view 1OtM Roles "Possible clients" "$(@obj '.column' R '.equals' TRUE)" "$OPTS")"
  [ "$(@get "$added" '.filterViewId')" = 1543 ]
  [ "$(body 3)" = "{\"requests\":[{\"addFilterView\":{\"filter\":{\"range\":{\"sheetId\":7},\"criteria\":$POSSIBLE,\"title\":\"Possible clients\"}}}]}" ]
}

@test "google__sheets__update_filter_view and google__sheets__delete_filter_view: the title alone or with criteria under a fields mask, and the delete by id" {
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue '{"replies":[{}]}'
  http_mock_enqueue '{"replies":[{}]}'
  google__sheets__update_filter_view 1OtM 1543 "Possible clients" "" "$OPTS"
  google__sheets__update_filter_view 1OtM 1543 "Possible clients" "$(@obj '.column' R '.equals' TRUE)" "$OPTS"
  google__sheets__delete_filter_view 1OtM 1543 "$OPTS"
  [ "$(body 1)" = '{"requests":[{"updateFilterView":{"filter":{"filterViewId":1543,"title":"Possible clients"},"fields":"title"}}]}' ]
  [ "$(body 2)" = "{\"requests\":[{\"updateFilterView\":{\"filter\":{\"filterViewId\":1543,\"title\":\"Possible clients\",\"criteria\":$POSSIBLE},\"fields\":\"title,criteria\"}}]}" ]
  [ "$(body 3)" = '{"requests":[{"deleteFilterView":{"filterId":1543}}]}' ]
}
