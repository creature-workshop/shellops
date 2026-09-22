#!/usr/bin/env bats
# Covers lib/google/drive/export.sh: an export and the PDF spelling as
# downloads by MIME type with the bearer, the formats a file exports to
# from its export links, and a refused export explained through a second
# request: the 10 MB cap named with what to do instead, any other reason
# as Google gave it.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/drive/export.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
}

# The request log without the token mint that opens every test.
requests_after_token() {
  http_mock_request_log | tail -n +2
}

# A download that writes its URL and bearer where the bytes would go.
download_records_url() {
  http__download() { printf '%s\n%s\n' "$1" "$(@get "$3" '.auth')" > "$2"; }
}

# A download Google refuses, which is all http__download can say.
download_refused() {
  http__download() { return 1; }
}

@test "google__drive__export_file and google__drive__export_pdf: an export by MIME type through http__download, with the bearer" {
  download_records_url
  google__drive__export_file 1OtM text/csv "$BATS_TEST_TMPDIR/export.csv" "$OPTS"
  google__drive__export_pdf 1Doc "$BATS_TEST_TMPDIR/proposal.pdf" "$OPTS"
  [ "$(sed -n 1p "$BATS_TEST_TMPDIR/export.csv")" = "https://www.googleapis.com/drive/v3/files/1OtM/export?mimeType=text%2Fcsv&supportsAllDrives=true" ]
  [ "$(sed -n 2p "$BATS_TEST_TMPDIR/export.csv")" = "Bearer ya29.test" ]
  [ "$(sed -n 1p "$BATS_TEST_TMPDIR/proposal.pdf")" = "https://www.googleapis.com/drive/v3/files/1Doc/export?mimeType=application%2Fpdf&supportsAllDrives=true" ]
}

@test "google__drive__export_formats: the export links' MIME types, none for a file with bytes of its own" {
  http_mock_enqueue '{"exportLinks":{"text/csv":"https://docs.google.com/spreadsheets/export?id=1OtM&exportFormat=csv","application/pdf":"https://docs.google.com/spreadsheets/export?id=1OtM&exportFormat=pdf"}}'
  http_mock_enqueue '{"id":"1Bin"}'
  [ "$(google__drive__export_formats 1OtM "$OPTS")" = '["application/pdf","text/csv"]' ]
  [ "$(google__drive__export_formats 1Bin "$OPTS")" = '[]' ]
  [ "$(requests_after_token | sed -n 1p)" = "GET https://www.googleapis.com/drive/v3/files/1OtM?fields=exportLinks&supportsAllDrives=true" ]
}

@test "google__drive__export_file: past the cap, the refusal names 10 MB and the range verbs, read from a second request's envelope" {
  download_refused
  http_mock_enqueue_error 403 '{"error":{"errors":[{"domain":"global","reason":"exportSizeLimitExceeded","message":"This file is too large to be exported."}],"code":403,"message":"This file is too large to be exported."}}'
  run google__drive__export_file 1OtM text/csv "$BATS_TEST_TMPDIR/export.csv" "$OPTS"
  assert_failure
  assert_output --partial "past Google's 10 MB export cap"
  assert_output --partial "range verbs"
  [ "$(requests_after_token | sed -n 1p)" = "GET https://www.googleapis.com/drive/v3/files/1OtM/export?mimeType=text%2Fcsv&supportsAllDrives=true" ]
}

@test "google__drive__export_file: any other refusal carries Google's reason" {
  download_refused
  http_mock_enqueue_error 403 '{"error":{"errors":[{"domain":"global","reason":"fileNotExportable","message":"Export only supports Google Docs."}],"code":403,"message":"Export only supports Google Docs."}}'
  run google__drive__export_file 1Fold text/csv "$BATS_TEST_TMPDIR/export.csv" "$OPTS"
  assert_failure
  assert_output --partial "export of 1Fold as text/csv refused: fileNotExportable"
  refute_output --partial "10 MB"
}
