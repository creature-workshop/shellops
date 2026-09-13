#!/usr/bin/env bats
# Covers lib/promotion/move.sh: the first move creates the branch on the
# remote, a vouched branch is force-moved, an unvouched side commit stops the
# move with its SHA, a branch already at the target is left alone, and a
# target the clone lacks is refused. Each test pushes against a bare origin.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/promotion/move.sh"

  TMPROOT="$(mktemp -d)"
  make_origin_and_clone
  export PROJ="$WORK"
  cd "$WORK" || return 1
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A commit dated in the past, so a later cherry-pick of it gets its own SHA.
commit_dated() {
  GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z" git_w commit -q "$@"
}

# A bare origin whose main holds seed, A and B, and a clone of it.
make_origin_and_clone() {
  ORIGIN="$TMPROOT/origin.git"
  WORK="$TMPROOT/work"

  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"; git_w add file; commit_dated -m seed
  git_w tag -a -m seed seed
  echo a > "$WORK/a"; git_w add a; commit_dated -m "A: add a"
  echo b > "$WORK/b"; git_w add b; commit_dated -m "B: add b"
  git_w remote add origin "$ORIGIN"
  git_w push -q -u origin main
}

# released on origin at the seed commit.
released_at_seed() {
  git_w push -q origin "seed^{commit}:refs/heads/released"
}

origin_tip() {
  git -C "$ORIGIN" rev-parse "refs/heads/$1"
}

@test "promotion_move_branch: creates the branch on the remote when it has none" {
  local target
  target="$(git_w rev-parse main)"

  run promotion_move_branch origin released "$target"
  assert_success
  assert_output --partial "Moved released on origin: (none) -> ${target}."
  assert_equal "$(origin_tip released)" "$target"
}

@test "promotion_move_branch: force-moves a branch the target holds everything of" {
  released_at_seed
  local target
  target="$(git_w rev-parse main)"

  run promotion_move_branch origin released "$target"
  assert_success
  assert_output --partial "released on origin: 0 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}

@test "promotion_move_branch: moves past a hotfix that was picked from the target with -x" {
  released_at_seed
  git_w checkout -q -b released origin/released
  git_w cherry-pick -x "$(git_w rev-parse main~1)"
  git_w push -q origin released
  git_w checkout -q main
  local target
  target="$(git_w rev-parse main)"

  run promotion_move_branch origin released "$target"
  assert_success
  assert_output --partial "released on origin: 1 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}

@test "promotion_move_branch: a side commit the target never received stops the move and is named" {
  released_at_seed
  git_w checkout -q -b released origin/released
  echo side > "$WORK/side"; git_w add side; commit_dated -m "side work"
  local side
  side="$(git_w rev-parse released)"
  git_w push -q origin released
  git_w checkout -q main

  run promotion_move_branch origin released "$(git_w rev-parse main)"
  assert_failure
  assert_output --partial "refusing to move released on origin: commit ${side} has no cherry-pick trailer"
  assert_equal "$(origin_tip released)" "$side"
}

@test "promotion_move_branch: a branch already at the target is left alone" {
  local target
  target="$(git_w rev-parse main)"
  git_w push -q origin "main:refs/heads/released"

  run promotion_move_branch origin released "$target"
  assert_success
  assert_output --partial "already at ${target}; nothing to move."
}

@test "promotion_move_branch: a target this clone does not hold is refused" {
  run promotion_move_branch origin released 0123456789abcdef0123456789abcdef01234567
  assert_failure
  assert_output --partial "is not a commit this clone holds"
}
