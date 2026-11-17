#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # the backticks in the expectations are markdown, not commands

# The profile report action: a run over what a profiling declaration names,
# from the columns measured to the breaches logged. The measuring, the gate
# and the comment are lib/profile's, covered by test/profile.measure.bats,
# test/profile.columns.bats, test/profile.gate.bats and
# test/profile.comment.bats; these cases stub them.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA PROFILE_VARIANT
  source "$SHELLOPS_DIR/actions/profile/report"
  BASE='{"forks":[{"command":"install --check","forks":9248,"starts":2541},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2510,"starts":710}]}'
  HEAD='{"forks":[{"command":"install --check","forks":9500,"starts":2600},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'
  DECL='{"forks":{"install --check":{"forks":9000,"starts":2600},"lint":{"forks":3000,"starts":800},"test plan":{"forks":2600,"starts":700}}}'
  @arr NONE
}

@test "report_breaches: quiet and successful with none, each one an error and a failure otherwise" {
  run report_breaches "$NONE"
  assert_success
  assert_output ""

  @obj empty
  run report_breaches "$(profile__breaches "$empty" "$HEAD" "$DECL")"
  assert_failure
  assert_output --partial "ops install --check: 9500 forks, above profiling.yaml's 9000"
  assert_output --partial "raise its ceiling there in a merge request that says why"
}

@test "main: a repository that declares nothing measures nothing and passes" {
  function profile__declaration() { @obj __profile__declaration__out; println "$__profile__declaration__out"; }
  function profile__measure__tree() { echo "measured" >&2; }
  export -f profile__declaration profile__measure__tree

  run main
  assert_success
  assert_output --partial "nothing to measure"
  refute_output --partial "measured"
}

@test "main: a missing need is a logged skip, not a failure" {
  function profile__declaration() { println "$DECL"; }
  function kinds__assert_needs() { error "forks needs strace; install with ops install strace"; return 1; }
  function profile__measure__tree() { echo "measured" >&2; }
  export -f profile__declaration kinds__assert_needs profile__measure__tree

  run main
  assert_success
  assert_output --partial "install with ops install strace"
  refute_output --partial "measured"
}

@test "main: a head within the base and the ceilings passes; one above the base fails the job" {
  function profile__declaration() { println "$DECL"; }
  function kinds__assert_needs() { :; }
  function profile__measure__base() { println "$BASE"; }
  function profile__sync_comment() { echo "synced" >&2; }
  export -f profile__declaration kinds__assert_needs profile__measure__base profile__sync_comment
  export FORGE_REVIEW_BASE_SHA=abc1234

  function profile__measure__head() { println "$BASE"; }
  export -f profile__measure__head
  run main
  assert_failure
  assert_output --partial "ops install --check: 9248 forks, above profiling.yaml's 9000"

  function profile__measure__head() { println '{"forks":[{"command":"install --check","forks":8000,"starts":2500},{"command":"lint","forks":2674,"starts":783},{"command":"test plan","forks":2343,"starts":634}]}'; }
  export -f profile__measure__head
  run main
  assert_success
  assert_output --partial "synced"
}
