#!/usr/bin/env bats
# lib/self/structs: the boot names silt as the backend the structs library
# runs on and makes SILT's verbs present, or fails and says so when
# SILT_DIR names no library.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/structs.sh"
}

@test "self__structs__backend: names silt and leaves SILT's verbs present" {
  unset STRUCTS_BACKEND
  self__structs__backend
  assert_equal "$STRUCTS_BACKEND" silt
  run command -v silt__read
  assert_success
}

@test "self__structs__silt: fails and says so when SILT_DIR names no library" {
  export SILT_DIR="$BATS_TEST_TMPDIR/nowhere"
  # The harness made SILT's verbs present already; this is the shell before
  # any boot did.
  unset -f silt__from_yaml
  run self__structs__silt
  assert_failure
  assert_output --partial "SILT_DIR does not name the SILT library"
}
