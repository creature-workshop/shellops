#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  unset CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_LABELS CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
}

@test "prompt-refs: detect_branch_ref extracts OPS-82 from branch name" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
export GITHUB_HEAD_REF="jeff/ops-82-some-feature"
detect_branch_ref "OPS"
EOF
  assert_success
  assert_output "OPS-82"
}

@test "prompt-refs: detect_branch_ref returns empty for non-matching branch" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
export GITHUB_HEAD_REF="jeff/fix-typo"
detect_branch_ref "OPS"
EOF
  assert_success
  assert_output ""
}

@test "prompt-refs: detect_branch_ref returns empty when no branch set" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
unset GITHUB_HEAD_REF
detect_branch_ref "OPS"
EOF
  assert_success
  assert_output ""
}

@test "prompt-refs: build_prompt includes team key hint" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
unset GITHUB_HEAD_REF

manifest_get() { echo "OPS"; }
export -f manifest_get

build_prompt
EOF
  assert_success
  assert_output --partial "blizz:linear-prompt"
  assert_output --partial "ABC-###"
  assert_output --partial "What Linear issue"
}

@test "prompt-refs: build_prompt includes branch detection" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
export GITHUB_HEAD_REF="jeff/ops-99-big-feature"

manifest_get() { echo "OPS"; }
export -f manifest_get

build_prompt
EOF
  assert_success
  assert_output --partial "OPS-99"
  assert_output --partial "Detected from branch name"
}

@test "prompt-refs: already_prompted returns true when marker exists" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments.json"

options="\$(jq_set '{}' '.issue_number' '42' '.token' 'test')"
already_prompted "\$options"
EOF
  assert_success
}

@test "prompt-refs: already_prompted returns false when no marker" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments-empty.json"

options="\$(jq_set '{}' '.issue_number' '42' '.token' 'test')"
already_prompted "\$options" && exit 1 || exit 0
EOF
  assert_success
}

@test "prompt-refs (gitlab): already_prompted hits MR-notes REST and detects marker" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    CI_PROJECT_PATH="kernelle-soft/operations/shellops" \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes.json"

options="\$(jq_set '{}' '.pr_number' '42' '.token' 'test')"
already_prompted "\$options"

http_mock_request_log
EOF
  assert_success
  # Forge dispatcher must hit the MR-notes REST endpoint, not /issues/, and
  # must preserve the full subgroup path (operations) rather than collapsing
  # it to a flat org/repo from the manifest.
  assert_output --partial "/api/v4/projects/kernelle-soft%2Foperations%2Fshellops/merge_requests/42/notes"
}

@test "prompt-refs (gitlab): already_prompted false when no marker in MR notes" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-empty.json"

options="\$(jq_set '{}' '.pr_number' '42' '.token' 'test')"
already_prompted "\$options" && exit 1 || exit 0
EOF
  assert_success
}

@test "prompt-refs: skips when no PR number available" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset CI_COMMIT_PULL_REQUEST CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
unset GITHUB_EVENT_PATH
unset GITHUB_ACTIONS
export FORGE_ADMIN_TOKEN="test"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
main
EOF
  assert_failure
  assert_output --partial "No PR number available"
}
