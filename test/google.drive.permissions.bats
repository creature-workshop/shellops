#!/usr/bin/env bats
# Covers lib/google/drive/permissions.sh: the listing, a grant's body and
# query for a user, a domain and anyone, the refusal of anyone on a
# shared-drive file unless the grant allows it, a role change, and a
# withdrawal. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/permissions.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/drive/permission.fields")"
  PERMS_URL="https://www.googleapis.com/drive/v3/files/1OtM/permissions"
  FILE_URL="https://www.googleapis.com/drive/v3/files/1OtM"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__drive__list_permissions: every page under the permission fields, joined" {
  http_mock_enqueue '{"permissions":[{"id":"01","type":"user","role":"writer"}],"nextPageToken":"p2"}'
  http_mock_enqueue '{"permissions":[{"id":"02","type":"anyone","role":"reader"}]}'
  run google__drive__list_permissions 1OtM "$OPTS"
  assert_success
  [ "$(@pluck "$output" '.id')" = '["01","02"]' ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $PERMS_URL?fields=nextPageToken,permissions($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
}

@test "google__drive__share: a user by email with notify and a message, and a domain, each one POST" {
  http_mock_enqueue '{"id":"01","type":"user","role":"commenter","emailAddress":"someone@example.com"}'
  http_mock_enqueue '{"id":"02","type":"domain","role":"reader","domain":"example.com"}'
  run google__drive__share 1OtM "$(@obj '.type' user '.email' someone@example.com '.role' commenter '.notify' true '.message' 'The Q3 targets, for your comments.')" "$OPTS"
  assert_success
  [ "$(@get "$output" '.id')" = "01" ]
  google__drive__share 1OtM "$(@obj '.type' domain '.domain' example.com '.role' reader)" "$OPTS" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "POST $PERMS_URL?fields=$FIELDS&sendNotificationEmail=true&emailMessage=The Q3 targets, for your comments.&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"type":"user","role":"commenter","emailAddress":"someone@example.com"}' ]
  [ "$(requests_after_token | sed -n 2p)" = "POST $PERMS_URL?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(body 2)" = '{"type":"domain","role":"reader","domain":"example.com"}' ]
}

@test "google__drive__share: anyone on a shared-drive file is refused before any grant unless the grant allows it; a file in a Drive is not asked" {
  http_mock_enqueue '{"id":"1OtM","driveId":"0ADTr"}'
  run google__drive__share 1OtM "$(@obj '.type' anyone '.role' reader)" "$OPTS"
  assert_failure
  assert_output --partial "needs anyone_on_shared_drive"
  [ "$(requests_after_token | sed -n 1p)" = "GET $FILE_URL?fields=id,driveId&supportsAllDrives=true" ]
  [ "$(requests_after_token | wc -l)" -eq 1 ]
  http_mock_enqueue '{"id":"03","type":"anyone","role":"reader"}'
  allowed="$(google__drive__share 1OtM "$(@obj '.type' anyone '.role' reader '.anyone_on_shared_drive' true)" "$OPTS")"
  [ "$(@get "$allowed" '.id')" = "03" ]
  [ "$(requests_after_token | wc -l)" -eq 2 ]
  http_mock_enqueue '{"id":"1OtM"}'
  http_mock_enqueue '{"id":"04","type":"anyone","role":"reader"}'
  own="$(google__drive__share 1OtM "$(@obj '.type' anyone '.role' reader)" "$OPTS")"
  [ "$(@get "$own" '.id')" = "04" ]
  [ "$(body 2)" = '{"type":"anyone","role":"reader"}' ]
  [ "$(body 4)" = '{"type":"anyone","role":"reader"}' ]
}

@test "google__drive__update_permission and google__drive__unshare: a PATCH of the role, and a DELETE" {
  http_mock_enqueue '{"id":"01","type":"user","role":"writer"}'
  http_mock_enqueue '{}'
  changed="$(google__drive__update_permission 1OtM 01 writer "$OPTS")"
  [ "$(@get "$changed" '.role')" = "writer" ]
  google__drive__unshare 1OtM 01 "$OPTS"
  [ "$(requests_after_token | sed -n 1p)" = "PATCH $PERMS_URL/01?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(body 1)" = '{"role":"writer"}' ]
  [ "$(requests_after_token | sed -n 2p)" = "DELETE $PERMS_URL/01?supportsAllDrives=true" ]
}
