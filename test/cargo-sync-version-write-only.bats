#!/usr/bin/env bats
# Without --push the sync only writes: the tree keeps the changes uncommitted
# and nothing reaches the remote.
# shellcheck disable=SC2317,SC2030,SC2031,SC2034

setup() {
  load helpers/cargo_sync_version.bash
  cargo_sync_version_setup
}

@test "without --push the synced files are left uncommitted" {
  make_repo_with_crate engine
  cd "$WORK"
  stub_cargo_writer

  run main --workspace --cargo-path engine/Cargo.toml 1.3.0

  assert_success

  run git log -1 --format=%s
  assert_output "seed"
}

@test "without --push nothing reaches the remote" {
  make_repo_with_crate .
  cd "$WORK"
  stub_cargo_writer
  ARG_BRANCH="main"

  run main 1.3.0

  assert_success

  run git -C "$ORIGIN" log -1 --format=%s main
  assert_output "seed"
}
