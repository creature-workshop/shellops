#!/usr/bin/env bats
# Covers lib/releases/reach.sh: what a tag's rung reaches at a site on the
# ladder the manifest declares, with the target kind's reach recorded rather
# than run.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/reach.sh"

  TMPROOT="$(mktemp -d)"
  make_repo
  export PROJ="$WORK"
  cd "$WORK" || return 1

  REACHES="$BATS_TEST_TMPDIR/reaches"
  : > "$REACHES"
  targets_reach() { printf '%s %s %s\n' "$(@get "$1" '.kind')" "$(@get "$1" '.branch')" "$2" >> "$REACHES"; }
  LADDER=default
  manifest_get() { case "$1" in promotion) echo "$LADDER" ;; esac; }
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A repository with one commit on main.
make_repo() {
  WORK="$TMPROOT/work"
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"; git_w add file; git_w commit -q -m seed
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

load_shellops_ladder() {
  promotion_load_ladders "$SHELLOPS_DIR/.scripts"
  LADDER=shellops
}

@test "release_reach: a dev tag reaches nothing at forge" {
  tag_head 1.2.0-dev.3

  run release_reach forge 1.2.0-dev.3
  assert_success
  assert_output --partial "A dev tag reaches nothing at forge."
  assert_equal "$(cat "$REACHES")" ""
}

@test "release_reach: a beta tag reaches the staging branch at forge" {
  tag_head 1.2.0-beta.1

  run release_reach forge 1.2.0-beta.1
  assert_success
  assert_equal "$(cat "$REACHES")" "forge-branch staging $(head_sha)"
}

@test "release_reach: a stable tag reaches all three at forge, released last" {
  tag_head 1.2.0

  run release_reach forge 1.2.0
  assert_success
  assert_output --partial "A stable tag reaches 3 target(s) at forge with $(head_sha)."
  assert_equal "$(cat "$REACHES")" "forge-branch staging $(head_sha)
forge-branch preview $(head_sha)
forge-branch released $(head_sha)"
}

@test "release_reach: on the shellops ladder, an rc tag reaches preview at public" {
  load_shellops_ladder
  tag_head 1.2.0-rc.1

  run release_reach public 1.2.0-rc.1
  assert_success
  assert_equal "$(cat "$REACHES")" "forge-branch preview $(head_sha)"
}

@test "release_reach: the ladder the manifest declares decides what a rung reaches" {
  load_short_ladder
  tag_head 1.2.0-rc.1

  run release_reach internal 1.2.0-rc.1
  assert_success
  assert_equal "$(cat "$REACHES")" "forge-branch preview $(head_sha)"
}

@test "release_reach: a version on a rung the ladder does not climb is refused" {
  load_short_ladder
  tag_head 1.2.0-beta.1

  run release_reach internal 1.2.0-beta.1
  assert_failure
  assert_output --partial "The short ladder climbs dev, rc and stable, not 'beta'."
  assert_equal "$(cat "$REACHES")" ""
}

@test "release_reach: a version no tag records is refused" {
  run release_reach internal 9.9.9
  assert_failure
  assert_output --partial "no tag records 9.9.9"
}
