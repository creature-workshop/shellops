#!/usr/bin/env bats
# Covers lib/google/drive/drives.sh: the listing and the read, and the
# business drive found by the name the options or the environment give,
# kept for the run, and refused when the name is missing, unknown, or
# carried by two drives. Every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/drives.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  export GOOGLE_BUSINESS_DRIVE="kernelle-soft"
  export GOOGLE_DRIVE_CACHE="$BATS_TEST_TMPDIR/google-drives.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  DRIVES_URL="https://www.googleapis.com/drive/v3/drives"
  DRIVES='{"drives":[{"id":"0ADTr","name":"kernelle-soft"},{"id":"0AXyz","name":"archive"}]}'
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

@test "google__drive__list_drives and google__drive__get_drive: the drives under id and name, pages joined, and one drive by id" {
  http_mock_enqueue '{"drives":[{"id":"0ADTr","name":"kernelle-soft"}],"nextPageToken":"p2"}'
  http_mock_enqueue '{"drives":[{"id":"0AXyz","name":"archive"}]}'
  http_mock_enqueue '{"id":"0ADTr","name":"kernelle-soft"}'
  listed="$(google__drive__list_drives "$OPTS")"
  [ "$(@pluck "$listed" '.name')" = '["kernelle-soft","archive"]' ]
  one="$(google__drive__get_drive 0ADTr "$OPTS")"
  [ "$(@get "$one" '.name')" = "kernelle-soft" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $DRIVES_URL?fields=nextPageToken,drives(id,name)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 3p)" = "GET $DRIVES_URL/0ADTr?fields=id,name&supportsAllDrives=true" ]
}

@test "google__drive__business_drive: the id of the drive the environment names, found once and read from the cache after, until forgotten" {
  http_mock_enqueue "$DRIVES"
  http_mock_enqueue "$DRIVES"
  [ "$(google__drive__business_drive "$OPTS")" = "0ADTr" ]
  [ "$(google__drive__business_drive "$OPTS")" = "0ADTr" ]
  [ "$(requests_after_token | wc -l)" -eq 1 ]
  [ -f "$GOOGLE_DRIVE_CACHE" ]
  google__drive__forget_drives
  [ ! -f "$GOOGLE_DRIVE_CACHE" ]
  [ "$(google__drive__business_drive "$OPTS")" = "0ADTr" ]
  [ "$(requests_after_token | wc -l)" -eq 2 ]
}

@test "google__drive__business_drive: the options' business_drive wins over the environment" {
  http_mock_enqueue "$DRIVES"
  [ "$(google__drive__business_drive "$(@set "$OPTS" '.business_drive' archive)")" = "0AXyz" ]
}

@test "google__drive__business_drive: refused when no name is given, when none carries it, and when two do" {
  unset GOOGLE_BUSINESS_DRIVE
  run google__drive__business_drive "$OPTS"
  assert_failure
  assert_output --partial "GOOGLE_BUSINESS_DRIVE is not set"
  export GOOGLE_BUSINESS_DRIVE="nope"
  http_mock_enqueue "$DRIVES"
  run google__drive__business_drive "$OPTS"
  assert_failure
  assert_output --partial "no shared drive named 'nope'"
  export GOOGLE_BUSINESS_DRIVE="twins"
  http_mock_enqueue '{"drives":[{"id":"0A1","name":"twins"},{"id":"0A2","name":"twins"}]}'
  run google__drive__business_drive "$OPTS"
  assert_failure
  assert_output --partial "2 shared drives are named 'twins'"
}
