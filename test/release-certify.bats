#!/usr/bin/env bats
# Covers `action release certify`: a dev tag starts the attempt on its
# commit, a record's tag starts none, and the arguments it checks. The
# attempt itself is recorded, not run; test/releases.attempt.bats covers it.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  ATTEMPTS="$BATS_TEST_TMPDIR/attempts"
  : > "$ATTEMPTS"
  releases__attempt__run() { printf '%s\n' "$1" >> "$ATTEMPTS"; }
  git__commit_of() { printf 'commit-of-%s\n' "$1"; }
}

@test "certify: a dev tag starts the attempt on the tag's commit" {
  run main certify 0.67.0-4.dev
  assert_success
  assert_equal "$(cat "$ATTEMPTS")" "commit-of-0.67.0-4.dev"
}

@test "certify: a record's tag starts no attempt, and says so" {
  run main certify 0.67.0-1.rc
  assert_success
  assert_output --partial "is a record's tag, not a dev tag, so it starts no attempt"
  assert_equal "$(cat "$ATTEMPTS")" ""
}

@test "certify: a name that is no version starts no attempt" {
  run main certify nightly
  assert_success
  assert_equal "$(cat "$ATTEMPTS")" ""
}

@test "certify: the tag is the one argument" {
  run main certify
  assert_failure
  assert_output --partial "expected <tag>, got 0 argument(s)"
  assert_equal "$(cat "$ATTEMPTS")" ""
}

@test "certify: --help prints the usage" {
  run main certify --help
  assert_success
  assert_output --partial "action release certify <tag>"
}
