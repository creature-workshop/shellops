#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/http.api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

@test "http_mock: enqueue accepts single-line non-JSON body" {
  http_mock_enqueue 'CODEOWNERS line'

  run http_get "https://example.com/raw/CODEOWNERS" '{"auth":"token x"}'
  assert_success
  assert_output 'CODEOWNERS line'
}

@test "http_mock: dequeue returns queued JSON bodies in order" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/lib/http.api.sh"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue '{"a":1}'
http_mock_enqueue '{"b":2}'
http_get "https://example.com/one" '{"auth":"Bearer x"}'
http_get "https://example.com/two" '{"auth":"Bearer x"}'
EOF
  assert_success
  assert_output $'{"a":1}\n{"b":2}'
}

@test "http_mock: enqueue_fail makes http_get return 1" {
  http_mock_enqueue_fail

  run http_get "https://example.com/fail" '{"auth":"Bearer x"}'
  assert_failure
}

@test "http_mock: empty queue fails" {
  run http_get "https://example.com/unexpected" '{"auth":"Bearer x"}'
  assert_failure
}

@test "http_request: failure message includes last HTTP status" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/lib/log/api.sh"
source "$SHELLOPS_DIR/lib/http.api.sh"
__http_api__LAST_HTTP_CODE="401"
__http_api__LAST_CURL_ERR=""
error "HTTP POST https://api.example.test/graphql failed after retries$(__http_api__format_failure_detail)"
exit 1
EOF
  assert_failure
  assert_output --partial "failed after retries (last status 401)"
}

@test "http_mock: request_log records method and URL" {
  http_mock_enqueue '{}'
  http_mock_enqueue '{}'

  http_get "https://a.test/x" '{"auth":"Bearer x"}'
  http_post "https://b.test/y" '{"k":1}' '{"auth":"Bearer z"}'

  run http_mock_request_log
  assert_success
  assert_output "$(printf '%s\n' 'GET https://a.test/x' 'POST https://b.test/y')"
}
