#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/http/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

@test "http_mock: enqueue accepts single-line non-JSON body" {
  http_mock_enqueue 'CODEOWNERS line'

  run http__get "https://example.com/raw/CODEOWNERS" '{"auth":"token x"}'
  assert_success
  assert_output 'CODEOWNERS line'
}

@test "http_mock: dequeue returns queued JSON bodies in order" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/lib/http/api.sh"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue '{"a":1}'
http_mock_enqueue '{"b":2}'
http__get "https://example.com/one" '{"auth":"Bearer x"}'
http__get "https://example.com/two" '{"auth":"Bearer x"}'
EOF
  assert_success
  assert_output $'{"a":1}\n{"b":2}'
}

@test "http_mock: enqueue_fail makes http__get return 1" {
  http_mock_enqueue_fail

  run http__get "https://example.com/fail" '{"auth":"Bearer x"}'
  assert_failure
}

@test "http_mock: empty queue fails" {
  run http__get "https://example.com/unexpected" '{"auth":"Bearer x"}'
  assert_failure
}

@test "http__request: failure message includes last HTTP status" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
source "$SHELLOPS_DIR/lib/http/api.sh"
__http__LAST_HTTP_CODE="401"
__http__LAST_CURL_ERR=""
error "HTTP POST https://api.example.test/graphql failed after retries$(__http__format_failure_detail)"
exit 1
EOF
  assert_failure
  assert_output --partial "failed after retries (last status 401)"
}

@test "http_mock: request_log records method and URL" {
  http_mock_enqueue '{}'
  http_mock_enqueue '{}'

  http__get "https://a.test/x" '{"auth":"Bearer x"}'
  http__post "https://b.test/y" '{"k":1}' '{"auth":"Bearer z"}'

  run http_mock_request_log
  assert_success
  assert_output "$(printf '%s\n' 'GET https://a.test/x' 'POST https://b.test/y')"
}

@test "http_mock: body_log records one line per request, aligned with request_log" {
  http_mock_enqueue '{}'
  http_mock_enqueue '{}'

  http__get "https://a.test/x" '{"auth":"Bearer x"}'
  http__put "https://b.test/y" '{"k":1}' '{"auth":"Bearer z"}'

  run http_mock_body_log
  assert_success
  assert_output "$(printf '%s\n' '' '{"k":1}')"
}

@test "http__put: sends PUT with the given body" {
  http_mock_enqueue '{"ok":true}'

  run http__put "https://a.test/thing" '{"description":"new"}' '{"auth":"Bearer x"}'
  assert_success
  assert_struct '{"ok":true}'
}

@test "http__put: defaults Content-Type to application/json" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
source "$SHELLOPS_DIR/lib/http/api.sh"

# Shadow http__request to report what the wrapper decided, rather than send it.
http__request() { @get __http__request__out "$4" '.content_type'; println "$__http__request__out"; }

http__put "https://a.test/thing" '{}' '{"auth":"Bearer x"}'
http__put "https://a.test/thing" '{}' '{"auth":"Bearer x","content_type":"text/plain"}'
EOF
  assert_success
  assert_output "$(printf '%s\n' 'application/json' 'text/plain')"
}

@test "http__put: tolerates omitted options" {
  http_mock_enqueue '{"ok":true}'

  run http__put "https://a.test/thing" '{}'
  assert_success
  assert_struct '{"ok":true}'
}
