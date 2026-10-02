#!/usr/bin/env bats
# Covers lib/releases/record.sh: the record's fields in the lock, the trailer
# a record carries, and the record a reader tells at a ref.

setup() {
  load helpers/setup.bash

  import \
    "$SHELLOPS_DIR/lib/releases/record.sh" \
    "$SHELLOPS_DIR/lib/self/lock.sh"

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

# main: a merge, then a record of 1.2.0-dev.7 on top of it.
make_repo() {
  WORK="$TMPROOT/work"
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"
  self__lock__set_record latest 1.1.0 "$WORK"
  git_w add file .ops/lock
  git_w commit -q -m "merge: the work"
  MERGE="$(git_w rev-parse HEAD)"
  self__lock__set_record latest 1.2.0-dev.7 "$WORK"
  git_w add .ops/lock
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

@test "releases__record__field: the field from the lock, else from a manifest.json that still carries it, and a refusal when neither does" {
  assert_equal "$(releases__record__field latest)" "1.2.0-dev.7"

  rm "$WORK/.ops/lock"
  jq '.latest = "0.9.0" | .stable = "0.8.0"' "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" > "$WORK/manifest.json"
  assert_equal "$(releases__record__field latest)" "0.9.0"
  assert_equal "$(releases__record__field stable)" "0.8.0"

  rm "$WORK/manifest.json"
  run releases__record__field latest
  assert_failure
}

@test "releases__record__set: writes the field to the lock, and the manifest.json beside it is left alone" {
  printf '{"latest":"0.9.0"}\n' > "$WORK/manifest.json"
  releases__record__set latest 1.3.0

  assert_equal "$(self__lock__record latest "$WORK")" "1.3.0"
  assert_equal "$(releases__record__field latest)" "1.3.0"
  assert_equal "$(cat "$WORK/manifest.json")" '{"latest":"0.9.0"}'
}

