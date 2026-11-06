#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # the backticks in the expectations are markdown, not commands

# The profile report action's tables, comment and gate over what a profiling
# declaration names. The measuring itself is each profiler's, covered by
# test/forks.api.bats and test/profile.api.bats, and the declaration is
# lib/profile/_declaration.sh, covered by test/profile.declaration.bats; these
# cases stub both.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA
  source "$SHELLOPS_DIR/actions/profile/report"
  BASE='{"forks":[{"command":"install --check","forks":9248,"starts":2541},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}'
  HEAD='{"forks":[{"command":"install --check","forks":9500,"starts":2600},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
  DECL='{"forks":{"install --check":{"forks":9000,"starts":2600},"lint":{"forks":3000,"starts":800},"test plan":{"forks":2600,"starts":700}}}'
  NONE="$(@arr)"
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

@test "print_tables: one table per profiler, a row per command and measure with base, head and delta" {
  run print_tables "$BASE" "$HEAD"
  assert_success
  assert_line --index 1 --regexp '^ forks +measure +base +head +delta$'
  assert_line --index 3 --regexp '^ ops install --check +forks +9248 +9500 +\+252$'
  assert_line --index 4 --regexp '^ ops install --check +starts +2541 +2600 +\+59$'
  assert_line --index 7 --regexp '^ ops test plan +forks +2510 +2343 +-167$'
}

@test "print_tables: without a base the base and delta columns are dashes" {
  run print_tables "$(@obj)" "$HEAD"
  assert_success
  assert_line --index 3 --regexp '^ ops install --check +forks +- +9500 +-$'
}

@test "comment_body: a markdown table per profiler, the verdict and the shas" {
  function git() { echo "def5678abcdef0123"; }
  export -f git

  run comment_body "$BASE" "$HEAD" "abc1234567890" "$NONE"
  assert_success
  assert_line --index 0 "## forks per command"
  assert_line --index 1 "| command | measure | base | head | delta |"
  assert_line --index 3 '| `ops install --check` | forks | 9248 | 9500 | +252 |'
  assert_line --index 4 '| `ops install --check` | starts | 2541 | 2600 | +59 |'
  assert_output --partial 'Within the merge base and `.ops/config/profiling.yaml`'"'"'s ceilings.'
  assert_output --partial 'merge base `abc1234` and this head `def5678`'
  assert_output --partial "fails the pipeline when a command costs more"
}

@test "comment_body: lists each breach as a bullet under the gate's heading" {
  function git() { echo "def5678abcdef0123"; }
  export -f git

  __over='{"forks":[{"command":"install --check","forks":10500,"starts":2900},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
  run comment_body "$BASE" "$__over" "abc1234567890" "$(breaches "$BASE" "$__over" "$DECL")"
  assert_success
  assert_output --partial "**Over the gate:**"
  assert_output --partial "- ops install --check: 10500 forks, above the merge base's 9248 by more than 10%"
  assert_output --partial "- ops install --check: 10500 forks, above profiling.yaml's 9000"
}

@test "breaches: one line per command and measure above the merge base, and one per ceiling passed" {
  run breaches "$BASE" '{"forks":[{"command":"install --check","forks":10500,"starts":2900},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}' "$DECL"
  assert_success
  assert_equal "$(@len "$output")" 4
  assert_equal "$(@get "$output" '.[0]')" "ops install --check: 10500 forks, above the merge base's 9248 by more than 10%"
  assert_equal "$(@get "$output" '.[1]')" "ops install --check: 10500 forks, above profiling.yaml's 9000"
  assert_equal "$(@get "$output" '.[2]')" "ops install --check: 2900 starts, above the merge base's 2541 by more than 10%"
  assert_equal "$(@get "$output" '.[3]')" "ops install --check: 2900 starts, above profiling.yaml's 2600"
}

@test "breaches: a rise within the slack of the merge base is not a breach" {
  run breaches "$BASE" '{"forks":[{"command":"install --check","forks":10000,"starts":2700},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}' "$(@obj)"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "above_slack: true past the slack, false within it or below" {
  run above_slack 18500 16485
  assert_output true
  run above_slack 17000 16485
  assert_output false
  run above_slack 16000 16485
  assert_output false
}

@test "breaches: empty when every command is at or under the base and the ceilings" {
  run breaches "$HEAD" "$HEAD" "$(@obj)"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "breaches: without a base, only the ceilings hold" {
  run breaches "$(@obj)" "$HEAD" "$DECL"
  assert_success
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0]')" "ops install --check: 9500 forks, above profiling.yaml's 9000"
}

@test "breaches: a ceiling naming a measure the profiler does not report is a breach" {
  run breaches "$(@obj)" "$HEAD" '{"forks":{"lint":{"forks":3000,"wall":5}}}'
  assert_success
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0]')" "ops lint: profiling.yaml names a measure 'wall' that forks does not report"
}

@test "report_breaches: quiet and successful with none, each one an error and a failure otherwise" {
  run report_breaches "$NONE"
  assert_success
  assert_output ""

  run report_breaches "$(breaches "$(@obj)" "$HEAD" "$DECL")"
  assert_failure
  assert_output --partial "ops install --check: 9500 forks, above profiling.yaml's 9000"
  assert_output --partial "raise its ceiling there in a merge request that says why"
}

@test "measure_tree: the declared commands under each profiler, each row its totals with the command named" {
  function warm_tree() { :; }
  function profile__run() { :; }
  function profile__totals() { printf '{"forks":10,"starts":3}\n'; }
  export -f warm_tree profile__run profile__totals

  run measure_tree "$BATS_TEST_TMPDIR" "$DECL"
  assert_success
  assert_equal "$(@keys "$output")" '["forks"]'
  assert_equal "$(@len "$(@get "$output" '.forks')")" 3
  assert_equal "$(@get "$output" '.forks[0].command')" "install --check"
  assert_equal "$(@get "$output" '.forks[1].command')" "lint"
  assert_equal "$(@get "$output" '.forks[2].forks')" 10
  assert_equal "$(@get "$output" '.forks[0].status')" 0
}

@test "shellops_of: the tree itself when it is shellops, this shellops otherwise" {
  run shellops_of "$SHELLOPS_DIR"
  assert_output "$SHELLOPS_DIR"
  run shellops_of "$BATS_TEST_TMPDIR"
  assert_output "$SHELLOPS_DIR"
}

@test "sync_comment: no review context is a skip" {
  run sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "No code review context"
}

@test "sync_comment: the GitLab merge request iid names the review when the forge one is unset" {
  export CI_MERGE_REQUEST_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "Profile comment is current on review 42"
}

@test "sync_comment: no token is a skip" {
  export FORGE_REVIEW_IID=42

  run sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "No forge token"
}

@test "sync_comment: syncs the marked comment with the table" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "synced marker=$3" >&2; echo "$4" >&2; echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run sync_comment "$BASE" "$HEAD" abc1234 "$NONE"
  assert_success
  assert_output --partial "synced marker=<!-- shellops:profile-report -->"
  assert_output --partial '| `ops test plan` | forks | 2510 | 2343 | -167 |'
  assert_output --partial "Profile comment is current on review 42"
}

@test "main: a repository that declares nothing measures nothing and passes" {
  function profile__declaration() { @obj; }
  function measure_tree() { echo "measured" >&2; }
  export -f profile__declaration measure_tree

  run main
  assert_success
  assert_output --partial "nothing to measure"
  refute_output --partial "measured"
}

@test "main: a missing need is a logged skip, not a failure" {
  function profile__declaration() { println "$DECL"; }
  function kinds__assert_needs() { error "forks needs strace; install with ops install strace"; return 1; }
  function measure_tree() { echo "measured" >&2; }
  export -f profile__declaration kinds__assert_needs measure_tree

  run main
  assert_success
  assert_output --partial "install with ops install strace"
  refute_output --partial "measured"
}

@test "main: a head within the base and the ceilings passes; one above the base fails the job" {
  function profile__declaration() { println "$DECL"; }
  function kinds__assert_needs() { :; }
  function measure_base() { println "$BASE"; }
  function sync_comment() { echo "synced" >&2; }
  export -f profile__declaration kinds__assert_needs measure_base sync_comment
  export FORGE_REVIEW_BASE_SHA=abc1234

  function measure_head() { println "$BASE"; }
  export -f measure_head
  run main
  assert_failure
  assert_output --partial "ops install --check: 9248 forks, above profiling.yaml's 9000"

  function measure_head() { println '{"forks":[{"command":"install --check","forks":8000,"starts":2500},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'; }
  export -f measure_head
  run main
  assert_success
  assert_output --partial "synced"
}

@test "measure_head: this head is measured as a fresh worktree with its submodules checked out, and stdout is the measurement alone" {
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  GIT_REPO="$(git__fixture_repo_with_submodule "$BATS_TEST_TMPDIR/main" vendor/sub)"
  export GIT_REPO
  function measure_tree() {
    if [ "$1" = "$GIT_REPO" ]; then println "the checkout itself"; return 0; fi
    if [ -e "$1/vendor/sub/.git" ]; then println present; else println missing; fi
  }
  export -f measure_tree

  PROJ="$GIT_REPO" run --separate-stderr measure_head "$DECL"
  assert_success
  assert_output "present"
}

@test "measure_commit: a measurement that fails still removes its worktree, and the failure is the call's" {
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  GIT_REPO="$(git__fixture_tagged_repo "$BATS_TEST_TMPDIR/main")"
  export GIT_REPO
  function measure_tree() {
    printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/measured_in"
    return 3
  }
  export -f measure_tree

  run measure_commit "$(git -C "$GIT_REPO" rev-parse HEAD)" "$DECL"
  assert_failure 3
  assert [ ! -e "$(cat "$BATS_TEST_TMPDIR/measured_in")" ]
  assert_equal "$(git -C "$GIT_REPO" worktree list | wc -l)" 1
}

@test "measure_base: the base's submodules are checked out before it is measured, and stdout is the measurement alone" {
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  GIT_REPO="$(git__fixture_repo_with_submodule "$BATS_TEST_TMPDIR/main" vendor/sub)"
  export GIT_REPO
  function measure_tree() {
    if [ -e "$1/vendor/sub/.git" ]; then println present; else println missing; fi
  }
  export -f measure_tree

  run --separate-stderr measure_base "$(git -C "$GIT_REPO" rev-parse HEAD)" "$DECL"
  assert_success
  assert_output "present"
}

@test "measure_command: the row carries the command's exit status, and the command runs under the assignment" {
  function profile__run() { printf '%s\n' "$4" > "$BATS_TEST_TMPDIR/first_word"; return 3; }
  function profile__totals() { printf '{"forks":10,"starts":3}\n'; }
  export -f profile__run profile__totals

  __measure_tree__UNDER=STRUCTS_BACKEND=silt run measure_command '"lint"' forks "$BATS_TEST_TMPDIR"
  assert_success
  assert_equal "$(@get "$output" '.status')" 3
  assert_equal "$(@get "$output" '.command')" lint
  assert_equal "$(cat "$BATS_TEST_TMPDIR/first_word")" "STRUCTS_BACKEND=silt"

  __measure_tree__UNDER="" run measure_command '"lint"' forks "$BATS_TEST_TMPDIR"
  assert_success
  assert_equal "$(cat "$BATS_TEST_TMPDIR/first_word")" "SHELLOPS_DIR=$SHELLOPS_DIR"
}

@test "measure_columns: without the variant, the merge base is the base column and this head the head column" {
  function measure_head() { println "$HEAD"; }
  function measure_base() { println "$BASE"; }
  export -f measure_head measure_base
  export FORGE_REVIEW_BASE_SHA=abc1234567890

  run --separate-stderr measure_columns "$DECL"
  assert_success
  assert_equal "$(@get "$output" '.base_sha')" "abc1234567890"
  assert_equal "$(@get "$output" '.base.forks[0].forks')" 9248
  assert_equal "$(@get "$output" '.head.forks[0].forks')" 9500
}

@test "measure_columns: under the variant, this head is measured as is and under the assignment, on the same commit" {
  function git__worktree_head() { echo "def5678abcdef0123"; }
  function measure_commit() { printf '{"forks":[{"command":"lint","forks":7,"starts":2,"status":0,"under":"%s"}]}\n' "${3-}"; }
  export -f git__worktree_head measure_commit
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt

  run --separate-stderr measure_columns "$DECL"
  assert_success
  assert_equal "$(@get "$output" '.base_sha')" "def5678abcdef0123"
  assert_equal "$(@get "$output" '.base.forks[0].under')" ""
  assert_equal "$(@get "$output" '.head.forks[0].under')" "STRUCTS_BACKEND=silt"
}

@test "breaches: a command that exits non-zero where the base's run exited zero is a breach" {
  __base='{"forks":[{"command":"lint","forks":2674,"starts":783,"status":0}]}'
  __head='{"forks":[{"command":"lint","forks":12,"starts":3,"status":1}]}'
  run breaches "$__base" "$__head" "$(@obj)"
  assert_success
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0]')" "ops lint: exits 1, and 0 on the merge base"

  run breaches '{"forks":[{"command":"lint","forks":2674,"starts":783,"status":2}]}' "$__head" "$(@obj)"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "breaches: under the variant, the lines name the assignment" {
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt
  __base='{"forks":[{"command":"lint","forks":2674,"starts":783,"status":0}]}'
  __head='{"forks":[{"command":"lint","forks":3500,"starts":783,"status":1}]}'
  run breaches "$__base" "$__head" "$(@obj)"
  assert_success
  assert_equal "$(@len "$output")" 2
  assert_equal "$(@get "$output" '.[0]')" "ops lint: 3500 forks, above 2674 without STRUCTS_BACKEND=silt by more than 10%"
  assert_equal "$(@get "$output" '.[1]')" "ops lint: exits 1 under STRUCTS_BACKEND=silt, and 0 without"
}

@test "comment_body: under the variant, both columns are this head's, the verdict names it, and the status is no row" {
  function git() { echo "def5678abcdef0123"; }
  export -f git
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt

  run comment_body '{"forks":[{"command":"lint","forks":2674,"starts":783,"status":0}]}' '{"forks":[{"command":"lint","forks":12,"starts":3,"status":0}]}' "" "$NONE"
  assert_success
  assert_output --partial 'on this head `def5678`: the base column as is, the head column under `STRUCTS_BACKEND=silt`'
  assert_output --partial 'Within this head without STRUCTS_BACKEND=silt and `.ops/config/profiling.yaml`'"'"'s ceilings.'
  assert_output --partial 'when `STRUCTS_BACKEND=silt` makes a command cost more'
  refute_output --partial '| status |'
}

@test "marker: the plain report's, or one that names the variant" {
  run marker
  assert_output "<!-- shellops:profile-report -->"
  PROFILE_VARIANT=STRUCTS_BACKEND=silt run marker
  assert_output "<!-- shellops:profile-report:STRUCTS_BACKEND=silt -->"
}

@test "sync_comment: under the variant, the comment is marked with the assignment" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt
  function forge__list_review_comments() { @arr; }
  function forge__sync_managed_comment() { echo "synced marker=$3" >&2; echo "77"; }
  export -f forge__list_review_comments forge__sync_managed_comment

  run sync_comment "$BASE" "$HEAD" "" "$NONE"
  assert_success
  assert_output --partial "synced marker=<!-- shellops:profile-report:STRUCTS_BACKEND=silt -->"
}
