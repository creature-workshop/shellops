#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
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

@test "git__branch_exists: true for a local branch, false otherwise" {
  git -C "$MAIN" branch feature
  run git__branch_exists feature
  assert_output "true"
  run git__branch_exists nope
  assert_output "false"
}

@test "git__worktree_add: a new branch starts at origin/main, fetched first" {
  git -C "$MAIN" commit -q --allow-empty -m local-ahead
  git -C "$MAIN" push -q origin main
  git -C "$MAIN" commit -q --allow-empty -m local-only
  run git__worktree_add "$WT" feature
  assert_success
  [ "$(git -C "$WT" rev-parse --abbrev-ref HEAD)" = feature ]
  [ "$(git -C "$WT" rev-parse HEAD)" = "$(git -C "$ORIGIN" rev-parse main)" ]
}

@test "git__worktree_add: an explicit start point wins" {
  git -C "$MAIN" branch base
  git -C "$MAIN" commit -q --allow-empty -m ahead
  run git__worktree_add "$WT" feature base
  assert_success
  [ "$(git -C "$WT" rev-parse HEAD)" = "$(git -C "$MAIN" rev-parse base)" ]
}

@test "git__worktree_add: an existing branch is checked out rather than recreated" {
  git -C "$MAIN" branch existing
  git -C "$MAIN" commit -q --allow-empty -m ahead
  run git__worktree_add "$WT" existing
  assert_success
  [ "$(git -C "$WT" rev-parse HEAD)" = "$(git -C "$MAIN" rev-parse existing)" ]
}

@test "git__worktree_clean: false with an untracked file, true once it is gone" {
  git__worktree_add "$WT" feature
  echo dirty > "$WT/dirty"
  run git__worktree_clean "$WT"
  assert_output "false"
  rm "$WT/dirty"
  run git__worktree_clean "$WT"
  assert_output "true"
}

@test "git__remote_branch_gone: false with no upstream, false while it exists, true once deleted" {
  git__worktree_add "$WT" feature
  run git__remote_branch_gone feature
  assert_output "false"
  git -C "$WT" push -q -u origin feature
  run git__remote_branch_gone feature
  assert_output "false"
  git -C "$ORIGIN" branch -D feature >/dev/null
  git -C "$MAIN" fetch -q --prune origin
  run git__remote_branch_gone feature
  assert_output "true"
}

@test "git__branch_merged: true for a tip on origin/main, false once it has its own commit" {
  git__worktree_add "$WT" feature
  run git__branch_merged feature
  assert_output "true"
  git -C "$WT" commit -q --allow-empty -m work
  run git__branch_merged feature
  assert_output "false"
}

@test "git__branch_merged: a pushed branch the remote has deleted counts as merged" {
  git__worktree_add "$WT" feature
  git -C "$WT" commit -q --allow-empty -m work
  git -C "$WT" push -q -u origin feature
  git -C "$ORIGIN" branch -D feature >/dev/null
  git -C "$MAIN" fetch -q --prune origin
  run git__branch_merged feature
  assert_output "true"
}

@test "git__branch_merged: an explicit target is honoured" {
  git -C "$MAIN" branch dev
  git__worktree_add "$WT" feature
  git -C "$WT" commit -q --allow-empty -m work
  git -C "$MAIN" branch -f dev feature
  run git__branch_merged feature dev
  assert_output "true"
}

@test "git__fetch_prune: a branch the remote deleted reads as gone afterwards" {
  git__worktree_add "$WT" feature
  git -C "$WT" push -q -u origin feature
  git -C "$ORIGIN" branch -D feature >/dev/null
  run git__remote_branch_gone feature
  assert_output "false"
  git__fetch_prune
  run git__remote_branch_gone feature
  assert_output "true"
}

@test "git__fetch_prune: a remote the repository does not have fetches nothing" {
  run git__fetch_prune nowhere
  assert_success
  assert_output ""
}

@test "git__branch_delete: takes an unmerged branch, and a missing one is not an error" {
  git -C "$MAIN" branch feature
  git -C "$MAIN" commit -q --allow-empty -m work
  git -C "$MAIN" branch -f feature
  git -C "$MAIN" reset -q --hard origin/main
  run git__branch_delete feature
  assert_success
  run git__branch_exists feature
  assert_output "false"
  run git__branch_delete feature
  assert_success
}

@test "git__submodule_init: fills a missing checkout in a worktree at the recorded commit, leaves an existing one alone" {
  # digit-name-check: allow -- Git numbers each configured key and value
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  SUB="$BATS_TEST_TMPDIR/sub"
  git init -q -b main "$SUB"
  git -C "$SUB" commit -q --allow-empty -m one
  git -C "$MAIN" submodule add -q "$SUB" vendor/sub
  git -C "$MAIN" commit -q -m sub
  git__worktree_add "$WT" feature "main"
  [ ! -e "$WT/vendor/sub/.git" ]
  run git__submodule_init vendor/sub "$WT"
  assert_success
  [ "$(git -C "$WT/vendor/sub" rev-parse HEAD)" = "$(git -C "$SUB" rev-parse HEAD)" ]
  git -C "$SUB" commit -q --allow-empty -m two
  git -C "$WT/vendor/sub" fetch -q origin main
  git -C "$WT/vendor/sub" checkout -q FETCH_HEAD
  run git__submodule_init vendor/sub "$WT"
  assert_success
  [ "$(git -C "$WT/vendor/sub" rev-parse HEAD)" = "$(git -C "$SUB" rev-parse HEAD)" ]
}

@test "git__submodule_paths: the paths the repository declares, and those a linked worktree declares" {
  # digit-name-check: allow -- Git numbers each configured key and value
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  GIT_REPO="$(git__fixture_repo_with_submodule "$BATS_TEST_TMPDIR/with-sub" vendor/sub)"
  export GIT_REPO
  run git__submodule_paths
  assert_output "vendor/sub"
  git__worktree_checkout "$WT" HEAD
  run git__submodule_paths "$WT"
  assert_output "vendor/sub"
}

@test "git__worktree_remove: the directory and the worktree entry go, the branch stays" {
  git__worktree_add "$WT" feature
  run git__worktree_remove "$WT"
  assert_success
  [ ! -d "$WT" ]
  [[ "$(git -C "$MAIN" worktree list)" != *"$WT"* ]]
  run git__branch_exists feature
  assert_output "true"
}
