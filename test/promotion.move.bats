#!/usr/bin/env bats
# Covers lib/promotion/move.sh. The branch move: the first creates the branch
# on the remote, a vouched branch is force-moved, an unvouched side commit
# stops the move with its SHA, a branch already at the target is left alone,
# a target the clone lacks is refused; each against a bare origin. The rung
# walk: what a tag's rung moves at a site, with the branch move stubbed.
# shellcheck disable=SC2317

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

# The rung walk, with the branch move recorded rather than pushed.
stub_moves() {
  MOVES="$BATS_TEST_TMPDIR/moves"
  : > "$MOVES"
  promotion_move_branch() { printf '%s %s %s\n' "$1" "$2" "$3" >> "$MOVES"; }
  LADDER=default
  manifest_get() { case "$1" in promotion) echo "$LADDER" ;; esac; }
}

tag_head() {
  git_w tag -a -m "$1" "$1"
}

head_sha() {
  git_w rev-parse HEAD
}

load_short_ladder() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion_load_ladders "$BATS_TEST_TMPDIR"
  LADDER=short
}

@test "promotion_move_rung_branches: a dev tag moves nothing at internal" {
  stub_moves
  tag_head 1.2.0-dev.3

  run promotion_move_rung_branches internal 1.2.0-dev.3
  assert_success
  assert_output --partial "A dev tag moves no branch at internal."
  assert_equal "$(cat "$MOVES")" ""
}

@test "promotion_move_rung_branches: a beta tag moves staging at internal" {
  stub_moves
  tag_head 1.2.0-beta.1

  run promotion_move_rung_branches internal 1.2.0-beta.1
  assert_success
  assert_equal "$(cat "$MOVES")" "origin staging $(head_sha)"
}

@test "promotion_move_rung_branches: a stable tag moves all three at internal, released last, on the remote given" {
  stub_moves
  tag_head 1.2.0

  run promotion_move_rung_branches internal 1.2.0 upstream
  assert_success
  assert_output --partial "A stable tag moves staging, preview, released at internal to $(head_sha)."
  assert_equal "$(cat "$MOVES")" "upstream staging $(head_sha)
upstream preview $(head_sha)
upstream released $(head_sha)"
}

@test "promotion_move_rung_branches: another site of the same ladder moves its own branches" {
  stub_moves
  tag_head 1.2.0-rc.1

  run promotion_move_rung_branches public 1.2.0-rc.1
  assert_success
  assert_equal "$(cat "$MOVES")" "origin preview $(head_sha)"
}

@test "promotion_move_rung_branches: the ladder the manifest names decides what a rung moves" {
  stub_moves
  load_short_ladder
  tag_head 1.2.0-rc.1

  run promotion_move_rung_branches internal 1.2.0-rc.1
  assert_success
  assert_equal "$(cat "$MOVES")" "origin preview $(head_sha)"
}

@test "promotion_move_rung_branches: a version on a rung the ladder does not climb is refused" {
  stub_moves
  load_short_ladder
  tag_head 1.2.0-beta.1

  run promotion_move_rung_branches internal 1.2.0-beta.1
  assert_failure
  assert_output --partial "The short ladder climbs dev, rc and stable, not 'beta'."
  assert_equal "$(cat "$MOVES")" ""
}

@test "promotion_move_rung_branches: a v-prefixed tag records the version too" {
  stub_moves
  git_w tag -a -m v1.2.0 v1.2.0

  run promotion_move_rung_branches internal 1.2.0
  assert_success
  assert_equal "$(cat "$MOVES")" "origin staging $(head_sha)
origin preview $(head_sha)
origin released $(head_sha)"
}

@test "promotion_move_rung_branches: a refused move stops the ones after it" {
  stub_moves
  tag_head 1.2.0
  promotion_move_branch() {
    printf '%s %s %s\n' "$1" "$2" "$3" >> "$MOVES"
    [ "$2" != preview ]
  }

  run promotion_move_rung_branches internal 1.2.0
  assert_failure
  assert_equal "$(cat "$MOVES")" "origin staging $(head_sha)
origin preview $(head_sha)"
}

@test "promotion_move_rung_branches: a version no tag records is refused" {
  stub_moves

  run promotion_move_rung_branches internal 9.9.9
  assert_failure
  assert_output --partial "no tag records 9.9.9"
}
