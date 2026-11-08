#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # the backticks in the expectations are markdown, not commands

# The gate over a profile report: the breach lines for a head above the base
# column, above a ceiling, with a ceiling the profiler does not report, or
# failing where the base column's run passed, and how the lines read under
# the variant.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA PROFILE_VARIANT
  import "$SHELLOPS_DIR/lib/profile/gate.sh"
  BASE='{"forks":[{"command":"install --check","forks":9248,"starts":2541},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}'
  HEAD='{"forks":[{"command":"install --check","forks":9500,"starts":2600},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
  DECL='{"forks":{"install --check":{"forks":9000,"starts":2600},"lint":{"forks":3000,"starts":800},"test plan":{"forks":2600,"starts":700}}}'
}

@test "profile__breaches: one line per command and measure above the merge base, and one per ceiling passed" {
  run profile__breaches "$BASE" '{"forks":[{"command":"install --check","forks":10500,"starts":2900},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}' "$DECL"
  assert_success
  @len at1 "$output"
  assert_equal "$at1" 4
  @get at2 "$output" '.[0]'
  assert_equal "$at2" "ops install --check: 10500 forks, above the merge base's 9248 by more than 10%"
  @get at3 "$output" '.[1]'
  assert_equal "$at3" "ops install --check: 10500 forks, above profiling.yaml's 9000"
  @get at4 "$output" '.[2]'
  assert_equal "$at4" "ops install --check: 2900 starts, above the merge base's 2541 by more than 10%"
  @get at5 "$output" '.[3]'
  assert_equal "$at5" "ops install --check: 2900 starts, above profiling.yaml's 2600"
}

@test "profile__breaches: a rise within the slack of the merge base is not a breach" {
  @obj at6
  run profile__breaches "$BASE" '{"forks":[{"command":"install --check","forks":10000,"starts":2700},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}' "$at6"
  assert_success
  @len at7 "$output"
  assert_equal "$at7" 0
}

@test "__profile__gate__above_slack: true past the slack, false within it or below" {
  run __profile__gate__above_slack 18500 16485
  assert_output true
  run __profile__gate__above_slack 17000 16485
  assert_output false
  run __profile__gate__above_slack 16000 16485
  assert_output false
}

@test "profile__breaches: empty when every command is at or under the base and the ceilings" {
  @obj at8
  run profile__breaches "$HEAD" "$HEAD" "$at8"
  assert_success
  @len at9 "$output"
  assert_equal "$at9" 0
}

@test "profile__breaches: without a base, only the ceilings hold" {
  @obj at10
  run profile__breaches "$at10" "$HEAD" "$DECL"
  assert_success
  @len at11 "$output"
  assert_equal "$at11" 1
  @get at12 "$output" '.[0]'
  assert_equal "$at12" "ops install --check: 9500 forks, above profiling.yaml's 9000"
}

@test "profile__breaches: a ceiling naming a measure the profiler does not report is a breach" {
  @obj at13
  run profile__breaches "$at13" "$HEAD" '{"forks":{"lint":{"forks":3000,"wall":5}}}'
  assert_success
  @len at14 "$output"
  assert_equal "$at14" 1
  @get at15 "$output" '.[0]'
  assert_equal "$at15" "ops lint: profiling.yaml names a measure 'wall' that forks does not report"
}

@test "profile__breaches: a command that exits non-zero where the base's run exited zero is a breach" {
  __base='{"forks":[{"command":"lint","forks":2674,"starts":783,"status":0}]}'
  __head='{"forks":[{"command":"lint","forks":12,"starts":3,"status":1}]}'
  @obj at16
  run profile__breaches "$__base" "$__head" "$at16"
  assert_success
  @len at17 "$output"
  assert_equal "$at17" 1
  @get at18 "$output" '.[0]'
  assert_equal "$at18" "ops lint: exits 1, and 0 on the merge base"

  @obj at19
  run profile__breaches '{"forks":[{"command":"lint","forks":2674,"starts":783,"status":2}]}' "$__head" "$at19"
  assert_success
  @len at20 "$output"
  assert_equal "$at20" 0
}

@test "profile__breaches: under the variant, the lines name the assignment" {
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt
  __base='{"forks":[{"command":"lint","forks":2674,"starts":783,"status":0}]}'
  __head='{"forks":[{"command":"lint","forks":3500,"starts":783,"status":1}]}'
  @obj at21
  run profile__breaches "$__base" "$__head" "$at21"
  assert_success
  @len at22 "$output"
  assert_equal "$at22" 2
  @get at23 "$output" '.[0]'
  assert_equal "$at23" "ops lint: 3500 forks, above 2674 without STRUCTS_BACKEND=silt by more than 10%"
  @get at24 "$output" '.[1]'
  assert_equal "$at24" "ops lint: exits 1 under STRUCTS_BACKEND=silt, and 0 without"
}
