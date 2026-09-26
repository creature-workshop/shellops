#!/usr/bin/env bats
# Covers lib/git/rebase.sh: replaying a head onto another commit and asking
# whether it goes cleanly, against a repository whose feature branch forked
# before the trunk moved. The scratch worktree the replay runs in is gone
# afterwards either way, and the clone keeps the branch it had.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/rebase.sh"

  TMPROOT="$(mktemp -d)"
  WORK="$TMPROOT/work"
  make_forked_branch
  export PROJ="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c commit.gpgSign=false "$@"
}

# A trunk holding seed and a later commit to its own file, and feat forked
# from seed with one commit to a file of its own, so the two do not conflict.
make_forked_branch() {
  git init -q -b main "$WORK"
  git_w config user.email t@t
  git_w config user.name t
  git_w config commit.gpgSign false
  echo seed > "$WORK/seed"
  git_w add seed
  git_w commit -q -m seed
  git_w checkout -q -b feat
  echo feat > "$WORK/feat"
  git_w add feat
  git_w commit -q -m "feat: a file of its own"
  git_w checkout -q main
  echo trunk > "$WORK/trunk"
  git_w add trunk
  git_w commit -q -m "trunk: a file of its own"
}

# Points feat's one commit at the same file the trunk's does, with other text.
make_conflict() {
  git_w checkout -q feat
  echo mine > "$WORK/trunk"
  git_w add trunk
  git_w commit -q -m "feat: the same file"
  git_w checkout -q main
}

worktrees() {
  git_w worktree list | grep -c .
}

@test "git__rebase__onto: prints the commit the head becomes, holding both trees, leaving the branch where it was" {
  local before rebased
  before="$(git_w rev-parse feat)"

  run git__rebase__onto feat main
  assert_success
  rebased="$output"

  assert_equal "$(git_w rev-parse "$rebased^")" "$(git_w rev-parse main)"
  assert_equal "$(git_w show "$rebased:feat")" feat
  assert_equal "$(git_w show "$rebased:trunk")" trunk
  assert_equal "$(git_w rev-parse feat)" "$before"
}

@test "git__rebase__onto: a head already on the commit replays to itself" {
  local head
  git_w checkout -q feat
  git_w rebase -q main
  head="$(git_w rev-parse feat)"
  git_w checkout -q main

  run git__rebase__onto feat main
  assert_success
  assert_equal "$output" "$head"
}

@test "git__rebase__onto: a head holding nothing the commit does not becomes that commit" {
  git_w branch -q behind main~1

  run git__rebase__onto behind main
  assert_success
  assert_equal "$output" "$(git_w rev-parse main)"
}

@test "git__rebase__onto: a conflicting commit fails and prints nothing" {
  make_conflict

  run git__rebase__onto feat main
  assert_failure
  assert_output ""
}

@test "git__rebase__onto: the scratch worktree is gone, whether the replay went through or conflicted" {
  local before
  before="$(worktrees)"

  run git__rebase__onto feat main
  assert_success
  assert_equal "$(worktrees)" "$before"

  make_conflict
  run git__rebase__onto feat main
  assert_failure
  assert_equal "$(worktrees)" "$before"
}

@test "git__rebase__onto: the replay signs nothing, so a clone told to sign still answers" {
  git_w config commit.gpgSign true
  git_w config user.signingkey no-such-key

  run git__rebase__onto feat main
  assert_success
  assert_equal "$(git_w rev-parse "$output^")" "$(git_w rev-parse main)"
}

@test "git__rebase__clean: true when the head replays, false when a commit conflicts" {
  assert_equal "$(git__rebase__clean feat main)" true

  make_conflict
  assert_equal "$(git__rebase__clean feat main)" false
}

@test "git__rebase__clean: a head the clone does not hold fails rather than reading as a conflict" {
  run git__rebase__clean feat/never-fetched main
  assert_failure
  assert_output ""

  run git__rebase__clean feat origin/never-fetched
  assert_failure
}
