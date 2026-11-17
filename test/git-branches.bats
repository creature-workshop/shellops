#!/usr/bin/env bats
# Covers lib/git/branches.sh: where a branch points on a remote, and moving
# one there under a lease, with the push options a forge reads,
# against a bare origin.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/branches.sh"

  TMPROOT="$(mktemp -d)"
  ORIGIN="$TMPROOT/origin.git"
  WORK="$TMPROOT/work"
  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$WORK"
  git_w commit -q --allow-empty -m seed
  git_w commit -q --allow-empty -m next
  git_w remote add origin "$ORIGIN"
  git_w push -q -u origin main
  export PROJ="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c commit.gpgSign=false "$@"
}

@test "git__remote_branch_tip: the commit the remote's branch points at, nothing for a branch it lacks" {
  assert_equal "$(git__remote_branch_tip origin main)" "$(git_w rev-parse main)"
  assert_equal "$(git__remote_branch_tip origin released)" ""
}

@test "git__force_move_branch: an empty lease creates the branch" {
  local target
  target="$(git_w rev-parse main~1)"

  run git__force_move_branch origin released "" "$target"
  assert_success
  assert_equal "$(git -C "$ORIGIN" rev-parse refs/heads/released)" "$target"
}

@test "git__force_move_branch: moves a branch whose lease still holds, backwards included" {
  git_w push -q origin "main:refs/heads/released"
  local target
  target="$(git_w rev-parse main~1)"

  run git__force_move_branch origin released "$(git_w rev-parse main)" "$target"
  assert_success
  assert_equal "$(git -C "$ORIGIN" rev-parse refs/heads/released)" "$target"
}

@test "git__force_move_branch: a branch that moved since it was read rejects the push" {
  git_w push -q origin "main~1:refs/heads/released"
  local stale
  stale="$(git_w rev-parse main~1)"
  git_w push -q origin "main:refs/heads/released"

  run git__force_move_branch origin released "$stale" "$(git_w rev-parse main~1)"
  assert_failure
  assert_equal "$(git -C "$ORIGIN" rev-parse refs/heads/released)" "$(git_w rev-parse main)"
}

@test "git__force_move_branch: sends the push options given, and none when none are" {
  git -C "$ORIGIN" config receive.advertisePushOptions true
  install -m 755 "$TEST_DIR/helpers/record-push-options.pre-receive" "$ORIGIN/hooks/pre-receive"
  git_w push -q origin "main~1:refs/heads/released"

  @arr files ci.skip
  run git__force_move_branch origin released "$(git_w rev-parse main~1)" "$(git_w rev-parse main)" "$files"
  assert_success
  run cat "$ORIGIN/push-options.log"
  assert_line "refs/heads/released ci.skip"

  run git__force_move_branch origin released "$(git_w rev-parse main)" "$(git_w rev-parse main~1)"
  assert_success
  run cat "$ORIGIN/push-options.log"
  assert_line "refs/heads/released"
}

@test "git__force_move_branch: a move given no push options is clean under set -u" {
  local target
  target="$(git_w rev-parse main~1)"
  export TARGET="$target"

  run bash -uc 'source "$SHELLOPS_DIR/.envrc"; import "$SHELLOPS_DIR/lib/git/branches.sh"; git__force_move_branch origin released "" "$TARGET"'
  assert_success
  assert_equal "$(git -C "$ORIGIN" rev-parse refs/heads/released)" "$target"
}
