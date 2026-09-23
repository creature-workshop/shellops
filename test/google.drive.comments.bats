#!/usr/bin/env bats
# Covers lib/google/drive/comments.sh: the request each comment verb puts on
# the wire and the fields it names, a listing joined across pages with
# resolved marked on every thread and the anchor passed through as it came,
# deleted comments asked for only on request, a thread resolved and
# reopened by one reply each, what the account writes behind its
# attribution, and the absence of a delete verb. Every request goes to
# the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/comments.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/drive/comment.fields")"
  REPLY_FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/drive/reply.fields")"
  COMMENTS_URL="https://www.googleapis.com/drive/v3/files/1OtM/comments"
  ANCHOR='{"type":"workbook-range","uid":0,"range":"B2:B31"}'
  OPEN='{"id":"AAAB","content":"Split the comp column","anchor":"{\"type\":\"workbook-range\",\"uid\":0,\"range\":\"B2:B31\"}","deleted":false,"author":{"displayName":"Jerrod","me":false},"replies":[]}'
  RESOLVED='{"id":"AAAC","content":"Rank by fit","resolved":true,"deleted":false,"replies":[{"id":"AAAD","content":"Done.","action":"resolve"}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__drive__list_comments: every page under the comment fields with nextPageToken beside, joined, resolved marked, the anchor as it came" {
  http_mock_enqueue "{\"comments\":[$OPEN],\"nextPageToken\":\"p2\"}"
  http_mock_enqueue "{\"comments\":[$RESOLVED]}"
  run google__drive__list_comments 1OtM "$OPTS"
  assert_success
  [ "$(@len "$output")" -eq 2 ]
  [ "$(@pluck "$output" '.resolved')" = '[false,true]' ]
  open="$(@first "$output")"
  [ "$(@get "$open" '.anchor')" = "$ANCHOR" ]
  resolved="$(@last "$output")"
  replies="$(@get "$resolved" '.replies')"
  reply="$(@first "$replies")"
  [ "$(@get "$reply" '.action')" = "resolve" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $COMMENTS_URL?fields=nextPageToken,comments($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $COMMENTS_URL?fields=nextPageToken,comments($FIELDS)&includeItemsFromAllDrives=true&pageToken=p2&supportsAllDrives=true" ]
}

@test "google__drive__list_comments and google__drive__get_comment: ask for deleted comments only when the options say includeDeleted" {
  http_mock_enqueue '{"comments":[]}'
  http_mock_enqueue "$OPEN"
  with_deleted="$(@set "$OPTS" '.includeDeleted' true)"
  google__drive__list_comments 1OtM "$with_deleted" > /dev/null
  google__drive__get_comment 1OtM AAAB "$with_deleted" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "GET $COMMENTS_URL?fields=nextPageToken,comments($FIELDS)&includeDeleted=true&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $COMMENTS_URL/AAAB?fields=$FIELDS&includeDeleted=true&supportsAllDrives=true" ]
}

@test "google__drive__get_comment: one thread under the default fields, or the ones the options name, resolved marked" {
  http_mock_enqueue "$OPEN"
  http_mock_enqueue '{"id":"AAAB","content":"Split the comp column"}'
  run google__drive__get_comment 1OtM AAAB "$OPTS"
  assert_success
  [ "$(@get "$output" '.resolved')" = false ]
  [ "$(@get "$output" '.anchor')" = "$ANCHOR" ]
  chosen="$(google__drive__get_comment 1OtM AAAB "$(@set "$OPTS" '.fields' 'id,content')")"
  [ "$(@get "$chosen" '.content')" = "Split the comp column" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $COMMENTS_URL/AAAB?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $COMMENTS_URL/AAAB?fields=id,content&supportsAllDrives=true" ]
}

@test "google__drive__create_comment: posts the content under the comment fields and prints the new thread, open" {
  http_mock_enqueue '{"id":"AAAE","content":"Comp is one column here.","deleted":false,"author":{"displayName":"venturer","me":true},"replies":[]}'
  run google__drive__create_comment 1OtM "Comp is one column here." "$OPTS"
  assert_success
  [ "$(@get "$output" '.id')" = "AAAE" ]
  [ "$(@get "$output" '.resolved')" = false ]
  [ "$(requests_after_token)" = "POST $COMMENTS_URL?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"content":"Comp is one column here."}' ]
}

@test "google__drive__update_comment: patches the content under the comment fields and prints the thread" {
  http_mock_enqueue '{"id":"AAAE","content":"Comp is one column here; v2 splits it.","modifiedTime":"2026-09-09T23:53:37.040Z"}'
  run google__drive__update_comment 1OtM AAAE "Comp is one column here; v2 splits it." "$OPTS"
  assert_success
  [ "$(@get "$output" '.content')" = "Comp is one column here; v2 splits it." ]
  [ "$(requests_after_token)" = "PATCH $COMMENTS_URL/AAAE?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"content":"Comp is one column here; v2 splits it."}' ]
}

@test "google__drive__resolve_comment and google__drive__reopen_comment: one reply each carrying the action, with content or without, under the reply fields" {
  http_mock_enqueue '{"id":"AAAD","content":"Split into four comp columns in v2.","action":"resolve"}'
  http_mock_enqueue '{"id":"AAAE","action":"reopen"}'
  run google__drive__resolve_comment 1OtM AAAB "Split into four comp columns in v2." "$OPTS"
  assert_success
  [ "$(@get "$output" '.action')" = "resolve" ]
  reopened="$(google__drive__reopen_comment 1OtM AAAB "" "$OPTS")"
  [ "$(@get "$reopened" '.action')" = "reopen" ]
  [ "$(requests_after_token | sed -n 1p)" = "POST $COMMENTS_URL/AAAB/replies?fields=$REPLY_FIELDS&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "POST $COMMENTS_URL/AAAB/replies?fields=$REPLY_FIELDS&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"action":"resolve","content":"Split into four comp columns in v2."}' ]
  [ "$(body 2)" = '{"action":"reopen"}' ]
}

@test "google__drive__attributed_content: content goes out behind the attribution the options name; empty content stays empty" {
  signed="$(@set "$OPTS" '.attribution' 'From the bizdev session:')"
  [ "$(google__drive__attributed_content "Split the comp column" "$OPTS")" = "Split the comp column" ]
  [ "$(google__drive__attributed_content "Split the comp column" "$signed")" = "From the bizdev session: Split the comp column" ]
  [ "$(google__drive__attributed_content "" "$signed")" = "" ]
}

@test "google__drive__create_comment, google__drive__update_comment and google__drive__resolve_comment: what the account writes carries the attribution" {
  http_mock_enqueue '{"id":"AAAE"}'
  http_mock_enqueue '{"id":"AAAE"}'
  http_mock_enqueue '{"id":"AAAF","action":"resolve"}'
  http_mock_enqueue '{"id":"AAAG","action":"reopen"}'
  signed="$(@set "$OPTS" '.attribution' 'From the bizdev session:')"
  google__drive__create_comment 1OtM "Comp is one column here." "$signed" > /dev/null
  google__drive__update_comment 1OtM AAAE "Comp is one column here; v2 splits it." "$signed" > /dev/null
  google__drive__resolve_comment 1OtM AAAE "Split in v2." "$signed" > /dev/null
  google__drive__reopen_comment 1OtM AAAE "" "$signed" > /dev/null
  [ "$(body 1)" = '{"content":"From the bizdev session: Comp is one column here."}' ]
  [ "$(body 2)" = '{"content":"From the bizdev session: Comp is one column here; v2 splits it."}' ]
  [ "$(body 3)" = '{"action":"resolve","content":"From the bizdev session: Split in v2."}' ]
  [ "$(body 4)" = '{"action":"reopen"}' ]
}

@test "google__drive__create_comment: refuses empty content before any request goes out" {
  run google__drive__create_comment 1OtM "" "$OPTS"
  assert_failure
  assert_output --partial "google__drive__create_comment needs content"
  [ "$(requests_after_token)" = "" ]
}

@test "drive comments: no delete verb, since a deleted comment loses its content for good" {
  run ! command -v drive_delete_comment
}
