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

review="$(@obj '.title' 'touch OPS-10' '.body' 'See OPS-51')"
managed="$(@obj '.body' "$(linear__prompt_marker)
- [OPS-77](https://example/OPS-77)")"
human="$(@obj '.body' 'OPS-84')"
comments="$(@push "$(@push "$(@arr)" "$managed")" "$human")"

linear__review_mentions "$review" "$comments" "OPS" | jq -c .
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

options="\$(@set '{}' '.review_number' '147' '.token' 'test')"
comments="\$(forge__list_review_comments "\$options")"
review="\$(@obj '.title' 'Rename prompt-refs' '.body' 'Closes OPS-322')"

linear__review_mentions "\$review" "\$comments" "OPS" | jq -c .
find_prompt="\$(forge__find_managed_comment "\$comments" "\$(linear__prompt_marker)")"
@get "\$find_prompt" '.id'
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

review="$(@obj '.title' 'feat' '.body' 'Closes OPS-322')"
prose="$(@obj '.body' 'Filed OPS-342 for the repo-wide move; see also OPS-343.')"
comments="$(@push "$(@arr)" "$prose")"

linear__review_mentions "$review" "$comments" "OPS" | jq -c .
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

review="$(@obj '.title' 'feat' '.body' 'no refs here')"
answer="$(@obj '.body' 'OPS-51, OPS-84')"
comments="$(@push "$(@arr)" "$answer")"

linear__review_mentions "$review" "$comments" "OPS" | jq -c .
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

review="$(@obj '.title' 'feat' '.body' 'no refs here')"
declared="$(@obj '.body' 'This also closes OPS-84 as a side effect.')"
comments="$(@push "$(@arr)" "$declared")"

linear__review_mentions "$review" "$comments" "OPS" | jq -c .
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

review="$(@obj '.title' 'feat' '.body' 'Write `OPS-51` as an example. Refs OPS-10.')"
linear__review_mentions "$review" "$(@arr)" "OPS" | jq -c .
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

review="$(@obj '.title' 'touch OPS-10' '.body' 'Closes OPS-51. See OPS-84.')"
managed="$(@obj '.body' "$(linear__prompt_marker)
- [OPS-77](https://example/OPS-77)")"
answer="$(@obj '.body' 'OPS-84')"
comments="$(@arr "$managed" "$answer")"
threads="$(@arr "$(@obj '.body' 'OPS-412')")"
commits="$(@arr "fix: it

Closes:
- OPS-13")"

linear__review_mention_records "$review" "$comments" "$threads" "$commits" "OPS" | jq -r '.[] | [.id, .where, .how] | join(" ")'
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
review="$(@obj '.title' 'touch OPS-10' '.body' 'Closes OPS-51')"
linear__review_mention_records "$review" "$(@arr)" "$(@arr)" "$(@arr)" "" | jq -c .
EOF
  assert_success
  assert_struct '[]'
}
