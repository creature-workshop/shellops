#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  unset CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_LABELS CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
}

@test "mentions: linear__review_mentions reads title, body, comments, and branch" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
export CI_MERGE_REQUEST_SOURCE_BRANCH_NAME="feat/ops-99-branch"

@obj review '.title' 'touch OPS-10' '.body' 'See OPS-51'
@obj managed '.body' "$(linear__prompt_marker)
- [OPS-77](https://example/OPS-77)"
@obj human '.body' 'OPS-84'
@arr comments "$managed" "$human"

@to_json __shown "$(linear__review_mentions "$review" "$comments" "OPS")"; println "$__shown"
EOF
  assert_success
  assert_struct '["OPS-10","OPS-51","OPS-84","OPS-99"]'
}

@test "mentions: a review with real conversation on it names everything brought up" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
forge__load_adaptor gitlab
source "$TEST_DIR/helpers/http_mock.bash"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-conversation.json"

@obj options '.review_number' '147' '.token' 'test'
comments="\$(forge__list_review_comments "\$options")"
@obj review '.title' 'Rename prompt-refs' '.body' 'Closes OPS-322'

@to_json __shown \"\$(linear__review_mentions "\$review" "\$comments" "OPS")\"; println \"\$__shown\"
find_prompt="\$(forge__find_managed_comment "\$comments" "\$(linear__prompt_marker)")"
@get prompt_id "\$find_prompt" '.id'
println "\$prompt_id"
EOF
  assert_success
  # Everything the conversation names, wherever it named it. OPS-777 is the
  # exception that proves the rule: it appears only in the managed comment, which
  # is this action's own output, and reading it back would pin a reference the
  # author had already removed. The marker written into a reply's prose must not
  # make that reply the managed one either.
  assert_line --index 0 '["OPS-322","OPS-342","OPS-343","OPS-51","OPS-84"]'
  assert_line --index 1 "gid://gitlab/Note/4607"
}

@test "mentions: linear__review_mentions counts an issue a comment brings up in passing" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

@obj review '.title' 'feat' '.body' 'Closes OPS-322'
@obj prose '.body' 'Filed OPS-342 for the repo-wide move; see also OPS-343.'
@arr comments "$prose"

@to_json __shown "$(linear__review_mentions "$review" "$comments" "OPS")"; println "$__shown"
EOF
  assert_success
  assert_struct '["OPS-322","OPS-342","OPS-343"]'
}

@test "mentions: linear__review_mentions takes a comment that is only identifiers" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

@obj review '.title' 'feat' '.body' 'no refs here'
@obj answer '.body' 'OPS-51, OPS-84'
@arr comments "$answer"

@to_json __shown "$(linear__review_mentions "$review" "$comments" "OPS")"; println "$__shown"
EOF
  assert_success
  assert_struct '["OPS-51","OPS-84"]'
}

@test "mentions: linear__review_mentions does not care how a comment words it" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

@obj review '.title' 'feat' '.body' 'no refs here'
@obj declared '.body' 'This also closes OPS-84 as a side effect.'
@arr comments "$declared"

@to_json __shown "$(linear__review_mentions "$review" "$comments" "OPS")"; println "$__shown"
EOF
  assert_success
  # Whether the review closes it is linear/close-mentioned-issues' question. Here
  # it is a mention like any other.
  assert_struct '["OPS-84"]'
}

@test "mentions: linear__review_mentions ignores a backtick span" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
unset GITHUB_HEAD_REF CI_MERGE_REQUEST_SOURCE_BRANCH_NAME

@obj review '.title' 'feat' '.body' 'Write `OPS-51` as an example. Refs OPS-10.'
@arr none
@to_json __shown "$(linear__review_mentions "$review" "$none" "OPS")"; println "$__shown"
EOF
  assert_success
  assert_struct '["OPS-10"]'
}


@test "mentions: linear__review_mention_records says where and how each id was named, and leaves the prompt comment out" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
export CI_MERGE_REQUEST_SOURCE_BRANCH_NAME="feat/ops-99-branch"

@obj review '.title' 'touch OPS-10' '.body' 'Closes OPS-51. See OPS-84.'
@obj managed '.body' "$(linear__prompt_marker)
- [OPS-77](https://example/OPS-77)"
@obj answer '.body' 'OPS-84'
@arr comments "$managed" "$answer"
@obj thread '.body' 'OPS-412'
@arr threads "$thread"
@arr commits "fix: it

Closes:
- OPS-13"

records="$(linear__review_mention_records "$review" "$comments" "$threads" "$commits" "OPS")"
@len count "$records"
at=0
while [ "$at" -lt "$count" ]; do
  @get id "$records" ".[$at].id"; @get where "$records" ".[$at].where"; @get how "$records" ".[$at].how"
  println "$id $where $how"
  at=$((at + 1))
done
EOF
  assert_success
  assert_line "OPS-10 title mention"
  assert_line "OPS-51 description clause"
  assert_line "OPS-84 description mention"
  assert_line "OPS-99 branch mention"
  assert_line "OPS-13 commit list"
  assert_line "OPS-84 comment reply"
  assert_line "OPS-412 thread mention"
  refute_output --partial "OPS-77"
}

@test "mentions: linear__review_mention_records names nothing without a team key" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/linear/mentions.sh"
@obj review '.title' 'touch OPS-10' '.body' 'Closes OPS-51'
@arr none
@to_json __shown "$(linear__review_mention_records "$review" "$none" "$none" "$none" "")"; println "$__shown"
EOF
  assert_success
  assert_struct '[]'
}
