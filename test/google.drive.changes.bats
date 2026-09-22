#!/usr/bin/env bats
# Covers lib/google/drive/changes.sh: the start token for a shared drive
# and for the account's own, the changes after a token joined across
# pages with the token to read from next, a token Google does not know
# refused with a note to take a fresh one, and any other refusal left as
# the wrapper said it. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/changes.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  CHANGES_URL="https://www.googleapis.com/drive/v3/changes"
  FIELDS="nextPageToken,newStartPageToken,changes(fileId,time,removed,file(name,mimeType,modifiedTime,parents,trashed))"
  MOVED='{"fileId":"1OtM","time":"2026-09-10T06:00:00.000Z","removed":false,"file":{"name":"Job Targets (BIZ-29)","mimeType":"application/vnd.google-apps.spreadsheet","modifiedTime":"2026-09-10T06:00:00.000Z","parents":["1M3D"],"trashed":false}}'
  GONE='{"fileId":"1Old","time":"2026-09-10T06:01:00.000Z","removed":true}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

@test "google__drive__changes_start_token: the token that names now, for a shared drive or the account's own" {
  http_mock_enqueue '{"startPageToken":"4821"}'
  http_mock_enqueue '{"startPageToken":"77"}'
  [ "$(google__drive__changes_start_token 0ADTr "$OPTS")" = 4821 ]
  [ "$(google__drive__changes_start_token "" "$OPTS")" = 77 ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $CHANGES_URL/startPageToken?driveId=0ADTr&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $CHANGES_URL/startPageToken?supportsAllDrives=true" ]
}

@test "google__drive__list_changes: every change after the token across pages, oldest first, with the token to read from next" {
  http_mock_enqueue "{\"changes\":[$MOVED],\"nextPageToken\":\"4825\"}"
  http_mock_enqueue "{\"changes\":[$GONE],\"newStartPageToken\":\"4830\"}"
  listed="$(google__drive__list_changes 4821 0ADTr "$OPTS")"
  [ "$(@get "$listed" '.token')" = 4830 ]
  [ "$(@pluck "$(@get "$listed" '.changes')" '.fileId')" = '["1OtM","1Old"]' ]
  first="$(@first "$(@get "$listed" '.changes')")"
  [ "$(@compact "$(@get "$first" '.file.parents')")" = '["1M3D"]' ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $CHANGES_URL?pageToken=4821&fields=$FIELDS&includeItemsFromAllDrives=true&restrictToMyDrive=false&driveId=0ADTr&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $CHANGES_URL?pageToken=4825&fields=$FIELDS&includeItemsFromAllDrives=true&restrictToMyDrive=false&driveId=0ADTr&supportsAllDrives=true" ]
}

@test "google__drive__list_changes: a token Google does not know is refused with a note to take a fresh start token" {
  http_mock_enqueue_error 400 '{"error":{"errors":[{"domain":"global","reason":"invalid","message":"Invalid Value","locationType":"parameter","location":"pageToken"}],"code":400,"message":"Invalid Value"}}'
  run google__drive__list_changes 12 0ADTr "$OPTS"
  assert_failure
  assert_output --partial "change token 12 is too old or not one Google gave"
  assert_output --partial "google__drive__changes_start_token"
}

@test "google__drive__list_changes: any other refusal is the wrapper's, with no note about the token" {
  http_mock_enqueue_error 403 '{"error":{"errors":[{"domain":"global","reason":"insufficientFilePermissions","message":"The user does not have sufficient permissions for this file."}],"code":403,"message":"The user does not have sufficient permissions for this file."}}'
  run google__drive__list_changes 4821 0ADTr "$OPTS"
  assert_failure
  assert_output --partial "insufficientFilePermissions"
  refute_output --partial "too old"
}
