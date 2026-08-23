#!/usr/bin/env bats
# Covers `action cargo sync-version` through main: version-source rules, the
# --workspace optional value, and the --from-manifest empty-latest no-op.
#
# The crate write and `cargo update` are stubbed so these cases do not need a
# Rust toolchain. SC2317 is waived because the stubs are assigned as functions
# that bats flags as unreachable.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/cargo/sync-version"

  rust_prepare_cargo() { :; }
  cargo_set_workspace_version() { :; }
  cargo_set_crate_version() { :; }
  cargo() { :; }
}

# ======================================================================
# version source
# ======================================================================

@test "a missing version is an error" {
  run main

  assert_failure
  assert_output --partial "version not supplied"
}

@test "--from-manifest and a positional version are exclusive" {
  run main --from-manifest 1.2.3

  assert_failure
  assert_output --partial "mutually exclusive"
}

@test "an unknown flag is rejected" {
  run main --nope 1.2.3

  assert_failure
  assert_output --partial "Unknown option: --nope"
}

@test "--help prints the usage and exits 0" {
  run main --help

  assert_success
  assert_output --partial "action cargo sync-version"
}

# ======================================================================
# --workspace
# ======================================================================

@test "bare --workspace writes the workspace package" {
  wrote="$(mktemp)"
  cargo_set_workspace_version() { printf 'workspace %s\n' "$1" > "$wrote"; }
  cargo_set_crate_version() { printf 'crate %s\n' "$2" > "$wrote"; }

  run main --workspace 1.2.3

  assert_success
  [ "$(cat "$wrote")" = "workspace 1.2.3" ]
  rm -f "$wrote"
}

@test "--workspace false writes the crate package" {
  wrote="$(mktemp)"
  cargo_set_workspace_version() { printf 'workspace %s\n' "$1" > "$wrote"; }
  cargo_set_crate_version() { printf 'crate %s\n' "$2" > "$wrote"; }

  run main --workspace false --crate demo 1.2.3

  assert_success
  [ "$(cat "$wrote")" = "crate 1.2.3" ]
  rm -f "$wrote"
}

@test "--workspace true writes the workspace package" {
  wrote="$(mktemp)"
  cargo_set_workspace_version() { printf 'workspace %s\n' "$1" > "$wrote"; }
  cargo_set_crate_version() { printf 'crate %s\n' "$2" > "$wrote"; }

  run main --workspace true 1.2.3

  assert_success
  [ "$(cat "$wrote")" = "workspace 1.2.3" ]
  rm -f "$wrote"
}

# ======================================================================
# --from-manifest
# ======================================================================

@test "an empty latest writes nothing" {
  manifest_get() { echo ""; }
  rust_prepare_cargo() { echo 'rust_prepare_cargo should not have run' >&2; exit 1; }

  run main --from-manifest

  assert_success
  assert_output --partial "nothing to sync"
}

@test "--from-manifest writes the recorded version" {
  wrote="$(mktemp)"
  manifest_get() { echo "1.3.0"; }
  cargo_set_workspace_version() { printf '%s\n' "$1" > "$wrote"; }

  run main --from-manifest --workspace true

  assert_success
  [ "$(cat "$wrote")" = "1.3.0" ]
  rm -f "$wrote"
}

@test "a missing latest read is an error" {
  manifest_get() { return 1; }

  run main --from-manifest

  assert_failure
  assert_output --partial "could not read .latest"
}
