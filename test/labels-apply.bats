#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/labels/apply.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

make_file() {
  local path="$1"
  mkdir -p "$TEST_PROJ/$(dirname "$path")"
  touch "$TEST_PROJ/$path"
}

# A repo with two explicitly declared areas (alpha, beta), each rooted at its
# own source path under lib/.
make_two_area_proj() {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "areas": {
  "alpha": { "source": "lib/alpha" },
  "beta":  { "source": "lib/beta" }
} } }
JSON
}

# Env setup lives in helpers (not inline in @tests) so shellcheck does not flag
# the exports as subshell-local (SC2030/SC2031); the same reason setup_proj
# exports PROJ from a function.
set_mr_context() {
  export CI_MERGE_REQUEST_IID="$1"
  export CI_API_V4_URL="https://gitlab.example.com/api/v4"
  export CI_PROJECT_ID="3"
  export GITLAB_TOKEN="secret-token"
}

set_mr_context_without_token() {
  export CI_MERGE_REQUEST_IID="$1"
  export CI_API_V4_URL="https://gitlab.example.com/api/v4"
  export CI_PROJECT_ID="3"
  unset GITLAB_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN
}

use_stub_request_log() {
  export STUB_OUT="$TEST_PROJ/request.txt"
}

# ==========================================================================
# labels_for_areas
# ==========================================================================

@test "labels_for_areas: maps area names to area/* labels, sorted and unique" {
  run labels_for_areas '["lib","cli"]'
  assert_success
  assert_output '["area/cli","area/lib"]'
}

@test "labels_for_areas: empty input yields an empty array" {
  run labels_for_areas '[]'
  assert_success
  assert_output '[]'
}

@test "labels_for_areas: dedupes repeated area names" {
  run labels_for_areas '["lib","lib"]'
  assert_success
  assert_output '["area/lib"]'
}

# ==========================================================================
# labels_plan
# ==========================================================================

@test "labels_plan: adds touched-area labels and removes the rest of the universe" {
  make_two_area_proj

  run labels_plan '["lib/alpha/one.sh"]'
  assert_success
  assert_equal "$(jq -c '.add' <<< "$output")" '["area/alpha"]'
  assert_equal "$(jq -c '.remove' <<< "$output")" '["area/beta"]'
}

@test "labels_plan: multiple touched areas leave nothing to remove" {
  make_two_area_proj

  run labels_plan '["lib/alpha/one.sh","lib/beta/two.sh"]'
  assert_success
  assert_equal "$(jq -c '.add' <<< "$output")" '["area/alpha","area/beta"]'
  assert_equal "$(jq -c '.remove' <<< "$output")" '[]'
}

@test "labels_plan: a diff touching no area adds nothing and removes the universe" {
  make_two_area_proj

  run labels_plan '["README.md"]'
  assert_success
  assert_equal "$(jq -c '.add' <<< "$output")" '[]'
  assert_equal "$(jq -c '.remove' <<< "$output")" '["area/alpha","area/beta"]'
}

@test "labels_plan: no areas config yields an empty no-op plan" {
  setup_proj
  echo '{}' > "$TEST_PROJ/manifest.json"

  run labels_plan '["lib/alpha/one.sh"]'
  assert_success
  assert_equal "$(jq -c '.add' <<< "$output")" '[]'
  assert_equal "$(jq -c '.remove' <<< "$output")" '[]'
}

# ==========================================================================
# labels_apply
# ==========================================================================

@test "labels_apply: skips gracefully when no MR is in context" {
  make_two_area_proj
  unset CI_MERGE_REQUEST_IID

  run labels_apply '["lib/alpha/one.sh"]'
  assert_success
  assert_output --partial "no merge request in context"
}

@test "labels_apply: no-ops when there are no areas to reconcile" {
  setup_proj
  echo '{}' > "$TEST_PROJ/manifest.json"
  set_mr_context "7"

  __labels_apply__send_request() { echo "UNEXPECTED REQUEST" >&2; return 1; }

  run labels_apply '["lib/alpha/one.sh"]'
  assert_success
  assert_output --partial "nothing to reconcile"
}

@test "labels_apply: a diff touching no area still removes stale area labels" {
  make_two_area_proj
  set_mr_context "42"
  use_stub_request_log

  __labels_apply__send_request() {
    printf '%s\n%s\n' "$5" "$6" > "$STUB_OUT"
  }

  labels_apply '["README.md"]'

  run sed -n '1p' "$STUB_OUT"; assert_output ""
  run sed -n '2p' "$STUB_OUT"; assert_output "area/alpha,area/beta"
}

@test "labels_apply: sends add/remove sets to the MR endpoint" {
  make_two_area_proj
  set_mr_context "42"
  use_stub_request_log

  __labels_apply__send_request() {
    printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$1" "$2" "$3" "$4" "$5" "$6" > "$STUB_OUT"
  }

  labels_apply '["lib/alpha/one.sh"]'

  run sed -n '1p' "$STUB_OUT"; assert_output "https://gitlab.example.com/api/v4"
  run sed -n '2p' "$STUB_OUT"; assert_output "3"
  run sed -n '3p' "$STUB_OUT"; assert_output "42"
  run sed -n '4p' "$STUB_OUT"; assert_output "secret-token"
  run sed -n '5p' "$STUB_OUT"; assert_output "area/alpha"
  run sed -n '6p' "$STUB_OUT"; assert_output "area/beta"
}

@test "labels_apply: errors when a token is missing but labels are due" {
  make_two_area_proj
  set_mr_context_without_token "42"

  run labels_apply '["lib/alpha/one.sh"]'
  assert_failure
  assert_output --partial "cannot apply labels"
}
