#!/usr/bin/env bats
# Covers the lib/git worktree readers: a path in a git MAIN worktree -- whose
# <root>/.git is a directory -- resolves to that root, and a path in a linked
# worktree or outside any repository resolves to nothing.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh"

  MAIN="$BATS_TEST_TMPDIR/main"
  git init -q -b main "$MAIN"
  git -C "$MAIN" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
  LINKED="$BATS_TEST_TMPDIR/linked"
  git -C "$MAIN" worktree add -q "$LINKED" >/dev/null 2>&1
  NONGIT="$BATS_TEST_TMPDIR/plain"
  mkdir -p "$NONGIT"
}

teardown() {
  git -C "$MAIN" worktree remove --force "$LINKED" 2>/dev/null || true
}

@test "git__main_worktree_root: a path in the main worktree resolves to its root" {
  run git__main_worktree_root "$MAIN/sub/dir"
  assert_success
  assert_output "$MAIN"
}

@test "git__main_worktree_root: a not-yet-created file resolves through its nearest ancestor" {
  run git__main_worktree_root "$MAIN/new/deeper/file.txt"
  assert_output "$MAIN"
}

@test "git__main_worktree_root: a path in a linked worktree resolves to nothing" {
  run git__main_worktree_root "$LINKED/file.txt"
  assert_success
  assert_output ""
}

@test "git__main_worktree_root: a path outside any repository, or empty, resolves to nothing" {
  run git__main_worktree_root "$NONGIT/file.txt"
  assert_output ""
  run git__main_worktree_root ""
  assert_success
  assert_output ""
}

@test "git__is_main_worktree: true in the main worktree, false in a linked one" {
  run git__is_main_worktree "$MAIN"
  assert_output "true"
  run git__is_main_worktree "$LINKED"
  assert_output "false"
  run git__is_main_worktree "$NONGIT"
  assert_output "false"
}

@test "git__worktree_checkout: a detached worktree at the commit, no branch made" {
  __before="$(git -C "$MAIN" branch --list | wc -l)"
  PROJ="$MAIN" git__worktree_checkout "$BATS_TEST_TMPDIR/detached" HEAD
  assert_equal "$(git -C "$BATS_TEST_TMPDIR/detached" rev-parse HEAD)" "$(git -C "$MAIN" rev-parse HEAD)"
  run git -C "$BATS_TEST_TMPDIR/detached" symbolic-ref --short HEAD
  assert_failure
  assert_equal "$(git -C "$MAIN" branch --list | wc -l)" "$__before"
}

@test "git__worktree_head: the commit a linked worktree is checked out at, and a refusal for no worktree" {
  PROJ="$MAIN" git__worktree_checkout "$BATS_TEST_TMPDIR/detached" HEAD
  assert_equal "$(git__worktree_head "$BATS_TEST_TMPDIR/detached")" "$(git -C "$MAIN" rev-parse HEAD)"
  run git__worktree_head "$BATS_TEST_TMPDIR/nowhere"
  assert_failure
}
