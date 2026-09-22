#!/usr/bin/env bats
# Covers lib/google/drive/replies.sh: the request each reply verb puts on
# the wire and the fields it names, a listing joined across pages, deleted
# replies asked for only on request, content posted behind the attribution
# the options name, and the absence of a delete verb. Every request goes
# to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/replies.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  SIGNED="$(@set "$OPTS" '.attribution' 'From the bizdev session:')"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/drive/reply.fields")"
  REPLIES_URL="https://www.googleapis.com/drive/v3/files/1OtM/comments/AAAB/replies"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__drive__list_replies: every page under the reply fields with nextPageToken beside, joined oldest first" {
  http_mock_enqueue '{"replies":[{"id":"AAAD","content":"Done.","action":"resolve"}],"nextPageToken":"p2"}'
  http_mock_enqueue '{"replies":[{"id":"AAAE","content":"Reopening: one more column.","action":"reopen"}]}'
  run google__drive__list_replies 1OtM AAAB "$OPTS"
  assert_success
  [ "$(@pluck "$output" '.id')" = '["AAAD","AAAE"]' ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $REPLIES_URL?fields=nextPageToken,replies($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $REPLIES_URL?fields=nextPageToken,replies($FIELDS)&includeItemsFromAllDrives=true&pageToken=p2&supportsAllDrives=true" ]
}

@test "google__drive__list_replies and google__drive__get_reply: ask for deleted replies only when the options say includeDeleted" {
  http_mock_enqueue '{"replies":[]}'
  http_mock_enqueue '{"id":"AAAD","deleted":true}'
  with_deleted="$(@set "$OPTS" '.includeDeleted' true)"
  google__drive__list_replies 1OtM AAAB "$with_deleted" > /dev/null
  google__drive__get_reply 1OtM AAAB AAAD "$with_deleted" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "GET $REPLIES_URL?fields=nextPageToken,replies($FIELDS)&includeDeleted=true&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $REPLIES_URL/AAAD?fields=$FIELDS&includeDeleted=true&supportsAllDrives=true" ]
}

@test "google__drive__get_reply: one reply under the default fields, or the ones the options name" {
  http_mock_enqueue '{"id":"AAAD","content":"Done.","action":"resolve"}'
  http_mock_enqueue '{"id":"AAAD","content":"Done."}'
  run google__drive__get_reply 1OtM AAAB AAAD "$OPTS"
  assert_success
  [ "$(@get "$output" '.action')" = "resolve" ]
  chosen="$(google__drive__get_reply 1OtM AAAB AAAD "$(@set "$OPTS" '.fields' 'id,content')")"
  [ "$(@get "$chosen" '.content')" = "Done." ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $REPLIES_URL/AAAD?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $REPLIES_URL/AAAD?fields=id,content&supportsAllDrives=true" ]
}

@test "google__drive__create_reply: posts the content under the reply fields, behind the attribution the options name" {
  http_mock_enqueue '{"id":"AAAE","content":"Noted; the split lands in v2."}'
  http_mock_enqueue '{"id":"AAAF","content":"From the bizdev session: Noted; the split lands in v2."}'
  run google__drive__create_reply 1OtM AAAB "Noted; the split lands in v2." "$OPTS"
  assert_success
  [ "$(@get "$output" '.id')" = "AAAE" ]
  google__drive__create_reply 1OtM AAAB "Noted; the split lands in v2." "$SIGNED" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "POST $REPLIES_URL?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"content":"Noted; the split lands in v2."}' ]
  [ "$(body 2)" = '{"content":"From the bizdev session: Noted; the split lands in v2."}' ]
}

@test "google__drive__update_reply: patches the content, behind the attribution the options name" {
  http_mock_enqueue '{"id":"AAAE","content":"From the bizdev session: Noted; the split landed in v2."}'
  run google__drive__update_reply 1OtM AAAB AAAE "Noted; the split landed in v2." "$SIGNED"
  assert_success
  [ "$(requests_after_token)" = "PATCH $REPLIES_URL/AAAE?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"content":"From the bizdev session: Noted; the split landed in v2."}' ]
}

@test "google__drive__create_reply: refuses empty content before any request goes out" {
  run google__drive__create_reply 1OtM AAAB "" "$OPTS"
  assert_failure
  assert_output --partial "google__drive__create_reply needs content"
  [ "$(requests_after_token)" = "" ]
}

@test "drive replies: no delete verb, since a deleted reply loses its content for good" {
  run ! command -v drive_delete_reply
}
