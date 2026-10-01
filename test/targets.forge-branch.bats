#!/usr/bin/env bats
# Covers the forge-branch target (lib/targets/forge-branch.sh, reached through
# lib/targets/api.sh): the first reach creates the branch on the remote, a
# vouched branch is force-moved, a rewritten version record is vouched for by
# its twin, an unvouched side commit stops the move with
# its SHA, a branch already at the commit is left alone, a commit the clone
# lacks is refused, a target without a branch is refused; each against a bare
# origin.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import \
    "$SHELLOPS_DIR/lib/targets/api.sh" \
    "$SHELLOPS_DIR/lib/self/lock.sh"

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

# A forge-branch target for <branch> on origin.
released_target() {
  @obj '.kind' forge-branch '.branch' released
}

@test "forge-branch: creates the branch on the remote when it has none" {
  local target
  target="$(git_w rev-parse main)"

  run targets__reach "$(released_target)" "$target"
  assert_success
  assert_output --partial "Moved released on origin: (none) -> ${target}."
  assert_equal "$(origin_tip released)" "$target"
}

@test "forge-branch: a target names its remote, origin when it does not" {
  git_w remote add upstream "$ORIGIN"
  local target
  target="$(git_w rev-parse main)"

  run targets__reach "$(@obj '.kind' forge-branch '.remote' upstream '.branch' released)" "$target"
  assert_success
  assert_output --partial "Moved released on upstream: (none) -> ${target}."
}

@test "forge-branch: force-moves a branch the commit holds everything of" {
  released_at_seed
  local target
  target="$(git_w rev-parse main)"

  run targets__reach "$(released_target)" "$target"
  assert_success
  assert_output --partial "released on origin: 0 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}

@test "forge-branch: moves past a hotfix that was picked from the commit with -x" {
  released_at_seed
  git_w checkout -q -b released origin/released
  git_w cherry-pick -x "$(git_w rev-parse main~1)"
  git_w push -q origin released
  git_w checkout -q main
  local target
  target="$(git_w rev-parse main)"

  run targets__reach "$(released_target)" "$target"
  assert_success
  assert_output --partial "released on origin: 1 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}

@test "forge-branch: a side commit the commit never received stops the move and is named" {
  released_at_seed
  git_w checkout -q -b released origin/released
  echo side > "$WORK/side"; git_w add side; commit_dated -m "side work"
  local side
  side="$(git_w rev-parse released)"
  git_w push -q origin released
  git_w checkout -q main

  run targets__reach "$(released_target)" "$(git_w rev-parse main)"
  assert_failure
  assert_output --partial "refusing to move released on origin: commit ${side} has no cherry-pick trailer"
  assert_equal "$(origin_tip released)" "$side"
}

@test "forge-branch: a branch already at the commit is left alone" {
  local target
  target="$(git_w rev-parse main)"
  git_w push -q origin "main:refs/heads/released"

  run targets__reach "$(released_target)" "$target"
  assert_success
  assert_output --partial "already at ${target}; nothing to move."
}

@test "forge-branch: a commit this clone does not hold is refused" {
  run targets__reach "$(released_target)" 0123456789abcdef0123456789abcdef01234567
  assert_failure
  assert_output --partial "is not a commit this clone holds"
}

@test "forge-branch: a target that names no branch is refused" {
  run targets__reach "$(@obj '.kind' forge-branch)" "$(git_w rev-parse main)"
  assert_failure
  assert_output --partial "a target names its branch, and this one does not"
}

@test "forge-branch: moves a branch off a version record the commit rewrote in the release files alone" {
  self__lock__set_record latest 1.0.0 "$WORK"
  git_w add .ops/lock
  commit_dated -m "record 1"
  git_w push -q origin "main:refs/heads/released"
  self__lock__set_record latest 2.0.0 "$WORK"
  git_w add .ops/lock
  git_w commit -q --amend -m "record 2"
  git_w push -q --force origin main
  local target
  target="$(git_w rev-parse main)"

  run targets__reach "$(released_target)" "$target"
  assert_success
  assert_output --partial "released on origin: 1 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}
