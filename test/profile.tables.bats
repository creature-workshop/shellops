#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# The profile report on the terminal: one table per profiler, a row per
# command and measure, and dashes where there is no base column.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA PROFILE_VARIANT
  import "$SHELLOPS_DIR/lib/profile/tables.sh"
  BASE='{"forks":[{"command":"install --check","forks":9248,"starts":2541},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}'
  HEAD='{"forks":[{"command":"install --check","forks":9500,"starts":2600},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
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
  @obj empty
  run profile__print_tables "$empty" "$HEAD"
  assert_success
  assert_line --index 3 --regexp '^ ops install --check +forks +- +9500 +-$'
}
