#!/usr/bin/env bats
# Covers lib/releases/reach.sh: what a tag's rung reaches at a site on the
# ladder the manifest declares, on every forge the ladder puts there: the
# tag pushed to each, each target reached on that forge's remote, a mirrored
# forge left alone, a site without forges reached as written; and a
# promotion walking every site the rung points at, in the ladder's order.
# The target kind's reach and the git primitives are recorded rather than run.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/reach.sh"

  TMPROOT="$(mktemp -d)"
  make_repo
  export PROJ="$WORK"
  cd "$WORK" || return 1

  REACHES="$BATS_TEST_TMPDIR/reaches"
  PUSHES="$BATS_TEST_TMPDIR/pushes"
  : > "$REACHES"
  : > "$PUSHES"
  targets__reach() { printf '%s %s %s %s\n' "$(@get "$1" '.kind')" "$(@get "$1" '.remote' origin)" "$(@get "$1" '.branch')" "$2" >> "$REACHES"; }
  git__push_tag() { printf '%s %s\n' "$1" "$2" >> "$PUSHES"; }
  git__remote_set() { :; }
  git__authorize_host() { :; }
  LADDER=default
  manifest__get() { case "$1" in promotion) echo "$LADDER" ;; esac; }

  export GITLAB_PROMOTION_TOKEN=gl GITHUB_PROMOTION_TOKEN=gh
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
  promotion__load_ladders "$BATS_TEST_TMPDIR"
  LADDER=short
}

load_shellops_ladder() {
  promotion__load_ladders "$SHELLOPS_DIR/.scripts"
  LADDER=shellops
}

@test "releases__release_reach: a dev tag reaches nothing at forge, and pushes nothing" {
  tag_head 1.2.0-dev.3

  run releases__release_reach forge 1.2.0-dev.3
  assert_success
  assert_output --partial "A dev tag reaches nothing at forge."
  assert_equal "$(cat "$REACHES")" ""
  assert_equal "$(cat "$PUSHES")" ""
}

@test "releases__release_reach: a beta tag is pushed to origin, then reaches the staging branch there" {
  tag_head 1.2.0-beta.1

  run releases__release_reach forge 1.2.0-beta.1
  assert_success
  assert_output --partial "Pushed 1.2.0-beta.1 to origin (origin)."
  assert_equal "$(cat "$PUSHES")" "origin 1.2.0-beta.1"
  assert_equal "$(cat "$REACHES")" "forge-branch origin staging $(head_sha)"
}

@test "releases__release_reach: a stable tag reaches all three at forge, released last" {
  tag_head 1.2.0

  run releases__release_reach forge 1.2.0
  assert_success
  assert_output --partial "A stable tag reaches 3 target(s) at forge with $(head_sha)."
  assert_equal "$(cat "$REACHES")" "forge-branch origin staging $(head_sha)
forge-branch origin preview $(head_sha)
forge-branch origin released $(head_sha)"
}

@test "releases__release_reach: on the shellops ladder, a beta tag reaches main on both staging forges, the tag pushed to each first" {
  load_shellops_ladder
  tag_head 1.2.0-beta.1

  run releases__release_reach staging 1.2.0-beta.1
  assert_success
  assert_equal "$(cat "$PUSHES")" "staging-gitlab 1.2.0-beta.1
staging-github 1.2.0-beta.1"
  assert_equal "$(cat "$REACHES")" "forge-branch staging-gitlab main $(head_sha)
forge-branch staging-github main $(head_sha)"
}

@test "releases__release_reach: on the shellops ladder, the internal site is origin alone, Forgejo being mirrored" {
  load_shellops_ladder
  tag_head 1.2.0-rc.1

  run releases__release_reach internal 1.2.0-rc.1
  assert_success
  assert_output --partial "forgejo is mirrored"
  assert_equal "$(cat "$PUSHES")" "origin 1.2.0-rc.1"
  assert_equal "$(cat "$REACHES")" "forge-branch origin staging $(head_sha)
forge-branch origin preview $(head_sha)"
}

@test "releases__release_reach: on the shellops ladder, an rc tag reaches preview at public" {
  load_shellops_ladder
  tag_head 1.2.0-rc.1

  run releases__release_reach public 1.2.0-rc.1
  assert_success
  assert_equal "$(cat "$REACHES")" "forge-branch public-gitlab preview $(head_sha)
forge-branch public-github preview $(head_sha)"
}

@test "releases__release_reach: a forge that refuses the tag stops the forges after it" {
  load_shellops_ladder
  tag_head 1.2.0-beta.1
  git__push_tag() { printf '%s %s\n' "$1" "$2" >> "$PUSHES"; [ "$1" != staging-gitlab ]; }

  run releases__release_reach staging 1.2.0-beta.1
  assert_failure
  assert_output --partial "gitlab (staging-gitlab) refused the tag 1.2.0-beta.1."
  assert_equal "$(cat "$PUSHES")" "staging-gitlab 1.2.0-beta.1"
  assert_equal "$(cat "$REACHES")" ""
}

@test "releases__release_reach: a forge whose token is unset is refused before anything is pushed" {
  load_shellops_ladder
  tag_head 1.2.0-beta.1
  unset GITLAB_PROMOTION_TOKEN

  run releases__release_reach staging 1.2.0-beta.1
  assert_failure
  assert_output --partial "GITLAB_PROMOTION_TOKEN is unset"
  assert_equal "$(cat "$PUSHES")" ""
}

@test "releases__release_reach: a site the ladder declares no forges at is reached as written, and no tag is pushed" {
  load_short_ladder
  tag_head 1.2.0-rc.1

  run releases__release_reach internal 1.2.0-rc.1
  assert_success
  assert_equal "$(cat "$PUSHES")" ""
  assert_equal "$(cat "$REACHES")" "forge-branch origin preview $(head_sha)"
}

@test "releases__release_reach: a version on a rung the ladder does not climb is refused" {
  load_short_ladder
  tag_head 1.2.0-beta.1

  run releases__release_reach internal 1.2.0-beta.1
  assert_failure
  assert_output --partial "The short ladder climbs dev, rc and stable, not 'beta'."
  assert_equal "$(cat "$REACHES")" ""
}

@test "releases__release_reach: a version no tag records is refused" {
  run releases__release_reach internal 9.9.9
  assert_failure
  assert_output --partial "no tag records 9.9.9"
}

@test "releases__release_promote: a beta tag reaches the internal and staging sites, in the ladder's order" {
  load_shellops_ladder
  tag_head 1.2.0-beta.1

  run releases__release_promote 1.2.0-beta.1
  assert_success
  assert_output --partial "A beta tag reaches internal, staging."
  assert_equal "$(cat "$PUSHES")" "origin 1.2.0-beta.1
staging-gitlab 1.2.0-beta.1
staging-github 1.2.0-beta.1"
  assert_equal "$(cat "$REACHES")" "forge-branch origin staging $(head_sha)
forge-branch staging-gitlab main $(head_sha)
forge-branch staging-github main $(head_sha)"
}

@test "releases__release_promote: a stable tag reaches every site, main on the public duo last" {
  load_shellops_ladder
  tag_head 1.2.0

  run releases__release_promote 1.2.0
  assert_success
  assert_equal "$(tail -n1 "$REACHES")" "forge-branch public-github main $(head_sha)"
  assert_equal "$(wc -l < "$PUSHES")" "5"
}

@test "releases__release_promote: a dev tag reaches no site" {
  tag_head 1.2.0-dev.3

  run releases__release_promote 1.2.0-dev.3
  assert_success
  assert_output --partial "A dev tag reaches no site."
  assert_equal "$(cat "$PUSHES")" ""
}

@test "releases__release_promote: a refused site stops the sites after it" {
  load_shellops_ladder
  tag_head 1.2.0-beta.1
  git__push_tag() { printf '%s %s\n' "$1" "$2" >> "$PUSHES"; [ "$1" != origin ]; }

  run releases__release_promote 1.2.0-beta.1
  assert_failure
  assert_equal "$(cat "$PUSHES")" "origin 1.2.0-beta.1"
}

@test "releases__release_promote: a version on a rung the ladder does not climb is refused" {
  load_short_ladder

  run releases__release_promote 1.2.0-beta.1
  assert_failure
  assert_output --partial "not 'beta'"
}
