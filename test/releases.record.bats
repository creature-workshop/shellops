#!/usr/bin/env bats
# Covers lib/releases/record.sh: the trailer a record carries, the record a
# reader finds at a line's tip, the base a merge request rebases onto, and
# the drift in the release files alone that leaves a tested base tested.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/record.sh"

  TMPROOT="$(mktemp -d)"
  make_repo
  export PROJ="$WORK"
  export GIT_REPO="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# main: a merge, then the record of 1.2.0-dev.7 on top of it, as the release
# job leaves the line.
make_repo() {
  WORK="$TMPROOT/work"
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"
  printf '{"version":"1.1.0"}\n' > "$WORK/manifest.json"
  git_w add file manifest.json
  git_w commit -q -m "merge: the work"
  MERGE="$(git_w rev-parse HEAD)"
  printf '{"version":"1.2.0-dev.7"}\n' > "$WORK/manifest.json"
  git_w add manifest.json
  git_w commit -q -m "chore: release 1.2.0-dev.7 (!12)" -m "$(releases__record__trailer 1.2.0-dev.7)"
}

@test "releases__record__trailer: the trailer naming the version" {
  run releases__record__trailer 1.2.0-rc.1
  assert_output "Release-Record: 1.2.0-rc.1"
}

@test "releases__record__at: the version the record at the tip carries, and nothing for a merge" {
  assert_equal "$(releases__record__at main)" "1.2.0-dev.7"
  assert_equal "$(releases__record__at "$MERGE")" ""

  run releases__record__at nothing-here
  assert_failure
}

@test "releases__record__base_of: the record's parent when the tip is a record, the tip itself otherwise" {
  assert_equal "$(releases__record__base_of main)" "$MERGE"
  assert_equal "$(releases__record__base_of "$MERGE")" "$MERGE"

  run releases__record__base_of nothing-here
  assert_failure
}

@test "releases__record__files_only_drift: true across a rewritten record, false once other work landed" {
  git_w tag dev.7
  printf '{"version":"1.2.0-rc.1"}\n' > "$WORK/manifest.json"
  git_w add manifest.json
  git_w commit -q --amend -m "chore: release 1.2.0-rc.1 (!12)" -m "$(releases__record__trailer 1.2.0-rc.1)"
  assert_equal "$(releases__record__files_only_drift dev.7 main)" true
  assert_equal "$(releases__record__files_only_drift "$MERGE" main)" true

  echo more > "$WORK/file"
  git_w add file
  git_w commit -q -m "merge: more work"
  assert_equal "$(releases__record__files_only_drift dev.7 main)" false

  run releases__record__files_only_drift dev.7 nothing-here
  assert_failure
}
