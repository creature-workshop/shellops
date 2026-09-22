#!/usr/bin/env bats
# Covers `action release candidate`: the arguments it checks and the commit
# and version it hands to lib/releases/candidate.sh, whose behaviour
# test/releases.candidate.bats covers. The action is sourced; its case "$0"
# guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  PROOFS="$BATS_TEST_TMPDIR/proofs"
  : > "$PROOFS"
  releases__release_candidate() { printf '%s|%s\n' "$1" "$2" >> "$PROOFS"; }
}

@test "candidate: hands the commit and the version to the candidate proof" {
  run main candidate abc123 1.2.0-beta.1
  assert_success
  assert_equal "$(cat "$PROOFS")" "abc123|1.2.0-beta.1"
}

@test "candidate: an empty version is an argument, since a merge may plan nothing" {
  run main candidate abc123 ""
  assert_success
  assert_equal "$(cat "$PROOFS")" "abc123|"
}

@test "candidate: the commit and the version are the two arguments" {
  run main candidate abc123
  assert_failure
  assert_output --partial "expected <sha> <version>, got 1 argument(s)"
  assert_equal "$(cat "$PROOFS")" ""
}

@test "candidate: --help prints the usage" {
  run main candidate --help
  assert_success
  assert_output --partial "action release candidate <sha> <version>"
}
