#!/usr/bin/env bats
# Covers lib/google/drive/api.sh: the request each file verb puts on the wire,
# the multipart body of a create byte for byte, and the content type a local
# file is uploaded as. Every request goes to the http mock; downloads go to a
# stub that records the URL it was given.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  FIXTURES="$SHELLOPS_DIR/lib/google/drive/fixtures"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
}

# The request log without the token mint that opens every test.
requests_after_token() {
  http_mock_request_log | tail -n +2
}

@test "google__drive__content_type: by extension, case-insensitive, octet-stream for the rest" {
  [ "$(google__drive__content_type job_targets.csv)" = "text/csv" ]
  [ "$(google__drive__content_type /tmp/Report.PDF)" = "application/pdf" ]
  [ "$(google__drive__content_type book.xlsx)" = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" ]
  [ "$(google__drive__content_type archive.bin)" = "application/octet-stream" ]
  [ "$(google__drive__content_type Makefile)" = "application/octet-stream" ]
}

@test "google__drive__create_file: a multipart upload into the parent, converted to a Sheet, matching the fixture byte for byte" {
  http_mock_enqueue '{"id":"1OtM","name":"job_targets.csv","mimeType":"application/vnd.google-apps.spreadsheet"}'
  run google__drive__create_file "$FIXTURES/job_targets.csv" "$(@obj '.parents' "$(@arr 1Folder)" '.mimeType' "$DRIVE_SPREADSHEET_MIME")" "$OPTS"
  assert_success
  [ "$(@get "$output" '.id')" = "1OtM" ]
  [ "$(requests_after_token)" = "POST https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id%2Cname%2CmimeType%2CmodifiedTime%2CwebViewLink&supportsAllDrives=true" ]
  cmp "$(http_mock_last_upload)" "$FIXTURES/create.multipart"
}

@test "google__drive__create_file: the multipart body is typed with its boundary, and a given name wins over the file's" {
  http_mock_enqueue '{"id":"1OtM"}'
  google__drive__create_file "$FIXTURES/job_targets.csv" "$(@obj '.name' 'Job Targets (BIZ-29)')" "$OPTS" > /dev/null
  grep -q '"name":"Job Targets (BIZ-29)"' "$(http_mock_last_upload)"
  base="$(google__new_google_request POST upload files)"
  request="$(@set "$base" '.body_file' x '.content_type' "multipart/related; boundary=$__google__drive__BOUNDARY")"
  opts="$(__google__http_opts "$request" "$OPTS")"
  [ "$(@get "$opts" '.content_type')" = "multipart/related; boundary=shellops_google_drive_multipart" ]
}

@test "google__drive__create_native: a Google type made under its parent in one metadata request, with no bytes" {
  http_mock_enqueue '{"id":"19wK","name":"Pipeline Outreach (BIZ-18)","mimeType":"application/vnd.google-apps.spreadsheet"}'
  made="$(google__drive__create_native "Pipeline Outreach (BIZ-18)" "$DRIVE_SPREADSHEET_MIME" 1M3D "$OPTS")"
  [ "$(@get "$made" '.id')" = 19wK ]
  [ "$(requests_after_token)" = "POST https://www.googleapis.com/drive/v3/files?fields=id%2Cname%2CmimeType%2CmodifiedTime%2CwebViewLink&supportsAllDrives=true" ]
  [ "$(http_mock_body_log | sed -n 2p)" = '{"name":"Pipeline Outreach (BIZ-18)","mimeType":"application/vnd.google-apps.spreadsheet","parents":["1M3D"]}' ]
}

@test "google__drive__get_file: asks for the default fields, or the ones the options name" {
  http_mock_enqueue '{"id":"1OtM","name":"Job Targets"}'
  http_mock_enqueue '{"id":"1OtM","parents":["1Folder"]}'
  default_fields="$(google__drive__get_file 1OtM "$OPTS")"
  [ "$(@get "$default_fields" '.name')" = "Job Targets" ]
  chosen_fields="$(google__drive__get_file 1OtM "$(@set "$OPTS" '.fields' 'id,parents')")"
  [ "$(@get "$chosen_fields" '.parents[0]')" = "1Folder" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname%2CmimeType%2CmodifiedTime%2CwebViewLink&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cparents&supportsAllDrives=true" ]
}

@test "google__drive__update_file_content: a media PATCH of the file's bytes under its content type, keeping the id" {
  http_mock_enqueue '{"id":"1OtM","modifiedTime":"2026-09-09T16:00:00.000Z"}'
  run google__drive__update_file_content 1OtM "$FIXTURES/job_targets.csv" "$OPTS"
  assert_success
  [ "$(@get "$output" '.id')" = "1OtM" ]
  [ "$(requests_after_token)" = "PATCH https://www.googleapis.com/upload/drive/v3/files/1OtM?uploadType=media&fields=id%2Cname%2CmimeType%2CmodifiedTime%2CwebViewLink&supportsAllDrives=true" ]
  cmp "$(http_mock_last_upload)" "$FIXTURES/job_targets.csv"
  base="$(google__new_google_request PATCH upload files/1OtM)"
  type="$(google__drive__content_type "$FIXTURES/job_targets.csv")"
  request="$(@set "$base" '.body_file' "$FIXTURES/job_targets.csv" '.content_type' "$type")"
  opts="$(__google__http_opts "$request" "$OPTS")"
  [ "$(@get "$opts" '.content_type')" = "text/csv" ]
}

@test "google__drive__update_file: renames in the body and moves through addParents and removeParents in the query" {
  http_mock_enqueue '{"id":"1OtM","name":"Job Targets (BIZ-29)"}'
  run google__drive__update_file 1OtM "$(@obj '.name' 'Job Targets (BIZ-29)' '.addParents' 1New '.removeParents' 1Old)" "$OPTS"
  assert_success
  [ "$(requests_after_token)" = "PATCH https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname%2CmimeType%2CmodifiedTime%2CwebViewLink&addParents=1New&removeParents=1Old&supportsAllDrives=true" ]
  [ "$(http_mock_body_log | sed -n 2p)" = '{"name":"Job Targets (BIZ-29)"}' ]
}

@test "google__drive__trash_file and google__drive__restore_file: a PATCH of trashed each way, the reversible removal and its inverse" {
  http_mock_enqueue '{"id":"1OtM"}'
  http_mock_enqueue '{"id":"1OtM"}'
  google__drive__trash_file 1OtM "$OPTS" > /dev/null
  google__drive__restore_file 1OtM "$OPTS" > /dev/null
  [ "$(http_mock_body_log | sed -n 2p)" = '{"trashed":true}' ]
  [ "$(http_mock_body_log | sed -n 3p)" = '{"trashed":false}' ]
  [ "$(requests_after_token | sed -n 1p)" = "PATCH https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname%2CmimeType%2CmodifiedTime%2CwebViewLink&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "PATCH https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname%2CmimeType%2CmodifiedTime%2CwebViewLink&supportsAllDrives=true" ]
  run ! command -v drive_delete_file
}

@test "google__drive__download_file: bytes through http__download, alt=media, with the bearer" {
  http__download() { printf '%s\n%s\n' "$1" "$(@get "$3" '.auth')" > "$2"; }
  google__drive__download_file 1OtM "$BATS_TEST_TMPDIR/bytes" "$OPTS"
  [ "$(sed -n 1p "$BATS_TEST_TMPDIR/bytes")" = "https://www.googleapis.com/drive/v3/files/1OtM?alt=media&supportsAllDrives=true" ]
  [ "$(sed -n 2p "$BATS_TEST_TMPDIR/bytes")" = "Bearer ya29.test" ]
}
