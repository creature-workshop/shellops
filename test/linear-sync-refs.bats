#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  unset CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_LABELS CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
}

@test "sync-refs: detect_branch_ref extracts OPS-82 from branch name" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
export GITHUB_HEAD_REF="jeff/ops-82-some-feature"
detect_branch_ref "OPS"
EOF
  assert_success
  assert_output "OPS-82"
}

@test "sync-refs: detect_branch_ref returns empty for non-matching branch" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
export GITHUB_HEAD_REF="jeff/fix-typo"
detect_branch_ref "OPS"
EOF
  assert_success
  assert_output ""
}

@test "sync-refs: detect_branch_ref returns empty when no branch set" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF
detect_branch_ref "OPS"
EOF
  assert_success
  assert_output ""
}

@test "sync-refs: build_prompt includes team key hint" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF

manifest_get() { echo "OPS"; }
export -f manifest_get

build_prompt
EOF
  assert_success
  assert_output --partial "ABC-###"
  assert_output --partial "What Linear issue"
}

@test "sync-refs: build_prompt includes branch detection" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
export GITHUB_HEAD_REF="jeff/ops-99-big-feature"

manifest_get() { echo "OPS"; }
export -f manifest_get

build_prompt
EOF
  assert_success
  assert_output --partial "OPS-99"
  assert_output --partial "Detected from branch name"
}

@test "sync-refs: fetched comments carrying the marker yield the prompt" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments.json"

options="\$(@set '{}' '.issue_number' '42' '.token' 'test')"
comments="\$(forge_list_pr_comments "\$options")"
@defined "\$(forge_find_managed_comment "\$comments" "\$__sync_refs__MARKER")"
EOF
  assert_success
}

@test "sync-refs: fetched comments without the marker yield no prompt" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments-empty.json"

options="\$(@set '{}' '.issue_number' '42' '.token' 'test')"
comments="\$(forge_list_pr_comments "\$options")"
@defined "\$(forge_find_managed_comment "\$comments" "\$__sync_refs__MARKER")" && exit 1 || exit 0
EOF
  assert_success
}

@test "sync-refs (gitlab): the prompt is read from the MR-notes endpoint" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    CI_PROJECT_PATH="kernelle-soft/operations/shellops" \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes.json"

options="\$(@set '{}' '.pr_number' '42' '.token' 'test')"
comments="\$(forge_list_pr_comments "\$options")"
@defined "\$(forge_find_managed_comment "\$comments" "\$__sync_refs__MARKER")"

http_mock_request_log
EOF
  assert_success
  # Forge dispatcher must hit the MR-notes REST endpoint, not /issues/, and
  # must preserve the full subgroup path (operations) rather than collapsing
  # it to a flat org/repo from the manifest.
  assert_output --partial "/api/v4/projects/kernelle-soft%2Foperations%2Fshellops/merge_requests/42/notes"
}

@test "sync-refs (gitlab): no prompt when the MR notes carry no marker" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-empty.json"

options="\$(@set '{}' '.pr_number' '42' '.token' 'test')"
comments="\$(forge_list_pr_comments "\$options")"
@defined "\$(forge_find_managed_comment "\$comments" "\$__sync_refs__MARKER")" && exit 1 || exit 0
EOF
  assert_success
}

@test "sync-refs: skips when no PR number available" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset CI_COMMIT_PULL_REQUEST CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
unset GITHUB_EVENT_PATH
unset GITHUB_ACTIONS
export FORGE_ADMIN_TOKEN="test"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
main
EOF
  assert_failure
  assert_output --partial "No code review number available"
}

@test "sync-refs: collect_mentioned_ids reads title, body, comments, and branch" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
export CI_MERGE_REQUEST_SOURCE_BRANCH_NAME="feat/ops-99-branch"

review="$(@obj '.title' 'touch OPS-10' '.body' 'See OPS-51')"
managed="$(@obj '.body' "${__sync_refs__MARKER}
- [OPS-77](https://example/OPS-77)")"
human="$(@obj '.body' 'OPS-84')"
comments="$(@push "$(@push "$(@arr)" "$managed")" "$human")"

collect_mentioned_ids "$review" "$comments" "OPS" | jq -c .
EOF
  assert_success
  assert_output '["OPS-10","OPS-51","OPS-84","OPS-99"]'
}

@test "sync-refs: a review with real conversation on it names everything brought up" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
source "$TEST_DIR/helpers/http_mock.bash"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-conversation.json"

options="\$(@set '{}' '.pr_number' '147' '.token' 'test')"
comments="\$(forge_list_pr_comments "\$options")"
review="\$(@obj '.title' 'Rename prompt-refs' '.body' 'Closes OPS-322')"

collect_mentioned_ids "\$review" "\$comments" "OPS" | jq -c .
find_prompt="\$(forge_find_managed_comment "\$comments" "\$__sync_refs__MARKER")"
@get "\$find_prompt" '.id'
EOF
  assert_success
  # Everything the conversation names, wherever it named it. OPS-777 is the
  # exception that proves the rule: it appears only in the managed comment, which
  # is this action's own output, and reading it back would pin a reference the
  # author had already removed. The marker written into a reply's prose must not
  # make that reply the managed one either.
  assert_line --index 0 '["OPS-322","OPS-342","OPS-343","OPS-51","OPS-84"]'
  assert_line --index 1 "4607"
}

@test "sync-refs: collect_mentioned_ids counts an issue a comment brings up in passing" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

review="$(@obj '.title' 'feat' '.body' 'Closes OPS-322')"
prose="$(@obj '.body' 'Filed OPS-342 for the repo-wide move; see also OPS-343.')"
comments="$(@push "$(@arr)" "$prose")"

collect_mentioned_ids "$review" "$comments" "OPS" | jq -c .
EOF
  assert_success
  assert_output '["OPS-322","OPS-342","OPS-343"]'
}

@test "sync-refs: collect_mentioned_ids takes a comment that is only identifiers" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

review="$(@obj '.title' 'feat' '.body' 'no refs here')"
answer="$(@obj '.body' 'OPS-51, OPS-84')"
comments="$(@push "$(@arr)" "$answer")"

collect_mentioned_ids "$review" "$comments" "OPS" | jq -c .
EOF
  assert_success
  assert_output '["OPS-51","OPS-84"]'
}

@test "sync-refs: collect_mentioned_ids does not care how a comment words it" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

review="$(@obj '.title' 'feat' '.body' 'no refs here')"
declared="$(@obj '.body' 'This also closes OPS-84 as a side effect.')"
comments="$(@push "$(@arr)" "$declared")"

collect_mentioned_ids "$review" "$comments" "OPS" | jq -c .
EOF
  assert_success
  # Whether the review closes it is linear/close-mentioned-issues' question. To
  # this action it is a mention like any other, and worth linking either way.
  assert_output '["OPS-84"]'
}

@test "sync-refs: collect_mentioned_ids ignores a backtick span" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

review="$(@obj '.title' 'feat' '.body' 'Write `OPS-51` as an example. Refs OPS-10.')"
collect_mentioned_ids "$review" "$(@arr)" "OPS" | jq -c .
EOF
  assert_success
  assert_output '["OPS-10"]'
}

@test "sync-refs: the managed comment is found under the action's marker" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

managed="$(@obj '.id' '1001' '.body' "${__sync_refs__MARKER}
ask")"
other="$(@obj '.id' '1002' '.body' 'OPS-51')"
comments="$(@push "$(@push "$(@arr)" "$managed")" "$other")"

forge_find_managed_comment "$comments" "$__sync_refs__MARKER" | jq -r '.id'
EOF
  assert_success
  assert_output "1001"
}

@test "sync-refs: managed_comment_body asks when nothing is referenced" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

manifest_get() { echo "OPS"; }
export -f manifest_get

managed_comment_body "$(@arr)" "$(@arr)"
EOF
  assert_success
  assert_output --partial "What Linear issue"
}

@test "sync-refs: managed_comment_body lists resolved issues as links" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

issue="$(@obj \
  '.identifier' 'OPS-51' \
  '.url' 'https://linear.app/example/issue/OPS-51' \
  '.title' 'Auto-close on merge')"
ids="$(@split "OPS-51")"
issues="$(@push "$(@arr)" "$issue")"

managed_comment_body "$ids" "$issues"
EOF
  assert_success
  assert_output --partial "Linear issues referenced"
  assert_output --partial "[OPS-51](https://linear.app/example/issue/OPS-51)"
  assert_output --partial "Auto-close on merge"
  refute_output --partial "What Linear issue"
}

@test "sync-refs: managed_comment_body links an identifier that did not resolve" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

issue="$(@obj \
  '.identifier' 'OPS-51' \
  '.url' 'https://linear.app/example/issue/OPS-51' \
  '.title' 'Auto-close on merge')"
ids="$(@split "OPS-51
OPS-84")"
issues="$(@push "$(@arr)" "$issue")"

managed_comment_body "$ids" "$issues"
EOF
  assert_success
  assert_output --partial "[OPS-51](https://linear.app/example/issue/OPS-51) — Auto-close on merge"
  assert_output --partial "[OPS-84](https://linear.app/example/issue/OPS-84)"
}

@test "prompt-refs: shim loads sync-refs helpers" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/prompt-refs"
unset GITHUB_HEAD_REF

manifest_get() { echo "OPS"; }
export -f manifest_get

build_prompt
EOF
  assert_success
  assert_output --partial "What Linear issue"
}
