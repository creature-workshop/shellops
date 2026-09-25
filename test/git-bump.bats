#!/usr/bin/env bats
# Covers cli/git-bump's flag handling: the two validators that refuse a second
# flag from the same family, the pairing of a release flag with a pre-release
# one, and the dry-run and --from-plan readers.
#
# cli/git-bump runs main unconditionally, so each test invokes it as a
# subprocess in a throwaway repo whose only tag is v1.0.0. PROJ points at that
# repo, which carries no manifest, so the planned version comes from the tag, on
# the dev channel a silent manifest gives, and the run also reports that it
# found no manifest to read.

setup() {
  load helpers/setup.bash

  TMPROOT="$(mktemp -d)"
  make_repo
  cd "$WORK" || return 1
}

teardown() {
  rm -rf "$TMPROOT"
}

# A repo tagged v1.0.0 with one commit after the tag, so HEAD is untagged.
make_repo() {
  WORK="$TMPROOT/work"

  git init -q -b main "$WORK"
  git -C "$WORK" config user.name test
  git -C "$WORK" config user.email test@example.com
  echo 'seed' > "$WORK/file"
  git -C "$WORK" add file
  git -C "$WORK" commit -q -m "seed"
  git -C "$WORK" tag -a v1.0.0 -m v1.0.0
  echo 'next' > "$WORK/file"
  git -C "$WORK" commit -qam "next"
}

git_bump() {
  run env PROJ="$WORK" "$SHELLOPS_DIR/cli/git-bump" "$@"
}

@test "main: --major with --minor is refused as two release flags" {
  git_bump --major --minor

  assert_failure
  assert_output --partial "Only one release flag may be specified"
}

@test "main: --minor with --patch is refused as two release flags" {
  git_bump --minor --patch

  assert_failure
  assert_output --partial "Only one release flag may be specified"
}

@test "main: --dev with --alpha is refused as two pre-release flags" {
  git_bump --dev --alpha

  assert_failure
  assert_output --partial "Only one pre-release flag may be specified"
}

@test "main: --beta with --rc is refused as two pre-release flags" {
  git_bump --beta --rc

  assert_failure
  assert_output --partial "Only one pre-release flag may be specified"
}

@test "main: a release flag pairs with a pre-release flag to target a future release" {
  git_bump --major --dev --dry-run

  assert_success
  assert_line "2.0.0-dev.1"
}

@test "main: --dry-run prints the planned version and leaves HEAD untagged" {
  git_bump --dry-run

  assert_success
  assert_line "1.0.1-dev.1"

  run git tag --points-at HEAD
  assert_output ""
}

@test "main: --from-plan is refused without --dry-run" {
  git_bump --from-plan 1.2.3

  assert_failure
  assert_output --partial "--from-plan requires --dry-run"
}

@test "main: HEAD carrying a bare version tag is refused, naming that tag" {
  git -C "$WORK" -c tag.gpgSign=false tag 1.0.1-dev.1

  git_bump
  assert_failure
  assert_output --partial "HEAD is already tagged with version '1.0.1-dev.1'"
}
