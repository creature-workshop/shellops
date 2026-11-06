#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # the backticks in the expectations are markdown, not commands

# The profile report as a reader sees it: the tables, the managed comment's
# body, its marker, and the sync with the review.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA PROFILE_VARIANT
  import "$SHELLOPS_DIR/lib/profile/comment.sh"
  BASE='{"forks":[{"command":"install --check","forks":9248,"starts":2541},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}'
  HEAD='{"forks":[{"command":"install --check","forks":9500,"starts":2600},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
  DECL='{"forks":{"install --check":{"forks":9000,"starts":2600},"lint":{"forks":3000,"starts":800},"test plan":{"forks":2600,"starts":700}}}'
  NONE="$(@arr)"
}

@test "__profile__comment__delta: signed head minus base, a dash without a base" {
  run __profile__comment__delta 2510 2343
  assert_output -- "-167"
  run __profile__comment__delta 100 120
  assert_output "+20"
  run __profile__comment__delta 5 5
  assert_output "0"
  run __profile__comment__delta "" 120
  assert_output -- "-"
}

@test "profile__print_tables: one table per profiler, a row per command and measure with base, head and delta" {
  run profile__print_tables "$BASE" "$HEAD"
  assert_success
  assert_line --index 1 --regexp '^ forks +measure +base +head +delta$'
  assert_line --index 3 --regexp '^ ops install --check +forks +9248 +9500 +\+252$'
  assert_line --index 4 --regexp '^ ops install --check +starts +2541 +2600 +\+59$'
  assert_line --index 7 --regexp '^ ops test plan +forks +2510 +2343 +-167$'
}

@test "profile__print_tables: without a base the base and delta columns are dashes" {
  run profile__print_tables "$(@obj)" "$HEAD"
  assert_success
  assert_line --index 3 --regexp '^ ops install --check +forks +- +9500 +-$'
}

@test "profile__comment__body: a markdown table per profiler, the verdict and the shas" {
  function git() { echo "def5678abcdef0123"; }
  export -f git

  run profile__comment__body "$BASE" "$HEAD" "abc1234567890" "$NONE"
  assert_success
  assert_line --index 0 "## forks per command"
  assert_line --index 1 "| command | measure | base | head | delta |"
  assert_line --index 3 '| `ops install --check` | forks | 9248 | 9500 | +252 |'
  assert_line --index 4 '| `ops install --check` | starts | 2541 | 2600 | +59 |'
  assert_output --partial 'Within the merge base and `.ops/config/profiling.yaml`'"'"'s ceilings.'
  assert_output --partial 'merge base `abc1234` and this head `def5678`'
  assert_output --partial "fails the pipeline when a command costs more"
}

@test "profile__comment__body: lists each breach as a bullet under the gate's heading" {
  function git() { echo "def5678abcdef0123"; }
  export -f git

  __over='{"forks":[{"command":"install --check","forks":10500,"starts":2900},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
  run profile__comment__body "$BASE" "$__over" "abc1234567890" "$(profile__breaches "$BASE" "$__over" "$DECL")"
  assert_success
  assert_output --partial "**Over the gate:**"
  assert_output --partial "- ops install --check: 10500 forks, above the merge base's 9248 by more than 10%"
  assert_output --partial "- ops install --check: 10500 forks, above profiling.yaml's 9000"
}

@test "profile__sync_comment: no review context is a skip" {
  run profile__sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "No code review context"
}

@test "profile__sync_comment: the GitLab merge request iid names the review when the forge one is unset" {
  export CI_MERGE_REQUEST_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run profile__sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "Profile comment is current on review 42"
}

@test "profile__sync_comment: no token is a skip" {
  export FORGE_REVIEW_IID=42

  run profile__sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "No forge token"
}

@test "profile__sync_comment: syncs the marked comment with the table" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "synced marker=$3" >&2; echo "$4" >&2; echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run profile__sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "synced marker=<!-- shellops:profile-report -->"
  assert_output --partial '| `ops test plan` | forks | 2510 | 2343 | -167 |'
  assert_output --partial "Profile comment is current on review 42"
}

@test "profile__comment__body: under the variant, both columns are this head's, the verdict names it, and the status is no row" {
  function git() { echo "def5678abcdef0123"; }
  export -f git
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt

  run profile__comment__body '{"forks":[{"command":"lint","forks":2674,"starts":783,"status":0}]}' '{"forks":[{"command":"lint","forks":12,"starts":3,"status":0}]}' "" "$NONE"
  assert_success
  assert_output --partial 'on this head `def5678`: the base column as is, the head column under `STRUCTS_BACKEND=silt`'
  assert_output --partial 'Within this head without STRUCTS_BACKEND=silt and `.ops/config/profiling.yaml`'"'"'s ceilings.'
  assert_output --partial 'when `STRUCTS_BACKEND=silt` makes a command cost more'
  refute_output --partial '| status |'
}

@test "profile__marker: the plain report's, or one that names the variant" {
  run profile__marker
  assert_output "<!-- shellops:profile-report -->"
  PROFILE_VARIANT=STRUCTS_BACKEND=silt run profile__marker
  assert_output "<!-- shellops:profile-report:STRUCTS_BACKEND=silt -->"
}

@test "profile__sync_comment: under the variant, the comment is marked with the assignment" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "synced marker=$3" >&2; echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run profile__sync_comment "$BASE" "$HEAD" "" "$NONE"
  assert_success
  assert_output --partial "synced marker=<!-- shellops:profile-report:STRUCTS_BACKEND=silt -->"
}
