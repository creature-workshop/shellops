#!/usr/bin/env bats
# Covers lib/google/drive/folders.sh: the create as a folder under its
# parent, the children listed through search, rename, move and trash as a
# file's, ensure's three paths, and a path walked one lookup per segment
# with a missing or doubled segment refused. Every request goes to the
# http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/folders.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  FIELDS="$(google__fields "$SHELLOPS_DIR/lib/google/drive/file.fields")"
  FILES_URL="https://www.googleapis.com/drive/v3/files"
  FOLDER_MIME="application/vnd.google-apps.folder"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# The body of request $1, counting the token mint as 1.
body() {
  http_mock_body_log | sed -n "$(( $1 + 1 ))p"
}

@test "google__drive__create_folder: a metadata-only POST of the folder type under its parent, printing the folder" {
  http_mock_enqueue '{"id":"1Fld","name":"2026 Q4","mimeType":"application/vnd.google-apps.folder"}'
  run google__drive__create_folder "2026 Q4" 1M3D "$OPTS"
  assert_success
  [ "$(@get "$output" '.id')" = "1Fld" ]
  [ "$(requests_after_token)" = "POST $FILES_URL?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(body 1)" = "{\"name\":\"2026 Q4\",\"mimeType\":\"$FOLDER_MIME\",\"parents\":[\"1M3D\"]}" ]
}

@test "google__drive__list_children: a search for the parent, trashed ones out" {
  http_mock_enqueue '{"files":[{"id":"1OtM","name":"Job Targets"}]}'
  run google__drive__list_children 1M3D "$OPTS"
  assert_success
  [ "$(@pluck "$output" '.id')" = '["1OtM"]' ]
  [ "$(requests_after_token)" = "GET $FILES_URL?corpora=allDrives&q='1M3D' in parents and trashed = false&fields=nextPageToken,files($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
}

@test "google__drive__rename_folder, google__drive__move_folder and google__drive__trash_folder: a file's rename, a move out of the current parent, and a trash" {
  http_mock_enqueue '{"id":"1Fld","name":"2026 Q4 (closed)"}'
  http_mock_enqueue '{"id":"1Fld","parents":["1Old"]}'
  http_mock_enqueue '{"id":"1Fld"}'
  http_mock_enqueue '{"id":"1Fld"}'
  google__drive__rename_folder 1Fld "2026 Q4 (closed)" "$OPTS" > /dev/null
  google__drive__move_folder 1Fld 1New "$OPTS" > /dev/null
  google__drive__trash_folder 1Fld "$OPTS" > /dev/null
  [ "$(body 1)" = '{"name":"2026 Q4 (closed)"}' ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $FILES_URL/1Fld?fields=id,parents&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 3p)" = "PATCH $FILES_URL/1Fld?fields=$FIELDS&addParents=1New&removeParents=1Old&supportsAllDrives=true" ]
  [ "$(body 4)" = '{"trashed":true}' ]
}

@test "google__drive__ensure_folder: the id of the folder that exists, the id of one made when missing, and two refused" {
  http_mock_enqueue '{"files":[{"id":"1Fld","name":"2026 Q4"}]}'
  http_mock_enqueue '{"files":[]}'
  http_mock_enqueue '{"id":"1New","name":"2026 Q4"}'
  http_mock_enqueue '{"files":[{"id":"1A"},{"id":"1B"}]}'
  [ "$(google__drive__ensure_folder 1M3D "2026 Q4" "$OPTS")" = "1Fld" ]
  [ "$(google__drive__ensure_folder 1M3D "2026 Q4" "$OPTS")" = "1New" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $FILES_URL?corpora=allDrives&q=name = '2026 Q4' and mimeType = '$FOLDER_MIME' and '1M3D' in parents and trashed = false&fields=nextPageToken,files($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 3p)" = "POST $FILES_URL?fields=$FIELDS&supportsAllDrives=true" ]
  run google__drive__ensure_folder 1M3D "2026 Q4" "$OPTS"
  assert_failure
  assert_output --partial "2 folders named '2026 Q4' under 1M3D"
}

@test "google__drive__resolve_path: one lookup per segment from the drive's root, each under the one before, and the root for an empty path" {
  http_mock_enqueue '{"files":[{"id":"1M3D","name":"business-development"}]}'
  http_mock_enqueue '{"files":[{"id":"1OtM","name":"Job Targets (BIZ-29)"}]}'
  [ "$(google__drive__resolve_path 0ADTr "business-development/Job Targets (BIZ-29)" "$OPTS")" = "1OtM" ]
  [ "$(google__drive__resolve_path 0ADTr "" "$OPTS")" = "0ADTr" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $FILES_URL?corpora=drive&driveId=0ADTr&q=name = 'business-development' and '0ADTr' in parents and trashed = false&fields=nextPageToken,files($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $FILES_URL?corpora=drive&driveId=0ADTr&q=name = 'Job Targets (BIZ-29)' and '1M3D' in parents and trashed = false&fields=nextPageToken,files($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | wc -l)" -eq 2 ]
}

@test "google__drive__resolve_path: a segment naming nothing, or two things, is refused by name rather than guessed" {
  http_mock_enqueue '{"files":[]}'
  http_mock_enqueue '{"files":[{"id":"1A","name":"dup"},{"id":"1B","name":"dup"}]}'
  run google__drive__resolve_path 0ADTr "nowhere/at all" "$OPTS"
  assert_failure
  assert_output --partial "nothing matches name = 'nowhere'"
  run google__drive__resolve_path 0ADTr "dup" "$OPTS"
  assert_failure
  assert_output --partial "2 files match name = 'dup'"
}
