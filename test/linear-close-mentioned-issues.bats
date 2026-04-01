#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
}

@test "linear_find_done_state: returns Done state ID for OPS team" {
  source "$SHELLOPS_DIR/lib/linear.api.sh"

  local teams_json
  teams_json='[{"id":"team-ops-id","name":"Operations","key":"OPS","states":{"nodes":[{"id":"state-backlog","name":"Backlog","type":"backlog"},{"id":"state-done","name":"Done","type":"completed"}]}}]'

  run linear_find_done_state "$teams_json" "OPS"
  assert_success
  assert_output "state-done"
}

@test "linear_find_done_state: returns empty for unknown team" {
  source "$SHELLOPS_DIR/lib/linear.api.sh"

  local teams_json='[{"id":"t1","name":"Ops","key":"OPS","states":{"nodes":[{"id":"s1","name":"Done","type":"completed"}]}}]'

  run linear_find_done_state "$teams_json" "NOPE"
  assert_success
  assert_output ""
}

@test "close-mentioned-issues: skips gracefully when LINEAR_API_KEY is unset" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export FORGE_ADMIN_TOKEN="test-token"
unset LINEAR_API_KEY
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
main
EOF
  assert_success
  assert_output --partial "LINEAR_API_KEY not set"
}

@test "close-mentioned-issues: skips gracefully when FORGE_ADMIN_TOKEN is unset" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-token"
unset FORGE_ADMIN_TOKEN
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
main
EOF
  assert_success
  assert_output --partial "FORGE_ADMIN_TOKEN not set"
}

@test "close-mentioned-issues: extract_pr_numbers parses merge commit messages" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q

git checkout -b feature -q
git commit --allow-empty -m "feat: something" -q
git checkout main -q
git merge --no-ff feature -m "Merge pull request #42 from feature (#42)" -q

export GITHUB_SHA="$(git rev-parse HEAD)"
export GITHUB_EVENT_BEFORE="$(git rev-parse HEAD~1)"

extract_pr_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_output "42"
}

@test "close-mentioned-issues: extract_pr_numbers parses squash commit messages" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
git commit --allow-empty -m "feature: system package installer API (#39)" -q

export GITHUB_SHA="$(git rev-parse HEAD)"
export GITHUB_EVENT_BEFORE="$(git rev-parse HEAD~1)"

extract_pr_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_output "39"
}

@test "close-mentioned-issues: extract_pr_numbers succeeds with empty output when no merge commits in range" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
git commit --allow-empty -m "direct push, no merge" -q

export GITHUB_SHA="$(git rev-parse HEAD)"
export GITHUB_EVENT_BEFORE="$(git rev-parse HEAD~1)"

extract_pr_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_output ""
}

@test "close-mentioned-issues: collect_issue_ids finds refs in direct push commits without PR numbers" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
git commit --allow-empty -m "docs: mention issue" -m "Closes OPS-51 directly from a push." -q

export GITHUB_SHA="$(git rev-parse HEAD)"
export GITHUB_EVENT_BEFORE="$(git rev-parse HEAD~1)"

forge_options="$(jq_set '{}' '.token' 'test-forgejo')"
result="$(collect_issue_ids "" "OPS" "$forge_options")"
echo "$result" | jq -r '.[]'
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_output "OPS-51"
}

@test "close-mentioned-issues: collect_issue_ids finds refs in comments and PR body" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear"
export FORGE_ADMIN_TOKEN="test-forgejo"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-body.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments.json"

unset GITHUB_EVENT_BEFORE
unset GITHUB_SHA

forge_options="\$(jq_set '{}' '.token' 'test-forgejo')"
result="\$(collect_issue_ids "42" "OPS" "\$forge_options")"
echo "\$result" | jq -r '.[]'
EOF
  assert_success
  assert_output --partial "OPS-51"
  assert_output --partial "OPS-84"
}
