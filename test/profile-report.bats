#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # the backticks in the expectations are markdown, not commands

# The forks report action's table, comment and gates. The measuring itself
# is lib/forks, covered by test/forks.api.bats; these cases stub it.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA
  source "$SHELLOPS_DIR/actions/profile/report"
  BASE='[{"command":"test plan","forks":2510,"starts":710},{"command":"install --check","forks":9248,"starts":2541},{"command":"lint","forks":2674,"starts":783}]'
  HEAD='[{"command":"test plan","forks":2343,"starts":634},{"command":"install --check","forks":9300,"starts":2560},{"command":"lint","forks":2674,"starts":783}]'
}

@test "delta: signed head minus base, a dash without a base" {
  run delta 2510 2343
  assert_output -- "-167"
  run delta 100 120
  assert_output "+20"
  run delta 5 5
  assert_output "0"
  run delta "" 120
  assert_output -- "-"
}

@test "print_table: forks then starts, base, head and delta per command" {
  run print_table "$BASE" "$HEAD"
  assert_success
  assert_line --index 1 --regexp '^ Forks +base +head +delta$'
  assert_line --index 3 --regexp '^ ops test plan +2510 +2343 +-167$'
  assert_line --index 4 --regexp '^ ops install --check +9248 +9300 +\+52$'
  assert_line --index 5 --regexp '^ ops lint +2674 +2674 +0$'
  assert_line --index 9 --regexp '^ ops test plan +710 +634 +-76$'
}

@test "print_table: without a base the base and delta columns are dashes" {
  run print_table "$(@arr)" "$HEAD"
  assert_success
  assert_line --index 3 --regexp '^ ops test plan +- +2343 +-$'
}

@test "comment_body: a markdown table with a row per command and the shas" {
  function git() { echo "def5678abcdef0123"; }
  export -f git

  run comment_body "$BASE" "$HEAD" "abc1234567890"
  assert_success
  assert_line --index 0 "## Forks per command"
  assert_line --index 1 "| command | base | head | delta | starts |"
  assert_line --index 3 '| `ops test plan` | 2510 | 2343 | -167 | 634 |'
  assert_line --index 4 '| `ops install --check` | 9248 | 9300 | +52 | 2560 |'
  assert_output --partial 'merge base `abc1234` and this head `def5678`'
  assert_output --partial "never fails the pipeline"
}

@test "measure_tree: one struct per command, in the fixed order, named" {
  function forks__trace() { :; }
  function forks__totals() { printf '{"forks":10,"starts":3}\n'; }
  export -f forks__trace forks__totals

  run measure_tree "$BATS_TEST_TMPDIR"
  assert_success
  assert_equal "$(@len "$output")" 3
  assert_equal "$(@get "$output" '.[0].command')" "test plan"
  assert_equal "$(@get "$output" '.[1].command')" "install --check"
  assert_equal "$(@get "$output" '.[2].forks')" 10
}

@test "sync_comment: no review context is a skip" {
  run sync_comment "$BASE" "$HEAD" abc1234
  assert_success
  assert_output --partial "No code review context"
}

@test "sync_comment: the GitLab merge request iid names the review when the forge one is unset" {
  export CI_MERGE_REQUEST_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run sync_comment "$BASE" "$HEAD" abc1234
  assert_success
  assert_output --partial "Forks comment is current on review 42"
}

@test "sync_comment: no token is a skip" {
  export FORGE_REVIEW_IID=42

  run sync_comment "$BASE" "$HEAD" abc1234
  assert_success
  assert_output --partial "No forge token"
}

@test "sync_comment: syncs the marked comment with the table" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "synced marker=$3" >&2; echo "$4" >&2; echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run sync_comment "$BASE" "$HEAD" abc1234
  assert_success
  assert_output --partial "synced marker=<!-- shellops:profile-forks -->"
  assert_output --partial '| `ops test plan` | 2510 | 2343 | -167 | 634 |'
  assert_output --partial "Forks comment is current on review 42"
}

@test "main: a missing need is a logged skip, not a failure" {
  function kinds__assert_needs() { error "forks needs strace; install with ops install strace"; return 1; }
  function measure_tree() { echo "measured" >&2; }
  export -f kinds__assert_needs measure_tree

  run main
  assert_success
  assert_output --partial "install with ops install strace"
  refute_output --partial "measured"
}
