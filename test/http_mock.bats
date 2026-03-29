#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/http.api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

@test "http_mock: enqueue accepts single-line non-JSON body" {
  http_mock_enqueue 'CODEOWNERS line'

  run http_request "GET" "https://example.com/raw/CODEOWNERS" "token x"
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
http_request "GET" "https://example.com/one" "Bearer x"
http_request "GET" "https://example.com/two" "Bearer x"
EOF
  assert_success
  assert_output $'{"a":1}\n{"b":2}'
}

@test "http_mock: enqueue_fail makes http_request return 1" {
  http_mock_enqueue_fail

  run http_request "GET" "https://example.com/fail" "Bearer x"
  assert_failure
}

@test "http_mock: empty queue fails" {
  run http_request "GET" "https://example.com/unexpected" "Bearer x"
  assert_failure
}

@test "http_mock: request_log records method and URL" {
  http_mock_enqueue '{}'
  http_mock_enqueue '{}'

  http_request "GET" "https://a.test/x" "Bearer x"
  http_request "POST" "https://b.test/y" "Bearer z" '{"k":1}'

  run http_mock_request_log
  assert_success
  assert_output "$(printf '%s\n' 'GET https://a.test/x' 'POST https://b.test/y')"
}
