#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # each case sets the backend for itself
# lib/self/structs: the boot's choice of the backend the structs library
# runs on: jq when jq is on the PATH, awk when it is not, a pinned
# STRUCTS_BACKEND kept as it is, and under silt SILT's verbs made present,
# or a failure that says so when SILT_DIR names no library.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/structs.sh"
}

@test "self__structs__backend: jq when jq is on the PATH and nothing set it" {
  unset STRUCTS_BACKEND
  self__structs__backend
  assert_equal "$STRUCTS_BACKEND" jq
}

@test "self__structs__backend: awk when no jq is on the PATH" {
  unset STRUCTS_BACKEND
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  __path="$PATH"
  PATH="$BATS_TEST_TMPDIR/bin"
  self__structs__backend
  PATH="$__path"
  assert_equal "$STRUCTS_BACKEND" awk
}

@test "self__structs__backend: a pinned backend is kept" {
  STRUCTS_BACKEND="awk"
  self__structs__backend
  assert_equal "$STRUCTS_BACKEND" awk
}

@test "self__structs__backend: under silt, SILT's verbs are present afterwards" {
  STRUCTS_BACKEND="silt"
  self__structs__backend
  run command -v silt__read
  assert_success
}

@test "self__structs__silt: fails and says so when SILT_DIR names no library" {
  export SILT_DIR="$BATS_TEST_TMPDIR/nowhere"
  run self__structs__silt
  assert_failure
  assert_output --partial "SILT_DIR does not name the SILT library"
}
