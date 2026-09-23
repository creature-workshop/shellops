#!/usr/bin/env bats
# Covers lib/google/auth.sh: the options, the JWT a service account signs, the
# token request and its cache, and how a refusal reads. The key is the
# throwaway under lib/google/fixtures (never a real one) and the token
# endpoint is the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/auth.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  OPTS="$(google__new_google_options)"
  KEY="$(cat "$GOOGLE_SERVICE_ACCOUNT_KEY")"
}

# Decodes base64url $1 (unpadded) to stdout.
b64url_decode() {
  local s="$1" pad
  pad=$(( (4 - ${#s} % 4) % 4 ))
  printf '%s' "$s" | tr '_-' '/+' | { cat; [ "$pad" -gt 0 ] && printf '%*s' "$pad" '' | tr ' ' '='; } | openssl base64 -d -A
}

@test "google__new_google_options: the key path comes from the env and the scopes are Drive and Sheets" {
  [ "$(@get "$OPTS" '.key_path')" = "$GOOGLE_SERVICE_ACCOUNT_KEY" ]
  [ "$(@get "$OPTS" '.scopes')" = "https://www.googleapis.com/auth/drive https://www.googleapis.com/auth/spreadsheets" ]
}

@test "jwt: header and claims decode to RS256 for the account, the scopes, the token uri and an hour's life" {
  jwt="$(__google__auth__jwt "$KEY" "$OPTS")"
  header="$(b64url_decode "${jwt%%.*}")"
  rest="${jwt#*.}"; claims="$(b64url_decode "${rest%%.*}")"
  [ "$(@get "$header" '.alg')" = "RS256" ]
  [ "$(@get "$header" '.typ')" = "JWT" ]
  [ "$(@get "$claims" '.iss')" = "fixture@shellops-fixture.iam.gserviceaccount.com" ]
  [ "$(@get "$claims" '.aud')" = "https://oauth2.googleapis.com/token" ]
  [ "$(@get "$claims" '.scope')" = "$(@get "$OPTS" '.scopes')" ]
  [ "$(jq -r '.iat | type' <<< "$claims")" = "number" ]
  [ "$(jq -r '.exp - .iat' <<< "$claims")" = "3600" ]
}

@test "jwt: the signature verifies against the key's public half" {
  jwt="$(__google__auth__jwt "$KEY" "$OPTS")"
  input="${jwt%.*}"
  b64url_decode "${jwt##*.}" > "$BATS_TEST_TMPDIR/sig.bin"
  @get "$KEY" '.private_key' | openssl rsa -pubout -out "$BATS_TEST_TMPDIR/pub.pem" 2>/dev/null
  printf '%s' "$input" | openssl dgst -sha256 -verify "$BATS_TEST_TMPDIR/pub.pem" -signature "$BATS_TEST_TMPDIR/sig.bin"
}

@test "google__access_token: posts the assertion as a form to token_uri and prints the token" {
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  run google__access_token "$OPTS"
  assert_success
  assert_output "ya29.test"
  [ "$(http_mock_request_log)" = "POST https://oauth2.googleapis.com/token" ]
  grep -q '^grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=' "$__http_mock__BODY_LOG"
}

@test "google__access_token: caches the token, owner-only, and reuses it without a second request" {
  http_mock_enqueue '{"access_token":"ya29.first","expires_in":3599,"token_type":"Bearer"}'
  google__access_token "$OPTS" > /dev/null
  [ -f "$GOOGLE_TOKEN_CACHE" ]
  [ "$(stat -c %a "$GOOGLE_TOKEN_CACHE")" = "600" ]
  [ "$(google__access_token "$OPTS")" = "ya29.first" ]
  [ "$(http_mock_request_log | wc -l)" -eq 1 ]
}

@test "google__access_token: a cache inside the refresh margin, or for other scopes, is minted afresh" {
  http_mock_enqueue '{"access_token":"ya29.stale","expires_in":30,"token_type":"Bearer"}'
  http_mock_enqueue '{"access_token":"ya29.fresh","expires_in":3599,"token_type":"Bearer"}'
  http_mock_enqueue '{"access_token":"ya29.other","expires_in":3599,"token_type":"Bearer"}'
  google__access_token "$OPTS" > /dev/null
  [ "$(google__access_token "$OPTS")" = "ya29.fresh" ]
  [ "$(google__access_token "$(@set "$OPTS" '.scopes' 'https://www.googleapis.com/auth/drive')")" = "ya29.other" ]
  [ "$(http_mock_request_log | wc -l)" -eq 3 ]
}

@test "google__access_token: a refusal fails with Google's error_description" {
  http_mock_enqueue_error 400 '{"error":"invalid_grant","error_description":"Invalid JWT Signature."}'
  run google__access_token "$OPTS"
  assert_failure
  assert_output --partial "token request refused for fixture@shellops-fixture.iam.gserviceaccount.com: Invalid JWT Signature."
}

@test "google__access_token: without a key path, or with a missing file, it fails naming which" {
  run google__access_token "$(@set "$OPTS" '.key_path' '')"
  assert_failure
  assert_output --partial "GOOGLE_SERVICE_ACCOUNT_KEY is not set"
  run google__access_token "$(@set "$OPTS" '.key_path' "$BATS_TEST_TMPDIR/absent.json")"
  assert_failure
  assert_output --partial "key not found"
}

@test "__google__auth__http_opts: hands the bearer token to http_*" {
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
  run __google__auth__http_opts "$OPTS"
  assert_success
  [ "$(@get "$output" '.auth')" = "Bearer ya29.test" ]
}
