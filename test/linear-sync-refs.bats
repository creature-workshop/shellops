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

build_prompt "OPS"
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

build_prompt "OPS"
EOF
  assert_success
  assert_output --partial "OPS-99"
  assert_output --partial "Detected from branch name"
}

@test "sync-refs: fetched comments carrying the marker yield the prompt" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments.json"

@obj options '.issue_number' '42' '.token' 'test'
comments="\$(forge__list_review_comments "\$options")"
@defined "\$(forge__find_managed_comment "\$comments" "\$__sync_refs__MARKER")"
EOF
  assert_success
}

@test "sync-refs: fetched comments without the marker yield no prompt" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments-empty.json"

@obj options '.issue_number' '42' '.token' 'test'
comments="\$(forge__list_review_comments "\$options")"
@defined "\$(forge__find_managed_comment "\$comments" "\$__sync_refs__MARKER")" && exit 1 || exit 0
EOF
  assert_success
}

@test "sync-refs (gitlab): the prompt is read from the MR-notes endpoint" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    CI_PROJECT_PATH="creature-workshop/operations/shellops" \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
forge__load_adaptor gitlab
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes.json"

@obj options '.review_number' '42' '.token' 'test'
comments="\$(forge__list_review_comments "\$options")"
@defined "\$(forge__find_managed_comment "\$comments" "\$__sync_refs__MARKER")"

http_mock_request_log
EOF
  assert_success
  # Forge dispatcher must hit the GraphQL endpoint, and the request body must
  # carry the subgroup-correct project path rather than a flat org/repo.
  assert_output --partial "/api/graphql"
}

@test "sync-refs (gitlab): a thread on the diff counts toward the mentions" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
forge__load_adaptor gitlab
source "$TEST_DIR/helpers/http_mock.bash"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"

unset CI_MERGE_REQUEST_DIFF_BASE_SHA CI_COMMIT_SHA
@obj options '.review_number' '42' '.token' 'test'
@obj review '.title' 'feat' '.body' 'Closes OPS-322'
@arr no_comments
records="\$(mention_records "\$options" "\$review" "\$no_comments" "OPS")"
@to_json __shown "\$(linear__mentioned_ids "\$records")"; println "\$__shown"
@filter in_threads "\$records" silt__text_is .where thread
@pluck how "\$in_threads" .how
@println "\$how" | sort -u
EOF
  assert_success
  # The conversation was handed in empty, so everything past OPS-322 came off
  # the diff: OPS-51 sits on the conversation in the fixture and is not read
  # here, since the conversation is the caller's to pass. A thread never
  # answers, so every record off the diff is a mention.
  assert_line --index 0 '["OPS-322","OPS-412","OPS-413","OPS-415"]'
  assert_line --index 1 'mention'
}

@test "sync-refs (gitlab): no prompt when the MR notes carry no marker" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
forge__load_adaptor gitlab
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-empty.json"

@obj options '.review_number' '42' '.token' 'test'
comments="\$(forge__list_review_comments "\$options")"
@defined "\$(forge__find_managed_comment "\$comments" "\$__sync_refs__MARKER")" && exit 1 || exit 0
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

@test "sync-refs: the managed comment is found under the action's marker" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

@obj managed '.id' '1001' '.body' "${__sync_refs__MARKER}
ask"
@obj other '.id' '1002' '.body' 'OPS-51'
@arr comments "$managed" "$other"

@get __shown "$(forge__find_managed_comment "$comments" "$__sync_refs__MARKER")" .id; println "$__shown"
EOF
  assert_success
  assert_output "1001"
}

@test "sync-refs: managed_comment_body asks when nothing is referenced" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

@arr none
managed_comment_body "$none" "$none" "OPS"
EOF
  assert_success
  assert_output --partial "What Linear issue"
}

@test "sync-refs: managed_comment_body lists resolved issues as links" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

@obj issue \
  '.identifier' 'OPS-51' \
  '.url' 'https://linear.app/example/issue/OPS-51' \
  '.title' 'Auto-close on merge'
@obj closing '.id' 'OPS-51' '.where' 'description' '.how' 'clause'
@arr records "$closing"
@arr issues "$issue"

managed_comment_body "$records" "$issues" "OPS"
EOF
  assert_success
  assert_output --partial "Linear issues referenced"
  assert_output --partial "Closes on merge:"
  assert_output --partial "[OPS-51](https://linear.app/example/issue/OPS-51)"
  assert_output --partial "Auto-close on merge (a closing clause in the description)"
  assert_output --partial "Reply with more identifiers to add them."
  refute_output --partial "What Linear issue"
}

@test "sync-refs: managed_comment_body links an identifier that did not resolve" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

@obj issue \
  '.identifier' 'OPS-51' \
  '.url' 'https://linear.app/example/issue/OPS-51' \
  '.title' 'Auto-close on merge'
@obj closing '.id' 'OPS-51' '.where' 'description' '.how' 'clause'
@obj mention '.id' 'OPS-84' '.where' 'comment' '.how' 'mention'
@arr records "$closing" "$mention"
@arr issues "$issue"

managed_comment_body "$records" "$issues" "OPS"
EOF
  assert_success
  assert_output --partial "[OPS-51](https://linear.app/example/issue/OPS-51) — Auto-close on merge"
  assert_output --partial "Mentioned:"
  assert_output --partial "[OPS-84](https://linear.app/example/issue/OPS-84) (named in a comment)"
}

@test "linear__mention_keys: reads every team Linear lists when the key is present, and never the manifest" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

@obj ops ".key" OPS
@obj kaitos ".key" KAITOS
linear__list_teams() { @arr __linear__list_teams__out "$ops" "$kaitos"; println "$__linear__list_teams__out"; }
manifest__get() { echo "BIZ"; }

linear__mention_keys keys
println "$keys"
EOF
  assert_success
  assert_output "(OPS|KAITOS)"
}

@test "linear__mention_keys: falls back to the one team the manifest names without a Linear key, and to nothing when it names none" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset LINEAR_API_KEY
source "$SHELLOPS_DIR/actions/linear/sync-refs"

linear__list_teams() { echo "asked Linear"; return 1; }
manifest__get() { echo "OPS"; }
linear__mention_keys keys
println "named: $keys"
manifest__get() { return 1; }
linear__mention_keys keys
println "unnamed: $keys"
EOF
  assert_success
  assert_line --index 0 "named: (OPS)"
  assert_line --index 1 "unnamed: "
  refute_output --partial "asked Linear"
}

@test "linear__mention_keys: fails loudly when Linear rejects the key" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="bad-token"
source "$SHELLOPS_DIR/actions/linear/sync-refs"

linear__list_teams() { return 1; }
linear__mention_keys keys
EOF
  assert_failure
  assert_output --partial "Linear rejected LINEAR_API_KEY"
}
