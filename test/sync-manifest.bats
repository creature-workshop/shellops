#!/usr/bin/env bats
# Covers cli/sync-manifest: a release moves latest, stable and the release
# count in the lock; a prerelease moves latest alone, whatever tags the
# repository carries.
#
# cli/sync-manifest runs main unconditionally, so each test invokes it as a
# subprocess against a lock in a throwaway project, PROJ pointing there.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/lock.sh"

  TMPROOT="$(mktemp -d)"
  WORK="$TMPROOT/work"
  mkdir -p "$WORK"
  write_record_at 1.2.3 5
}

teardown() {
  rm -rf "$TMPROOT"
}

# A lock recording version $1 as the $2nd release, latest and stable alike.
write_record_at() {
  self__lock__set_record latest "$1" "$WORK"
  self__lock__set_record stable "$1" "$WORK"
  self__lock__set_record releases "$2" "$WORK"
}

releases__sync_manifest() {
  run env PROJ="$WORK" "$SHELLOPS_DIR/cli/sync-manifest" "$@"
}

manifest_field() {
  self__lock__record "$1" "$WORK"
}

@test "main: a release sets latest and stable and counts one more release" {
  releases__sync_manifest 1.3.0

  assert_success
  assert_equal "$(manifest_field latest)" "1.3.0"
  assert_equal "$(manifest_field stable)" "1.3.0"
  assert_equal "$(manifest_field releases)" "6"
}

@test "main: a prerelease sets latest alone and leaves stable and the count" {
  releases__sync_manifest 1.3.0-dev.1

  assert_success
  assert_equal "$(manifest_field latest)" "1.3.0-dev.1"
  assert_equal "$(manifest_field stable)" "1.2.3"
  assert_equal "$(manifest_field releases)" "5"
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
