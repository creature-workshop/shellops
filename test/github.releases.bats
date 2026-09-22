#!/usr/bin/env bats
# Covers the GitHub tag and release lookups the publish leans on: whether the
# repository holds a tag, the release a tag carries, and the wait for a
# mirrored tag with its looks, its timeout and what it says.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  # http_mock.bash must load after http/api.sh so its http__request overrides
  # the real curl-based one.
  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/github/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  sleep() { echo "sleep $1" >&2; }
}

OPTS='{"owner":"a","repo":"b","tag":"v1","token":"t","timeout":60,"interval":10}'

@test "github__release_for_tag: prints the release the tag carries" {
  http_mock_enqueue '{"id":7,"tag_name":"v1","assets":[]}'

  run --separate-stderr github__release_for_tag "$OPTS"
  assert_success
  assert_equal "$(jq -r .id <<< "$output")" 7

  run http_mock_request_log
  assert_output "GET https://api.github.com/repos/a/b/releases/tags/v1"
}

@test "github__release_for_tag: a tag with no release prints nothing and succeeds" {
  http_mock_enqueue_error 404 '{"message":"Not Found"}'

  run --separate-stderr github__release_for_tag "$OPTS"
  assert_success
  assert_output ""
}

@test "github__release_for_tag: a refusal that is not absence fails" {
  http_mock_enqueue_error 401 '{"message":"Bad credentials"}'

  run --separate-stderr github__release_for_tag "$OPTS"
  assert_failure
  grep -q "last status 401" <<< "$stderr"
}

@test "github__tag_carried: true once the repository holds the tag" {
  http_mock_enqueue '{"ref":"refs/tags/v1"}'

  run --separate-stderr github__tag_carried "$OPTS"
  assert_success
  assert_output true

  run http_mock_request_log
  assert_output "GET https://api.github.com/repos/a/b/git/ref/tags/v1"
}

@test "github__tag_carried: false while it does not" {
  http_mock_enqueue_error 404 '{"message":"Not Found"}'

  run --separate-stderr github__tag_carried "$OPTS"
  assert_success
  assert_output false
}

@test "github__tag_carried: a refusal that is not absence fails" {
  http_mock_enqueue_error 403 '{"message":"Forbidden"}'

  run --separate-stderr github__tag_carried "$OPTS"
  assert_failure
}

@test "github__wait_for_tag: looks until the mirror has sent the tag" {
  http_mock_enqueue_error 404 '{}'
  http_mock_enqueue_error 404 '{}'
  http_mock_enqueue '{"ref":"refs/tags/v1"}'

  run --separate-stderr github__wait_for_tag "$OPTS"
  assert_success
  grep -q "GitHub holds v1" <<< "$stderr"
  [ "$(grep -c '^sleep 10$' <<< "$stderr")" -eq 2 ]
}

@test "github__wait_for_tag: a tag that never arrives fails once the wait runs out" {
  http_mock_enqueue_error 404 '{}'
  http_mock_enqueue_error 404 '{}'
  http_mock_enqueue_error 404 '{}'
  http_mock_enqueue_error 404 '{}'

  run --separate-stderr github__wait_for_tag "$(jq -c '.timeout = 30' <<< "$OPTS")"
  assert_failure
  grep -q "Timed out after 30s waiting for the tag v1 to reach GitHub" <<< "$stderr"
  # 30s at 10s looks is three looks and two sleeps; the fourth answer is never read.
  [ "$(grep -c '^sleep' <<< "$stderr")" -eq 2 ]
}

@test "github__wait_for_tag: a repository that cannot be asked fails at once" {
  http_mock_enqueue_error 401 '{"message":"Bad credentials"}'

  run --separate-stderr github__wait_for_tag "$OPTS"
  assert_failure
  [ "$(grep -c '^sleep' <<< "$stderr")" -eq 0 ]
}
