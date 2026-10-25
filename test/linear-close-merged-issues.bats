#!/usr/bin/env bats
# Each case runs its script in a child shell, so the expressions inside the
# single-quoted bodies are meant to stay unexpanded here.
#
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

# Each case sources the action in a child shell, where the guard on $0 keeps
# main from running, and stubs Linear and the forge at the function level: what
# is under test is how the action judges what they answer, never the requests
# underneath. The run is on GitLab, whose adaptor is loaded before the review
# stub so that the stub is the function the facade reaches. The stubs answer
# from the two fixture pages beside this suite.
with_action() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export TEST_DIR="$TEST_DIR"
export LINEAR_API_KEY="\${LINEAR_API_KEY-test-key}"
export FORGE_ADMIN_TOKEN="\${FORGE_ADMIN_TOKEN-test-token}"
export SHELLOPS_FORGE=gitlab
export GITLAB_API_BASE="https://gitlab.example.com"
export CI_PROJECT_PATH=ksoft/shellops
source "$SHELLOPS_DIR/actions/linear/close-merged-issues"
forge__load_adaptor gitlab

linear__list_teams() { jq -c ".data.teams.nodes" "$TEST_DIR/fixtures/linear/teams.json"; }
linear__list_issues() {
  jq -c -s "[.[] | .data.issues.nodes[]]" \
    "$TEST_DIR/fixtures/linear/issues-with-attachment-page-1.json" \
    "$TEST_DIR/fixtures/linear/issues-with-attachment-page-2.json"
}
gitlab_get_review() {
  printf "%s %s/%s\n" "\$(@get "\$1" ".review_number")" "\$(@get "\$1" ".owner")" "\$(@get "\$1" ".repo")" >> "$BATS_TEST_TMPDIR/reviews-asked"
  case "\$(@get "\$1" ".review_number")" in
    645|650|507|642) @obj ".state" merged ;;
    495) @obj ".state" closed ;;
    643) @obj ".state" opened ;;
    *) error "GitLab merge request not found"; return 1 ;;
  esac
}
linear__update_issue_state() { printf "%s %s\n" "\$1" "\$2" >> "$BATS_TEST_TMPDIR/states-written"; }
linear__add_comment() { printf "%s %s\n" "\$1" "\$2" >> "$BATS_TEST_TMPDIR/comments-written"; }

$1
EOF
}

@test "comment_body: opens with the recordkeeper's dated line and names every code review in backticks" {
  run with_action '
comment_body "$(@arr "ksoft/shellops!645" "ksoft/shellops!650")"
'
  assert_success
  assert_output "recordkeeper, $(date -u +%Y-%m-%d): every code review on this ticket is merged: \`ksoft/shellops!645\`, \`ksoft/shellops!650\`. Done."
}

@test "close-merged-issues --dry-run: names the finished issue and the ones for a person, says nothing of the rest, and writes nothing" {
  run with_action '
main --dry-run
test ! -e "$BATS_TEST_TMPDIR/states-written"
test ! -e "$BATS_TEST_TMPDIR/comments-written"
'
  assert_success
  assert_output --partial "Read 6 issues with a link to https://gitlab.example.com."
  assert_output --partial "4 of them link to a code review of ksoft/shellops."
  assert_output --partial "Would move OPS-1 to Done: ksoft/shellops!645, ksoft/shellops!650."
  assert_output --partial "Left for a person: OPS-2. Not merged: ksoft/shellops!495 closed. Merged: ksoft/shellops!507."
  assert_output --partial "Left for a person: OPS-5. Not merged: ksoft/operations/agents!999 unknown. Merged: ksoft/shellops!507."
  assert_output --partial "Finished: 1. Left for a person: 2."
  refute_output --partial "OPS-3"
  refute_output --partial "SITE-4"
  refute_output --partial "OPS-6"
}

@test "close-merged-issues: an issue whose reviews are all another repository'"'"'s is never judged, and the forge is never asked about them" {
  run with_action '
main --dry-run > /dev/null 2>&1
sort "$BATS_TEST_TMPDIR/reviews-asked"
'
  assert_success
  refute_line --partial "ksoft/strata"
  assert_line "999 ksoft/operations/agents"
}

@test "close-merged-issues: reads the issues in the three started states, by the names Linear gives them" {
  run with_action '
linear__list_issues() { printf "states: %s\n" "$(printf "%s" "$1" | jq -c .filter.state.name.in)" >&2; @arr; }
main --dry-run
'
  assert_success
  assert_line 'states: ["In Progress","In Review","Landing"]'
  assert_line "Finished: 0. Left for a person: 0."
}

@test "close-merged-issues: asks the forge for each code review under its own owner and repository" {
  run with_action '
main --dry-run > /dev/null 2>&1
sort "$BATS_TEST_TMPDIR/reviews-asked"
'
  assert_success
  assert_line "645 ksoft/shellops"
  assert_line "999 ksoft/operations/agents"
  refute_line --partial "ksoft/site"
  refute_line --partial "ksoft/strata"
}

@test "close-merged-issues: moves the finished issue to its team's Done state, then comments naming the merged code reviews" {
  run with_action '
main
echo "states: $(cat "$BATS_TEST_TMPDIR/states-written")"
echo "comments: $(cat "$BATS_TEST_TMPDIR/comments-written")"
'
  assert_success
  assert_output --partial "Moved OPS-1 to Done: ksoft/shellops!645, ksoft/shellops!650."
  assert_output --partial "states: issue-ops-1-uuid state-done"
  assert_output --partial "comments: issue-ops-1-uuid recordkeeper, $(date -u +%Y-%m-%d): every code review on this ticket is merged: \`ksoft/shellops!645\`, \`ksoft/shellops!650\`. Done."
  refute_output --partial "issue-ops-2-uuid"
  refute_output --partial "issue-ops-5-uuid"
}

@test "close-merged-issues: a team with no Done state leaves its finished issue as it is, and says so" {
  run with_action '
linear__list_teams() { @arr "$(@obj ".key" OPS ".states" "$(@obj ".nodes" "$(@arr)")")"; }
main
test ! -e "$BATS_TEST_TMPDIR/states-written"
'
  assert_success
  assert_output --partial "Left as it is: OPS-1. Team OPS has no Done state."
}

@test "close-merged-issues: skips when LINEAR_API_KEY is unset" {
  run with_action '
unset LINEAR_API_KEY
main
'
  assert_success
  assert_output --partial "LINEAR_API_KEY not set, skipping."
}

@test "close-merged-issues: skips when FORGE_ADMIN_TOKEN is unset" {
  run with_action '
unset FORGE_ADMIN_TOKEN
main
'
  assert_success
  assert_output --partial "FORGE_ADMIN_TOKEN not set, skipping."
}

@test "close-merged-issues: fails loudly when Linear rejects the API key" {
  run with_action '
linear__list_teams() { return 1; }
main
'
  assert_failure
  assert_output --partial "Linear rejected LINEAR_API_KEY"
}

@test "issue_filter: the started states by name and an attachment on this forge, in Linear's own shape" {
  run with_action '
issue_filter "https://gitlab.example.com" | jq -c .
'
  assert_success
  assert_output '{"state":{"name":{"in":["In Progress","In Review","Landing"]}},"attachments":{"url":{"contains":"https://gitlab.example.com"}}}'
}
