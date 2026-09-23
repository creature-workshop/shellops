#!/usr/bin/env bats
# Covers lib/google/drive/search.sh: the query composed from each criterion
# with its quoting, the corpus a drive_id narrows to, the fields a search
# asks for, the pages joined, and the one-match wrapper's refusals. Every
# request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/search.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/drive/file.fields")"
  FILES_URL="https://www.googleapis.com/drive/v3/files"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

@test "google__drive__search_query: every criterion becomes a clause, trashed files stay out unless asked for" {
  [ "$(google__drive__search_query "$(@obj '.name' 'Job Targets (BIZ-29)' '.parent' 1M3D)")" = "name = 'Job Targets (BIZ-29)' and '1M3D' in parents and trashed = false" ]
  [ "$(google__drive__search_query "$(@obj '.name_contains' Targets '.mime_type' application/vnd.google-apps.spreadsheet '.modified_after' 2026-09-01T00:00:00Z '.full_text' Acme '.trashed' true)")" = "name contains 'Targets' and mimeType = 'application/vnd.google-apps.spreadsheet' and modifiedTime > '2026-09-01T00:00:00Z' and fullText contains 'Acme' and trashed = true" ]
  [ "$(google__drive__search_query "$(@obj)")" = "trashed = false" ]
}

@test "google__drive__search_query: an apostrophe and a backslash in a value are escaped the way Drive reads them" {
  [ "$(google__drive__search_query "$(@obj '.name' "Q3 '26 \\ notes")")" = "name = 'Q3 \\'26 \\\\ notes' and trashed = false" ]
}

@test "google__drive__search: one listing across every drive under the file fields, pages joined" {
  http_mock_enqueue '{"files":[{"id":"1OtM","name":"Job Targets (BIZ-29)"}],"nextPageToken":"p2"}'
  http_mock_enqueue '{"files":[{"id":"1PqR","name":"Job Targets (BIZ-29) v2"}]}'
  run google__drive__search "$(@obj '.name_contains' 'Job Targets' '.parent' 1M3D)" "$OPTS"
  assert_success
  [ "$(@pluck "$output" '.id')" = '["1OtM","1PqR"]' ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $FILES_URL?corpora=allDrives&q=name contains 'Job Targets' and '1M3D' in parents and trashed = false&fields=nextPageToken,files($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $FILES_URL?corpora=allDrives&q=name contains 'Job Targets' and '1M3D' in parents and trashed = false&fields=nextPageToken,files($FIELDS)&includeItemsFromAllDrives=true&pageToken=p2&supportsAllDrives=true" ]
}

@test "google__drive__search: a drive_id narrows the corpus to that shared drive, and the options' fields win" {
  http_mock_enqueue '{"files":[]}'
  run google__drive__search "$(@obj '.name' Roles '.drive_id' 0ADTr)" "$(@set "$OPTS" '.fields' 'id,parents')"
  assert_success
  [ "$(@compact "$output")" = "[]" ]
  [ "$(requests_after_token)" = "GET $FILES_URL?corpora=drive&driveId=0ADTr&q=name = 'Roles' and trashed = false&fields=nextPageToken,files(id,parents)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
}

@test "google__drive__find_one: the one match, and a refusal naming the query on none or several" {
  http_mock_enqueue '{"files":[{"id":"1OtM","name":"Roles"}]}'
  http_mock_enqueue '{"files":[]}'
  http_mock_enqueue '{"files":[{"id":"1OtM"},{"id":"1PqR"}]}'
  found="$(google__drive__find_one "$(@obj '.name' Roles)" "$OPTS")"
  [ "$(@get "$found" '.id')" = "1OtM" ]
  run google__drive__find_one "$(@obj '.name' Roles)" "$OPTS"
  assert_failure
  assert_output --partial "nothing matches name = 'Roles' and trashed = false"
  run google__drive__find_one "$(@obj '.name' Roles)" "$OPTS"
  assert_failure
  assert_output --partial "2 files match name = 'Roles' and trashed = false; expected one"
}
