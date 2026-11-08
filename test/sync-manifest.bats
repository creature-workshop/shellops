#!/usr/bin/env bats
# Covers cli/sync-manifest: a release moves latest and stable in the lock; a
# prerelease name, in any of its forms, moves latest alone, whatever tags the
# repository carries.
#
# cli/sync-manifest runs main unconditionally, so each test invokes it as a
# subprocess against a lock in a throwaway project, PROJ pointing there.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/releases/record/api.sh"

  TMPROOT="$(mktemp -d)"
  WORK="$TMPROOT/work"
  mkdir -p "$WORK"
  write_record_at 1.2.3
}

teardown() {
  rm -rf "$TMPROOT"
}

# A lock recording version $1 as latest and stable alike.
write_record_at() {
  releases__record__set_latest "$1" "$WORK"
  releases__record__set_stable "$1" "$WORK"
}

releases__sync_manifest() {
  run env PROJ="$WORK" "$SHELLOPS_DIR/cli/sync-manifest" "$@"
}

manifest_field() {
  @get __manifest_field__out "$(self__lock__get_section release "$WORK")" ".$1"
  println "$__manifest_field__out"
}

@test "main: a release sets latest and stable" {
  releases__sync_manifest 1.3.0

  assert_success
  assert_equal "$(manifest_field latest)" "1.3.0"
  assert_equal "$(manifest_field stable)" "1.3.0"
}

@test "main: a prerelease sets latest alone and leaves stable" {
  releases__sync_manifest 1.3.0-dev.1

  assert_success
  assert_equal "$(manifest_field latest)" "1.3.0-dev.1"
  assert_equal "$(manifest_field stable)" "1.2.3"
}

@test "main: the version and its certification alone, what the default branch holds, is a name like any other" {
  releases__sync_manifest 1.3.0-dev

  assert_success
  assert_equal "$(manifest_field latest)" "1.3.0-dev"
  assert_equal "$(manifest_field stable)" "1.2.3"

  releases__sync_manifest 1.3.0-4.rc

  assert_success
  assert_equal "$(manifest_field latest)" "1.3.0-4.rc"
}

@test "main: a prerelease keeps stable even when a higher clean tag exists in the repository" {
  git -C "$WORK" init -q
  git -C "$WORK" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false tag -a -m v4.0.0 v4.0.0

  releases__sync_manifest 1.3.0-dev.1

  assert_success
  assert_equal "$(manifest_field stable)" "1.2.3"
}

@test "main: a version that is not semver is refused" {
  releases__sync_manifest nope

  assert_failure
  assert_output --partial "Not valid semver"
}

@test "main: a missing version is refused" {
  releases__sync_manifest

  assert_failure
  assert_output --partial "version not supplied"
}
