#!/usr/bin/env bats
# Covers the lib/git readers that answer questions about a commit range.
#
# Each case builds a throwaway repository and points GIT_REPO at it, which is
# how the module is told which repository to read.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh"

  REPO="$BATS_TEST_TMPDIR/repo"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.email test@test.local
  git -C "$REPO" config user.name Test

  export GIT_REPO="$REPO"
}

# Adds a commit whose subject is $1 and whose body is the remaining arguments.
commit() {
  git -C "$REPO" commit --allow-empty -q -m "$1" ${2+-m "$2"}
}

# ======================================================================
# git_commit_text
# ======================================================================

@test "git_commit_text: reads the subject and body of every commit in range" {
  commit "initial"
  local before
  before="$(git -C "$REPO" rev-parse HEAD)"
  commit "feat: the thing" "Closes ABC-1."

  run git_commit_text "${before}..HEAD"

  assert_success
  assert_line "feat: the thing"
  assert_line "Closes ABC-1."
  refute_line "initial"
}

@test "git_commit_text: a range git cannot resolve reads as no text" {
  commit "initial"

  run git_commit_text "deadbeef..HEAD"

  assert_success
  assert_output ""
}

@test "git_commit_text: an empty range reads as no text" {
  commit "initial"

  run git_commit_text "HEAD..HEAD"

  assert_success
  assert_output ""
}

# ======================================================================
# git_recent_range
# ======================================================================

@test "git_recent_range: names the commit that many back, ending at HEAD" {
  commit "one"
  local base
  base="$(git -C "$REPO" rev-parse HEAD)"
  commit "two"
  commit "three"

  run git_recent_range 2

  assert_success
  assert_output "${base}..HEAD"
}

@test "git_recent_range: a history shorter than the depth has no range" {
  commit "one"
  commit "two"

  run git_recent_range 10

  assert_success
  assert_output ""
}

@test "git_recent_range: the range it prints is one git can read" {
  commit "one"
  commit "two: the subject"

  run git_commit_text "$(git_recent_range 1)"

  assert_success
  assert_line "two: the subject"
}

@test "git_index_path: an absolute path becomes the one the index knows" {
  run git_index_path "$REPO/lib/thing.sh"

  assert_success
  assert_output "lib/thing.sh"
}

@test "git_index_path: a path already relative is left alone" {
  run git_index_path "lib/thing.sh"

  assert_success
  assert_output "lib/thing.sh"
}

@test "git_index_path: the result is a path git show can read from the index" {
  mkdir -p "$REPO/lib"
  printf 'x\n' > "$REPO/lib/thing.sh"
  git -C "$REPO" add lib/thing.sh

  run git -C "$REPO" show ":$(git_index_path "$REPO/lib/thing.sh")"

  assert_success
  assert_output "x"
}

# ======================================================================
# git_current_branch
# ======================================================================

@test "git_current_branch: reads the checked-out branch" {
  commit "initial"
  git -C "$REPO" switch -q -c feat/some-slug

  run git_current_branch

  assert_success
  assert_output "feat/some-slug"
}

@test "git_current_branch: a detached HEAD has no branch, and that is not a failure" {
  commit "initial"
  git -C "$REPO" checkout -q --detach HEAD

  run git_current_branch

  assert_success
  assert_output ""
}
