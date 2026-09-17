#!/usr/bin/env bats
# Covers what lib/http keeps of a failed request. curl is a stub that answers
# with a fixed status and body, the way the real one prints them for -w.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/http/api.sh"
  __http_api__RETRIES=1
  __http_api__COOLDOWN_SECS=0
  curl() { printf '{"error":"invalid_grant","error_description":"Invalid JWT Signature."}\n400'; }
}

@test "http_last_body: holds the body of a non-2xx answer for the caller that ran the request in its own shell" {
  if http_post "https://example.test/token" "grant_type=x" > "$BATS_TEST_TMPDIR/out" 2>/dev/null; then
    fail "a 400 should fail the request"
  fi
  [ "$(@get "$(http_last_body)" '.error_description')" = "Invalid JWT Signature." ]
  [ ! -s "$BATS_TEST_TMPDIR/out" ]
}

@test "http_last_body: is empty again once a request succeeds" {
  http_post "https://example.test/token" "x" > /dev/null 2>&1 || true
  curl() { printf '{"ok":true}\n200'; }
  http_get "https://example.test/ok" > /dev/null
  [ -z "$(http_last_body)" ]
}

@test "http_last_status: holds the status of a non-2xx answer, and is empty again once a request succeeds" {
  http_post "https://example.test/token" "x" > /dev/null 2>&1 || true
  [ "$(http_last_status)" = "400" ]
  curl() { printf '{"ok":true}\n200'; }
  http_get "https://example.test/ok" > /dev/null
  [ -z "$(http_last_status)" ]
}

@test "http_upload: sends the method the options name, POST when they name none" {
  curl() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"; printf '{"ok":true}\n200'; }
  printf 'a,b\n' > "$BATS_TEST_TMPDIR/body.csv"
  http_upload "https://example.test/files" "$BATS_TEST_TMPDIR/body.csv" "$(@obj '.upload_mode' 'binary' '.method' 'PATCH' '.content_type' 'text/csv')" > /dev/null
  http_upload "https://example.test/files" "$BATS_TEST_TMPDIR/body.csv" "$(@obj '.upload_mode' 'binary')" > /dev/null
  grep -q -- '-X PATCH .*Content-Type: text/csv' "$BATS_TEST_TMPDIR/argv"
  grep -q -- '-X POST ' "$BATS_TEST_TMPDIR/argv"
}

@test "http_request: the options' further headers reach curl, and naming none adds nothing" {
  curl() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"; printf '{"ok":true}\n200'; }
  http_get "https://example.test/models" "$(@obj '.headers' "$(@obj '."x-api-key"' 'k' '."anthropic-version"' '2023-06-01')")" > /dev/null
  http_get "https://example.test/plain" > /dev/null
  assert_equal "$(grep -c -- '-H x-api-key: k' "$BATS_TEST_TMPDIR/argv")" "1"
  assert_equal "$(grep -c -- '-H anthropic-version: 2023-06-01' "$BATS_TEST_TMPDIR/argv")" "1"
  assert_equal "$(grep -c -- '-H' "$BATS_TEST_TMPDIR/argv")" "2"
}

@test "http_request: curl's 000 is no status, so a connection failure retries and reports curl's reason" {
  __http_api__RETRIES=2
  curl() {
    printf 'curl: (7) Failed to connect to example.test port 443\n' >&2
    printf '\n000'
    printf 'x\n' >> "$BATS_TEST_TMPDIR/attempts"
  }
  run http_get "https://example.test/down"
  assert_failure
  [ "$(wc -l < "$BATS_TEST_TMPDIR/attempts")" -eq 2 ]
  assert_output --partial "failed after retries (curl: curl: (7) Failed to connect to example.test port 443)"
  refute_output --partial "last status 000"

  http_get "https://example.test/down" > /dev/null 2>&1 || true
  [ -z "$(http_last_status)" ]
}

@test "http_request: the request path is clean under set -u" {
  curl() { printf '{"ok":true}\n200'; }
  export -f curl
  run bash -uc 'source "$SHELLOPS_DIR/lib/structs/api.sh"; source "$SHELLOPS_DIR/lib/http/api.sh"; http_post "https://example.test/ok" "{}" "$(@obj ".auth" "Bearer t")"'
  assert_success
  assert_output '{"ok":true}'
}

@test "http_query_string and http_query_decode: an object becomes an encoded query string, and back" {
  query="$(@obj '.q' "name = 'a b'" '.fields' 'id,name' '.pageSize' 100)"
  encoded="$(http_query_string "$query")"
  [ "$encoded" = "q=name%20%3D%20%27a%20b%27&fields=id%2Cname&pageSize=100" ]
  [ "$(http_query_decode "$encoded")" = "q=name = 'a b'&fields=id,name&pageSize=100" ]
}

@test "http_query_string: an array value repeats its key once per element" {
  [ "$(http_query_string "$(@obj '.ranges' "$(@arr "'Roles'!A1:B2" "'Over cap'!A1")" '.valueRenderOption' 'UNFORMATTED_VALUE')")" = "ranges=%27Roles%27%21A1%3AB2&ranges=%27Over%20cap%27%21A1&valueRenderOption=UNFORMATTED_VALUE" ]
}

@test "http_encode: percent-encodes one URL component, the sub-delims ! * ' ( ) included, and http_query_decode reads it back" {
  [ "$(http_encode "'Over cap'!A1:Y")" = "%27Over%20cap%27%21A1%3AY" ]
  [ "$(http_encode "a*(b)")" = "a%2A%28b%29" ]
  [ "$(http_query_decode "$(http_encode "'Over cap'!A1:Y")")" = "'Over cap'!A1:Y" ]
}

@test "http_query_decode: leaves a string with no escapes alone, and decodes every escape in one" {
  [ "$(http_query_decode 'fields=id,name')" = "fields=id,name" ]
  [ "$(http_query_decode '%48%65%6C%6c%6F')" = "Hello" ]
}
