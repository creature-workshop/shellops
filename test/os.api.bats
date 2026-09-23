#!/usr/bin/env bats
# Covers lib/os: a path resolves to the nearest directory that exists at or
# above it, so a caller holding a path not yet on disk still has a real
# directory to run in.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/os/api.sh"

  ROOT="$BATS_TEST_TMPDIR/root"
  mkdir -p "$ROOT/present"
}

@test "os__existing_dir: an existing directory resolves to itself" {
  run os__existing_dir "$ROOT/present"
  assert_success
  assert_output "$ROOT/present"
}

@test "os__existing_dir: a missing leaf resolves to its parent" {
  run os__existing_dir "$ROOT/present/file.txt"
  assert_success
  assert_output "$ROOT/present"
}

@test "os__existing_dir: several missing levels resolve to the nearest existing ancestor" {
  run os__existing_dir "$ROOT/present/a/b/c/file.txt"
  assert_success
  assert_output "$ROOT/present"
}

@test "os__existing_dir: the root resolves to itself, and a path with no existing ancestor stops there" {
  run os__existing_dir /
  assert_success
  assert_output "/"
  run os__existing_dir "/no-such-root-$$/deeper/file.txt"
  assert_success
  assert_output "/"
}

@test "os__existing_dir: an empty path resolves to nothing" {
  run os__existing_dir ""
  assert_success
  assert_output ""
}
