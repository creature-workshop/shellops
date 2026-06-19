#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
}

@test "linear_find_done_state: returns Done state ID for OPS team" {
  source "$SHELLOPS_DIR/lib/linear/api.sh"

  local teams_json
  teams_json='[{"id":"team-ops-id","name":"Operations","key":"OPS","states":{"nodes":[{"id":"state-backlog","name":"Backlog","type":"backlog"},{"id":"state-done","name":"Done","type":"completed"}]}}]'

  run linear_find_done_state "$teams_json" "OPS"
  assert_success
  assert_output "state-done"
}

@test "linear_find_done_state: returns empty for unknown team" {
  source "$SHELLOPS_DIR/lib/linear/api.sh"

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

@test "forge_change_request_refs (gitlab): reads the merge-request footer" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
forge_change_request_refs "See merge request kernelle-soft/shellops!123"
EOF
  assert_success
  assert_output "123"
}

@test "forge_change_request_refs (forgejo): reads the (#N) suffix" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
forge_change_request_refs "feat: system package installer API (#39)"
EOF
  assert_success
  assert_output "39"
}

@test "close-mentioned-issues (gitlab): collect_change_request_numbers reads the merge-request footer" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q

git checkout -b feature -q
git commit --allow-empty -m "feat: body-only ref" -q
git checkout main -q
before="$(git rev-parse HEAD)"
git merge --no-ff feature \
  -m "Merge branch 'feature' into 'main'" \
  -m "feat: do the thing" \
  -m "See merge request kernelle-soft/shellops!123" -q
after="$(git rev-parse HEAD)"

export CI_COMMIT_BEFORE_SHA="$before"
export CI_COMMIT_SHA="$after"
unset GITHUB_EVENT_BEFORE GITHUB_SHA

collect_change_request_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_output "123"
}

@test "close-mentioned-issues (forgejo): collect_change_request_numbers reads (#N) merge subjects" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<'EOF'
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

unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
export GITHUB_SHA="$(git rev-parse HEAD)"
export GITHUB_EVENT_BEFORE="$(git rev-parse HEAD~1)"

collect_change_request_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_output "42"
}

@test "close-mentioned-issues: collect_change_request_numbers is empty when range has no references" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
before="$(git rev-parse HEAD)"
git commit --allow-empty -m "chore: nothing here" -q
after="$(git rev-parse HEAD)"

export CI_COMMIT_BEFORE_SHA="$before"
export CI_COMMIT_SHA="$after"
unset GITHUB_EVENT_BEFORE GITHUB_SHA

collect_change_request_numbers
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

unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
export GITHUB_SHA="$(git rev-parse HEAD)"
export GITHUB_EVENT_BEFORE="$(git rev-parse HEAD~1)"

forge_options="$(@set '{}' '.token' 'test-forgejo')"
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

forge_options="\$(@set '{}' '.token' 'test-forgejo')"
result="\$(collect_issue_ids "42" "OPS" "\$forge_options")"
echo "\$result" | jq -r '.[]'
EOF
  assert_success
  assert_output --partial "OPS-51"
  assert_output --partial "OPS-84"
}

@test "close-mentioned-issues (gitlab): collect_issue_ids finds refs across MR body + notes" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear"
export FORGE_ADMIN_TOKEN="test-gitlab"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
  # forge_get_pull_request -> single GraphQL POST returning the MR.
  http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-body.json"
  # forge_list_pr_comments -> REST GET /merge_requests/:iid/notes (one page).
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes.json"

unset GITHUB_EVENT_BEFORE
unset GITHUB_SHA

forge_options="\$(@set '{}' '.token' 'test-gitlab' '.owner' 'kernelle-soft' '.repo' 'shellops')"
result="\$(collect_issue_ids "42" "OPS" "\$forge_options")"
echo "\$result" | jq -r '.[]'

http_mock_request_log
EOF
  assert_success
  # OPS-51 is in the MR description (gitlab-mr-body fixture); OPS-84 is in
  # the second note. Both must be picked up via the gitlab dispatch path.
  assert_output --partial "OPS-51"
  assert_output --partial "OPS-84"
  # MR-notes REST endpoint must have been hit (proves we did NOT route the
  # GitLab MR through gitlab_list_comments which only knows about issues).
  assert_output --partial "/merge_requests/42/notes"
}

@test "close-mentioned-issues: fails loudly when Linear rejects the API key" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
export FORGE_ADMIN_TOKEN="test-token"
export LINEAR_API_KEY="bad-token"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
# Stand in for Linear rejecting the key (e.g. HTTP 401).
linear_list_teams() { return 1; }
main
EOF
  assert_failure
  assert_output --partial "Linear rejected LINEAR_API_KEY"
}
