#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # the backticks in the expectations are markdown, not commands

# The columns a profile report compares: the merge base against this head,
# or this head as is against this head under PROFILE_VARIANT, and the
# difference between them.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA PROFILE_VARIANT
  import "$SHELLOPS_DIR/lib/profile/columns.sh"
  BASE='{"forks":[{"command":"install --check","forks":9248,"starts":2541},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}'
  HEAD='{"forks":[{"command":"install --check","forks":9500,"starts":2600},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
  DECL='{"forks":{"install --check":{"forks":9000,"starts":2600},"lint":{"forks":3000,"starts":800},"test plan":{"forks":2600,"starts":700}}}'
}

@test "profile__columns: without the variant, the merge base is the base column and this head the head column" {
  function profile__measure__head() { println "$HEAD"; }
  function profile__measure__base() { println "$BASE"; }
  export -f profile__measure__head profile__measure__base
  export FORGE_REVIEW_BASE_SHA=abc1234567890

  run --separate-stderr profile__columns "$DECL"
  assert_success
  @get base_sha "$output" '.base_sha'
  assert_equal "$base_sha" "abc1234567890"
  @get forks "$output" '.base.forks[0].forks'
  assert_equal "$forks" 9248
  @get forks_forks "$output" '.head.forks[0].forks'
  assert_equal "$forks_forks" 9500
}

@test "profile__columns: under the variant, this head is measured as is and under the assignment, on the same commit" {
  function git__worktree_head() { echo "def5678abcdef0123"; }
  function profile__measure__commit() { printf '{"forks":[{"command":"lint","forks":7,"starts":2,"status":0,"under":"%s"}]}\n' "${3-}"; }
  export -f git__worktree_head profile__measure__commit
  export PROFILE_VARIANT=STRUCTS_BACKEND=silt

  run --separate-stderr profile__columns "$DECL"
  assert_success
  @get base_sha "$output" '.base_sha'
  assert_equal "$base_sha" "def5678abcdef0123"
  @get under "$output" '.base.forks[0].under'
  assert_equal "$under" ""
  @get forks_under "$output" '.head.forks[0].under'
  assert_equal "$forks_under" "STRUCTS_BACKEND=silt"
}

@test "profile__delta: signed head minus base, a dash without a base" {
  run profile__delta 2510 2343
  assert_output -- "-167"
  run profile__delta 100 120
  assert_output "+20"
  run profile__delta 5 5
  assert_output "0"
  run profile__delta "" 120
  assert_output -- "-"
}
