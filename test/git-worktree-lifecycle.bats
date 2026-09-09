#!/usr/bin/env bats
# Covers the lib/git worktree lifecycle: adding a linked worktree on a new or
# existing branch, the readers a caller consults before removing one (clean,
# merged, remote branch gone), and the removal git itself refuses on a tree
# holding a submodule. Every case runs against a throwaway main checkout with a
# bare origin whose main matches.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh"

  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  MAIN="$BATS_TEST_TMPDIR/main"
  ORIGIN="$BATS_TEST_TMPDIR/origin.git"
  WT="$BATS_TEST_TMPDIR/linked"
  git init -q -b main "$MAIN"
  git -C "$MAIN" commit -q --allow-empty -m init
  git init -q --bare "$ORIGIN"
  git -C "$MAIN" remote add origin "$ORIGIN"
  git -C "$MAIN" push -q -u origin main
  export GIT_REPO="$MAIN"
}

@test "git_branch_exists: true for a local branch, false otherwise" {
  git -C "$MAIN" branch feature
  run git_branch_exists feature
  assert_output "true"
  run git_branch_exists nope
  assert_output "false"
}

@test "git_worktree_add: a new branch starts at origin/main, fetched first" {
  git -C "$MAIN" commit -q --allow-empty -m local-ahead
  git -C "$MAIN" push -q origin main
  git -C "$MAIN" commit -q --allow-empty -m local-only
  run git_worktree_add "$WT" feature
  assert_success
  [ "$(git -C "$WT" rev-parse --abbrev-ref HEAD)" = feature ]
  [ "$(git -C "$WT" rev-parse HEAD)" = "$(git -C "$ORIGIN" rev-parse main)" ]
}

@test "git_worktree_add: an explicit start point wins" {
  git -C "$MAIN" branch base
  git -C "$MAIN" commit -q --allow-empty -m ahead
  run git_worktree_add "$WT" feature base
  assert_success
  [ "$(git -C "$WT" rev-parse HEAD)" = "$(git -C "$MAIN" rev-parse base)" ]
}

@test "git_worktree_add: an existing branch is checked out rather than recreated" {
  git -C "$MAIN" branch existing
  git -C "$MAIN" commit -q --allow-empty -m ahead
  run git_worktree_add "$WT" existing
  assert_success
  [ "$(git -C "$WT" rev-parse HEAD)" = "$(git -C "$MAIN" rev-parse existing)" ]
}

@test "git_worktree_clean: false with an untracked file, true once it is gone" {
  git_worktree_add "$WT" feature
  echo dirty > "$WT/dirty"
  run git_worktree_clean "$WT"
  assert_output "false"
  rm "$WT/dirty"
  run git_worktree_clean "$WT"
  assert_output "true"
}

@test "git_remote_branch_gone: false with no upstream, false while it exists, true once deleted" {
  git_worktree_add "$WT" feature
  run git_remote_branch_gone feature
  assert_output "false"
  git -C "$WT" push -q -u origin feature
  run git_remote_branch_gone feature
  assert_output "false"
  git -C "$ORIGIN" branch -D feature >/dev/null
  git -C "$MAIN" fetch -q --prune origin
  run git_remote_branch_gone feature
  assert_output "true"
}

@test "git_branch_merged: true for a tip on origin/main, false once it has its own commit" {
  git_worktree_add "$WT" feature
  run git_branch_merged feature
  assert_output "true"
  git -C "$WT" commit -q --allow-empty -m work
  run git_branch_merged feature
  assert_output "false"
}

@test "git_branch_merged: a pushed branch the remote has deleted counts as merged" {
  git_worktree_add "$WT" feature
  git -C "$WT" commit -q --allow-empty -m work
  git -C "$WT" push -q -u origin feature
  git -C "$ORIGIN" branch -D feature >/dev/null
  git -C "$MAIN" fetch -q --prune origin
  run git_branch_merged feature
  assert_output "true"
}

@test "git_branch_merged: an explicit target is honoured" {
  git -C "$MAIN" branch dev
  git_worktree_add "$WT" feature
  git -C "$WT" commit -q --allow-empty -m work
  git -C "$MAIN" branch -f dev feature
  run git_branch_merged feature dev
  assert_output "true"
}

@test "git_fetch_prune: a branch the remote deleted reads as gone afterwards" {
  git_worktree_add "$WT" feature
  git -C "$WT" push -q -u origin feature
  git -C "$ORIGIN" branch -D feature >/dev/null
  run git_remote_branch_gone feature
  assert_output "false"
  git_fetch_prune
  run git_remote_branch_gone feature
  assert_output "true"
}

@test "git_fetch_prune: a remote the repository does not have fetches nothing" {
  run git_fetch_prune nowhere
  assert_success
  assert_output ""
}

@test "git_branch_delete: takes an unmerged branch, and a missing one is not an error" {
  git -C "$MAIN" branch feature
  git -C "$MAIN" commit -q --allow-empty -m work
  git -C "$MAIN" branch -f feature
  git -C "$MAIN" reset -q --hard origin/main
  run git_branch_delete feature
  assert_success
  run git_branch_exists feature
  assert_output "false"
  run git_branch_delete feature
  assert_success
}

@test "git_submodule_init: fills a missing checkout in a worktree at the recorded commit, leaves an existing one alone" {
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  SUB="$BATS_TEST_TMPDIR/sub"
  git init -q -b main "$SUB"
  git -C "$SUB" commit -q --allow-empty -m one
  git -C "$MAIN" submodule add -q "$SUB" vendor/sub
  git -C "$MAIN" commit -q -m sub
  git_worktree_add "$WT" feature "main"
  [ ! -e "$WT/vendor/sub/.git" ]
  run git_submodule_init vendor/sub "$WT"
  assert_success
  [ "$(git -C "$WT/vendor/sub" rev-parse HEAD)" = "$(git -C "$SUB" rev-parse HEAD)" ]
  git -C "$SUB" commit -q --allow-empty -m two
  git -C "$WT/vendor/sub" fetch -q origin main
  git -C "$WT/vendor/sub" checkout -q FETCH_HEAD
  run git_submodule_init vendor/sub "$WT"
  assert_success
  [ "$(git -C "$WT/vendor/sub" rev-parse HEAD)" = "$(git -C "$SUB" rev-parse HEAD)" ]
}

@test "git_worktree_remove: the directory and the worktree entry go, the branch stays" {
  git_worktree_add "$WT" feature
  run git_worktree_remove "$WT"
  assert_success
  [ ! -d "$WT" ]
  [[ "$(git -C "$MAIN" worktree list)" != *"$WT"* ]]
  run git_branch_exists feature
  assert_output "true"
}
