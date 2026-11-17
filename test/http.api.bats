#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# Covers what lib/http keeps of a failed request. curl is a stub that answers
# with a fixed status and body, the way the real one prints them for -w.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/http/api.sh"
  __http__RETRIES=1
  __http__COOLDOWN_SECS=0
  curl() { printf '{"error":"invalid_grant","error_description":"Invalid JWT Signature."}\n400'; }
}

@test "http__last_body: holds the body of a non-2xx answer for the caller that ran the request in its own shell" {
  if http__post "https://example.test/token" "grant_type=x" > "$BATS_TEST_TMPDIR/out" 2>/dev/null; then
    fail "a 400 should fail the request"
  fi
  @get error_description "$(http__last_body)" '.error_description'
  [ "$error_description" = "Invalid JWT Signature." ]
  [ ! -s "$BATS_TEST_TMPDIR/out" ]
}

@test "http__last_body: is empty again once a request succeeds" {
  http__post "https://example.test/token" "x" > /dev/null 2>&1 || true
  curl() { printf '{"ok":true}\n200'; }
  http__get "https://example.test/ok" > /dev/null
  [ -z "$(http__last_body)" ]
}

@test "http__last_status: holds the status of a non-2xx answer, and is empty again once a request succeeds" {
  http__post "https://example.test/token" "x" > /dev/null 2>&1 || true
  [ "$(http__last_status)" = "400" ]
  curl() { printf '{"ok":true}\n200'; }
  http__get "https://example.test/ok" > /dev/null
  [ -z "$(http__last_status)" ]
}

@test "http__upload: sends the method the options name, POST when they name none" {
  curl() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"; printf '{"ok":true}\n200'; }
  printf 'a,b\n' > "$BATS_TEST_TMPDIR/body.csv"
  @obj paths '.upload_mode' 'binary' '.method' 'PATCH' '.content_type' 'text/csv'
  http__upload "https://example.test/files" "$BATS_TEST_TMPDIR/body.csv" "$paths" > /dev/null
  @obj upload_mode '.upload_mode' 'binary'
  http__upload "https://example.test/files" "$BATS_TEST_TMPDIR/body.csv" "$upload_mode" > /dev/null
  grep -q -- '-X PATCH .*Content-Type: text/csv' "$BATS_TEST_TMPDIR/argv"
  grep -q -- '-X POST ' "$BATS_TEST_TMPDIR/argv"
}

@test "http__request: a struct body goes on the wire as JSON whatever the backend holds, and any other body as written" {
  curl() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"; printf '{"ok":true}\n200'; }
  @obj a '.a' 1
  http__post "https://example.test/x" "$a" > /dev/null
  http__post "https://example.test/x" "grant_type=x" > /dev/null
  grep -q -- '--data {' "$BATS_TEST_TMPDIR/argv"
  grep -q '"a": 1' "$BATS_TEST_TMPDIR/argv"
  grep -q -- '--data grant_type=x' "$BATS_TEST_TMPDIR/argv"
}

@test "http__request: the options' further headers reach curl, and naming none adds nothing" {
  curl() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"; printf '{"ok":true}\n200'; }
  @obj headers '."x-api-key"' 'k' '."anthropic-version"' '2023-06-01'
  @obj first '.headers' "$headers"
  http__get "https://example.test/models" "$first" > /dev/null
  http__get "https://example.test/plain" > /dev/null
  assert_equal "$(grep -c -- '-H x-api-key: k' "$BATS_TEST_TMPDIR/argv")" "1"
  assert_equal "$(grep -c -- '-H anthropic-version: 2023-06-01' "$BATS_TEST_TMPDIR/argv")" "1"
  assert_equal "$(grep -c -- '-H' "$BATS_TEST_TMPDIR/argv")" "2"
}

@test "http__request: curl's 000 is no status, so a connection failure retries and reports curl's reason" {
  __http__RETRIES=2
  curl() {
    printf 'curl: (7) Failed to connect to example.test port 443\n' >&2
    printf '\n000'
    printf 'x\n' >> "$BATS_TEST_TMPDIR/attempts"
  }
  run http__get "https://example.test/down"
  assert_failure
  [ "$(wc -l < "$BATS_TEST_TMPDIR/attempts")" -eq 2 ]
  assert_output --partial "failed after retries (curl: curl: (7) Failed to connect to example.test port 443)"
  refute_output --partial "last status 000"

  http__get "https://example.test/down" > /dev/null 2>&1 || true
  [ -z "$(http__last_status)" ]
}

@test "http__request: the request path is clean under set -u" {
  curl() { printf '{"ok":true}\n200'; }
  export -f curl
  run bash -uc 'source "$SHELLOPS_DIR/lib/structs/api.sh"; source "$SHELLOPS_DIR/lib/http/api.sh"; @obj options ".auth" "Bearer t"; http__post "https://example.test/ok" "{}" "$options"'
  assert_success
  assert_struct '{"ok":true}'
}

@test "http__query_string and http__query_decode: an object becomes an encoded query string, and back" {
  @obj query '.q' "name = 'a b'" '.fields' 'id,name' '.pageSize' 100
  encoded="$(http__query_string "$query")"
  [ "$encoded" = "q=name%20%3D%20%27a%20b%27&fields=id%2Cname&pageSize=100" ]
  [ "$(http__query_decode "$encoded")" = "q=name = 'a b'&fields=id,name&pageSize=100" ]
}

@test "http__query_string: an array value repeats its key once per element" {
  @arr first "'Roles'!A1:B2" "'Over cap'!A1"
  @obj second '.ranges' "$first" '.valueRenderOption' 'UNFORMATTED_VALUE'
  [ "$(http__query_string "$second")" = "ranges=%27Roles%27%21A1%3AB2&ranges=%27Over%20cap%27%21A1&valueRenderOption=UNFORMATTED_VALUE" ]
}

@test "http__encode: percent-encodes one URL component, the sub-delims ! * ' ( ) included, and http__query_decode reads it back" {
  [ "$(http__encode "'Over cap'!A1:Y")" = "%27Over%20cap%27%21A1%3AY" ]
  [ "$(http__encode "a*(b)")" = "a%2A%28b%29" ]
  [ "$(http__query_decode "$(http__encode "'Over cap'!A1:Y")")" = "'Over cap'!A1:Y" ]
}

@test "http__query_decode: leaves a string with no escapes alone, and decodes every escape in one" {
  [ "$(http__query_decode 'fields=id,name')" = "fields=id,name" ]
  [ "$(http__query_decode '%48%65%6C%6c%6F')" = "Hello" ]
}

@test "http__download_url: a github.com download goes to the mirror's root with its path kept, and GitHub's other download hosts go under a path named after the host" {
  export OPS_DOWNLOAD_MIRROR="http://cache.ci.svc/"
  [ "$(http__download_url "https://github.com/o/r/releases/download/v1/a.tgz")" = "http://cache.ci.svc/o/r/releases/download/v1/a.tgz" ]
  [ "$(http__download_url "https://objects.githubusercontent.com/x/y?token=z")" = "http://cache.ci.svc/objects.githubusercontent.com/x/y?token=z" ]
  [ "$(http__download_url "https://raw.githubusercontent.com/o/r/main/f.sh")" = "http://cache.ci.svc/raw.githubusercontent.com/o/r/main/f.sh" ]
}

@test "http__download_url: a download from any other host, and every download while the mirror is unset, keeps its URL" {
  export OPS_DOWNLOAD_MIRROR="http://cache.ci.svc"
  [ "$(http__download_url "https://go.dev/dl/go1.25.tar.gz")" = "https://go.dev/dl/go1.25.tar.gz" ]
  [ "$(http__download_url "https://api.github.com/repos/o/r")" = "https://api.github.com/repos/o/r" ]
  unset OPS_DOWNLOAD_MIRROR
  [ "$(http__download_url "https://github.com/o/r/releases/download/v1/a.tgz")" = "https://github.com/o/r/releases/download/v1/a.tgz" ]
}

@test "http__download_auth: a github.com download carries GITHUB_TOKEN in GitHub's token scheme, and nothing without the variable or off github.com" {
  export GITHUB_TOKEN="t0k"
  [ "$(http__download_auth "https://github.com/o/r/releases/download/v1/a.tgz")" = "token t0k" ]
  [ -z "$(http__download_auth "https://go.dev/dl/go1.25.tar.gz")" ]
  [ -z "$(http__download_auth "http://cache.ci.svc/o/r/releases/download/v1/a.tgz")" ]
  unset GITHUB_TOKEN
  [ -z "$(http__download_auth "https://github.com/o/r/releases/download/v1/a.tgz")" ]
}

@test "http__download: curl fetches the mirrored URL and carries no token, so a mirrored job never reaches github.com" {
  curl() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"; }
  export OPS_DOWNLOAD_MIRROR="http://cache.ci.svc"
  export GITHUB_TOKEN="t0k"
  http__download "https://github.com/o/r/releases/download/v1/a.tgz" "$BATS_TEST_TMPDIR/a.tgz" 2>/dev/null
  grep -q -- 'http://cache.ci.svc/o/r/releases/download/v1/a.tgz' "$BATS_TEST_TMPDIR/argv"
  run ! grep -q -- 'github.com' "$BATS_TEST_TMPDIR/argv"
  run ! grep -q -- 'Authorization' "$BATS_TEST_TMPDIR/argv"
}

@test "http__download: with no mirror a github.com download carries GITHUB_TOKEN, and an auth option the caller names wins over it" {
  curl() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/argv"; }
  unset OPS_DOWNLOAD_MIRROR
  export GITHUB_TOKEN="t0k"
  http__download "https://github.com/o/r/releases/download/v1/a.tgz" "$BATS_TEST_TMPDIR/a.tgz"
  @obj auth '.auth' 'Bearer mine'
  http__download "https://github.com/o/r/releases/download/v1/b.tgz" "$BATS_TEST_TMPDIR/b.tgz" "$auth"
  http__download "https://go.dev/dl/go1.25.tar.gz" "$BATS_TEST_TMPDIR/go.tar.gz"
  assert_equal "$(grep -c -- '-H Authorization: token t0k' "$BATS_TEST_TMPDIR/argv")" "1"
  assert_equal "$(grep -c -- '-H Authorization: Bearer mine' "$BATS_TEST_TMPDIR/argv")" "1"
  assert_equal "$(grep -c -- 'Authorization' "$BATS_TEST_TMPDIR/argv")" "2"
}
