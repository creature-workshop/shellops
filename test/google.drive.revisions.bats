#!/usr/bin/env bats
# Covers lib/google/drive/revisions.sh: the listing's pages joined and one
# revision read under the revision fields, a revision kept by a PATCH of
# keepForever, a past version exported through the link the revision
# offers for the format and refused for one it does not, and the delete
# that is absent on purpose. Every request goes to the http mock;
# downloads go to a stub that records the URL it was given.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/revisions.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  REVISIONS_URL="https://www.googleapis.com/drive/v3/files/1OtM/revisions"
  FIELDS="id,modifiedTime,lastModifyingUser(displayName,emailAddress),keepForever,size,mimeType,originalFilename"
  LINK="https://docs.google.com/spreadsheets/export?id=1OtM&revision=3&exportFormat=csv"
}

# The requests after the token mint that opens every test, decoded.
requests_after_token() {
  http__query_decode "$(http_mock_request_log | tail -n +2)"
}

# A download that writes its URL and bearer where the bytes would go.
download_records_url() {
  http__download() { printf '%s\n%s\n' "$1" "$(@get "$3" '.auth')" > "$2"; }
}

@test "google__drive__list_revisions and google__drive__get_revision: the pages joined oldest first, and one revision, under the revision fields" {
  http_mock_enqueue '{"revisions":[{"id":"1","modifiedTime":"2026-09-02T09:00:00.000Z","keepForever":false}],"nextPageToken":"p2"}'
  http_mock_enqueue '{"revisions":[{"id":"2","modifiedTime":"2026-09-09T09:00:00.000Z","keepForever":false}]}'
  http_mock_enqueue '{"id":"2","modifiedTime":"2026-09-09T09:00:00.000Z","keepForever":false}'
  listed="$(google__drive__list_revisions 1OtM "$OPTS")"
  [ "$(@pluck "$listed" '.id')" = '["1","2"]' ]
  one="$(google__drive__get_revision 1OtM 2 "$OPTS")"
  [ "$(@get "$one" '.modifiedTime')" = "2026-09-09T09:00:00.000Z" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $REVISIONS_URL?fields=nextPageToken,revisions($FIELDS)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET $REVISIONS_URL?fields=nextPageToken,revisions($FIELDS)&includeItemsFromAllDrives=true&pageToken=p2&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 3p)" = "GET $REVISIONS_URL/2?fields=$FIELDS&supportsAllDrives=true" ]
}

@test "google__drive__keep_revision: a PATCH of keepForever, printing the revision" {
  http_mock_enqueue '{"id":"3","keepForever":true}'
  kept="$(google__drive__keep_revision 1OtM 3 "$OPTS")"
  [ "$(@get "$kept" '.keepForever')" = true ]
  [ "$(requests_after_token)" = "PATCH $REVISIONS_URL/3?fields=$FIELDS&supportsAllDrives=true" ]
  [ "$(http_mock_body_log | sed -n 2p)" = '{"keepForever":true}' ]
}

@test "google__drive__export_revision: the revision's link for the format through http__download with the bearer, and a format it lacks refused before any download" {
  download_records_url
  http_mock_enqueue "{\"exportLinks\":{\"text/csv\":\"$LINK\"}}"
  http_mock_enqueue "{\"exportLinks\":{\"text/csv\":\"$LINK\"}}"
  google__drive__export_revision 1OtM 3 text/csv "$BATS_TEST_TMPDIR/week_ago.csv" "$OPTS"
  [ "$(sed -n 1p "$BATS_TEST_TMPDIR/week_ago.csv")" = "$LINK" ]
  [ "$(sed -n 2p "$BATS_TEST_TMPDIR/week_ago.csv")" = "Bearer ya29.test" ]
  [ "$(requests_after_token | sed -n 1p)" = "GET $REVISIONS_URL/3?fields=exportLinks&supportsAllDrives=true" ]
  run google__drive__export_revision 1OtM 3 application/pdf "$BATS_TEST_TMPDIR/week_ago.pdf" "$OPTS"
  assert_failure
  assert_output --partial "revision 3 of 1OtM exports to nothing as application/pdf"
  [ ! -e "$BATS_TEST_TMPDIR/week_ago.pdf" ]
}

@test "drive_delete_revision: absent, since a deleted revision has no trash to come back from" {
  run ! command -v drive_delete_revision
}
