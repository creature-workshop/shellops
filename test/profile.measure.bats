#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # the backticks in the expectations are markdown, not commands

# Measuring a tree: the declared commands under each profiler, each row its
# totals, its command and its exit status, on a fresh worktree of a commit
# with its submodules checked out, as is or under an assignment. The
# measuring itself is each profiler's, covered by test/forks.api.bats and
# test/profile.api.bats; these cases stub it.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA PROFILE_VARIANT
  import "$SHELLOPS_DIR/lib/profile/_measure.sh"
  DECL='{"forks":{"install --check":{"forks":9000,"starts":2600},"lint":{"forks":3000,"starts":800},"test plan":{"forks":2600,"starts":700}}}'
}

@test "profile__measure__tree: the declared commands under each profiler, each row its totals with the command named" {
  function __profile__measure__warm_tree() { :; }
  function profile__run() { :; }
  function profile__totals() { printf '{"forks":10,"starts":3}\n'; }
  export -f __profile__measure__warm_tree profile__run profile__totals

  run profile__measure__tree "$BATS_TEST_TMPDIR" "$DECL"
  assert_success
  @keys keys "$output"
  assert_equal "$(json_of "$keys")" '["forks"]'
  @get forks "$output" '.forks'
  @len count "$forks"
  assert_equal "$count" 3
  @get command "$output" '.forks[0].command'
  assert_equal "$command" "install --check"
  @get forks_command "$output" '.forks[1].command'
  assert_equal "$forks_command" "lint"
  @get forks_forks "$output" '.forks[2].forks'
  assert_equal "$forks_forks" 10
  @get forks_status "$output" '.forks[0].status'
  assert_equal "$forks_status" 0
}

@test "profile__measure__head: this head is measured as a fresh worktree with its submodules checked out, and stdout is the measurement alone" {
  # digit-name-check: allow -- Git numbers each configured key and value
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  GIT_REPO="$(git__fixture_repo_with_submodule "$BATS_TEST_TMPDIR/main" vendor/sub)"
  export GIT_REPO
  function profile__measure__tree() {
    if [ "$1" = "$GIT_REPO" ]; then println "the checkout itself"; return 0; fi
    if [ -e "$1/vendor/sub/.git" ]; then println present; else println missing; fi
  }
  export -f profile__measure__tree

  PROJ="$GIT_REPO" run --separate-stderr profile__measure__head "$DECL"
  assert_success
  assert_output "present"
}

@test "profile__measure__commit: a measurement that fails still removes its worktree, and the failure is the call's" {
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  GIT_REPO="$(git__fixture_tagged_repo "$BATS_TEST_TMPDIR/main")"
  export GIT_REPO
  function profile__measure__tree() {
    printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/measured_in"
    return 3
  }
  export -f profile__measure__tree

  run profile__measure__commit "$(git -C "$GIT_REPO" rev-parse HEAD)" "$DECL"
  assert_failure 3
  assert [ ! -e "$(cat "$BATS_TEST_TMPDIR/measured_in")" ]
  assert_equal "$(git -C "$GIT_REPO" worktree list | wc -l)" 1
}

@test "profile__measure__base: the base's submodules are checked out before it is measured, and stdout is the measurement alone" {
  # digit-name-check: allow -- Git numbers each configured key and value
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  GIT_REPO="$(git__fixture_repo_with_submodule "$BATS_TEST_TMPDIR/main" vendor/sub)"
  export GIT_REPO
  function profile__measure__tree() {
    if [ -e "$1/vendor/sub/.git" ]; then println present; else println missing; fi
  }
  export -f profile__measure__tree

  run --separate-stderr profile__measure__base "$(git -C "$GIT_REPO" rev-parse HEAD)" "$DECL"
  assert_success
  assert_output "present"
}

@test "__profile__measure__command: the row carries the command's exit status, and the command runs under the assignment, through the shellops the tree vendors or the tree itself" {
  function profile__run() { printf '%s\n' "$4" > "$BATS_TEST_TMPDIR/first_word"; return 3; }
  function profile__totals() { printf '{"forks":10,"starts":3}\n'; }
  export -f profile__run profile__totals

  __profile__measure__UNDER=STRUCTS_BACKEND=silt run printing __profile__measure__command '"lint"' forks "$BATS_TEST_TMPDIR"
  assert_success
  @get output_status "$output" '.status'
  assert_equal "$output_status" 3
  @get command "$output" '.command'
  assert_equal "$command" lint
  assert_equal "$(cat "$BATS_TEST_TMPDIR/first_word")" "STRUCTS_BACKEND=silt"

  __profile__measure__UNDER="" run printing __profile__measure__command '"lint"' forks "$BATS_TEST_TMPDIR"
  assert_success
  assert_equal "$(cat "$BATS_TEST_TMPDIR/first_word")" "SHELLOPS_DIR=$BATS_TEST_TMPDIR"

  mkdir -p "$BATS_TEST_TMPDIR/consumer"
  printf '[submodule "shell/.ops"]\n\tpath = shell/.ops\n\turl = ../../shellops.git\n' > "$BATS_TEST_TMPDIR/consumer/.gitmodules"
  __profile__measure__UNDER="" run printing __profile__measure__command '"lint"' forks "$BATS_TEST_TMPDIR/consumer"
  assert_success
  assert_equal "$(cat "$BATS_TEST_TMPDIR/first_word")" "SHELLOPS_DIR=$BATS_TEST_TMPDIR/consumer/shell/.ops"
}
