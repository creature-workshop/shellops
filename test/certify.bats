#!/usr/bin/env bats
# Covers `action certify`: a dev tag starts the attempt on its
# commit, the run publishes one release, a record's tag starts no attempt,
# and the arguments it checks. The attempt itself is recorded, not run;
# test/releases.attempt.bats covers it.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/certify"

  ATTEMPTS="$BATS_TEST_TMPDIR/attempts"
  : > "$ATTEMPTS"
  # The attempt prints OUTCOME, and fails when RED is set.
  OUTCOME=""
  RED=""
  releases__attempt__run() {
    printf '%s\n' "$1" >> "$ATTEMPTS"
    printf '%s\n' "$OUTCOME"
    [ -z "$RED" ]
  }
  git__commit_of() { printf 'commit-of-%s\n' "$1"; }

  PUBLISHED="$BATS_TEST_TMPDIR/published"
  : > "$PUBLISHED"
  releases__release_publish_tag() { printf '%s\n' "$1" >> "$PUBLISHED"; }
}

@test "certify: a dev tag starts the attempt on the tag's commit" {
  run main 0.67.0-4.dev
  assert_success
  assert_equal "$(cat "$ATTEMPTS")" "commit-of-0.67.0-4.dev"
}

@test "certify: the run publishes one release, for the last tag the attempt earned" {
  OUTCOME='{"candidate":"c","version":"0.67.0","earned":["0.67.0-1.alpha","0.67.0-1.beta","0.67.0-1.rc"],"stopped":null}'

  run main 0.67.0-4.dev
  assert_success
  assert_equal "$(cat "$PUBLISHED")" "0.67.0-1.rc"
}

@test "certify: a run that earned no tag publishes the release for its dev tag" {
  OUTCOME='{"candidate":"c","version":"0.67.0","earned":[],"stopped":"alpha"}'
  RED=yes

  run main 0.67.0-4.dev
  assert_failure
  assert_equal "$(cat "$PUBLISHED")" "0.67.0-4.dev"
}

@test "certify: a red attempt publishes the release for the last tag it earned, and the action fails" {
  OUTCOME='{"candidate":"c","version":"0.67.0","earned":["0.67.0-1.alpha"],"stopped":"beta"}'
  RED=yes

  run main 0.67.0-4.dev
  assert_failure
  assert_equal "$(cat "$PUBLISHED")" "0.67.0-1.alpha"
}

@test "certify: a release that cannot be published fails the action" {
  OUTCOME='{"candidate":"c","version":"0.67.0","earned":["0.67.0-1.rc"],"stopped":null}'
  releases__release_publish_tag() { return 1; }

  run main 0.67.0-4.dev
  assert_failure
}

@test "certify: a record's tag starts no attempt, and says so" {
  run main 0.67.0-1.rc
  assert_success
  assert_output --partial "is a record's tag, not a dev tag, so it starts no attempt"
  assert_equal "$(cat "$ATTEMPTS")" ""
  assert_equal "$(cat "$PUBLISHED")" ""
}

@test "certify: a name that is no version starts no attempt" {
  run main nightly
  assert_success
  assert_equal "$(cat "$ATTEMPTS")" ""
}

@test "certify: the tag is the one argument" {
  run main
  assert_failure
  assert_output --partial "expected <tag>, got 0 argument(s)"
  assert_equal "$(cat "$ATTEMPTS")" ""
}

@test "certify: --help prints the usage" {
  run main --help
  assert_success
  assert_output --partial "action certify <tag>"
}
