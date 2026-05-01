#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/rust.api.sh"

  TEST_TMPDIR="$(mktemp -d)"
  export PROJ="$TEST_TMPDIR"
}

teardown() {
  rm -rf "$TEST_TMPDIR"
}

# ==========================================================================
# Helpers
# ==========================================================================

mock_metadata() {
  local json_file="$TEST_TMPDIR/.metadata.json"
  cat > "$json_file"
  eval "function rust_metadata() { cat '$json_file'; }"
}

write_single_crate_metadata() {
  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "packages": [
    {
      "name": "insights",
      "version": "0.15.1",
      "manifest_path": "$TEST_TMPDIR/Cargo.toml"
    }
  ]
}
EOF
}

write_workspace_metadata() {
  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "packages": [
    {
      "name": "core",
      "version": "2.0.0",
      "manifest_path": "$TEST_TMPDIR/crates/core/Cargo.toml"
    },
    {
      "name": "cli",
      "version": "2.0.0",
      "manifest_path": "$TEST_TMPDIR/crates/cli/Cargo.toml"
    },
    {
      "name": "utils",
      "version": "1.5.0",
      "manifest_path": "$TEST_TMPDIR/crates/utils/Cargo.toml"
    }
  ]
}
EOF
}

# ==========================================================================
# rust_workspace_root
# ==========================================================================

@test "workspace_root: returns workspace_root from metadata" {
  write_single_crate_metadata

  run rust_workspace_root
  assert_success
  assert_output "$TEST_TMPDIR"
}

@test "workspace_root: workspace with multiple crates" {
  write_workspace_metadata

  run rust_workspace_root
  assert_success
  assert_output "$TEST_TMPDIR"
}

# ==========================================================================
# rust_workspace_toml
# ==========================================================================

@test "workspace_toml: appends Cargo.toml to workspace root" {
  write_single_crate_metadata

  run rust_workspace_toml
  assert_success
  assert_output "$TEST_TMPDIR/Cargo.toml"
}

# ==========================================================================
# rust_find_crate
# ==========================================================================

@test "find_crate: finds crate by name in single-crate project" {
  write_single_crate_metadata

  run rust_find_crate "insights"
  assert_success
  assert_output "$TEST_TMPDIR"
}

@test "find_crate: finds crate by name in workspace" {
  write_workspace_metadata
  mkdir -p "$TEST_TMPDIR/crates/cli"

  run rust_find_crate "cli"
  assert_success
  assert_output "$TEST_TMPDIR/crates/cli"
}

@test "find_crate: returns error for unknown crate" {
  write_workspace_metadata

  run rust_find_crate "nonexistent"
  assert_failure
  assert_output --partial "not found"
}

# ==========================================================================
# rust_get_crate_version
# ==========================================================================

@test "get_crate_version: returns version for named crate" {
  write_workspace_metadata

  run rust_get_crate_version "utils"
  assert_success
  assert_output "1.5.0"
}

@test "get_crate_version: returns first package version when no name given" {
  write_workspace_metadata

  run rust_get_crate_version
  assert_success
  assert_output "2.0.0"
}

@test "get_crate_version: returns error for unknown crate" {
  write_workspace_metadata

  run rust_get_crate_version "nonexistent"
  assert_failure
  assert_output --partial "not found"
}

# ==========================================================================
# rust_set_cargo_version
# ==========================================================================

@test "set_cargo_version: updates version in crate Cargo.toml" {
  mkdir -p "$TEST_TMPDIR/crates/myapp"
  cat > "$TEST_TMPDIR/crates/myapp/Cargo.toml" <<'TOML'
[package]
name = "myapp"
version = "1.0.0"
edition = "2024"

[dependencies]
TOML

  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "packages": [
    {
      "name": "myapp",
      "version": "1.0.0",
      "manifest_path": "$TEST_TMPDIR/crates/myapp/Cargo.toml"
    }
  ]
}
EOF

  function cargo() { true; }
  export -f cargo

  run rust_set_cargo_version "myapp" "2.0.0"
  assert_success
  assert_output --partial "Updated"

  run grep 'version = "2.0.0"' "$TEST_TMPDIR/crates/myapp/Cargo.toml"
  assert_success
}

@test "set_cargo_version: no-op when version matches" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name = "myapp"
version = "1.0.0"
TOML

  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "packages": [
    {
      "name": "myapp",
      "version": "1.0.0",
      "manifest_path": "$TEST_TMPDIR/Cargo.toml"
    }
  ]
}
EOF

  run rust_set_cargo_version "myapp" "1.0.0"
  assert_success
  assert_output --partial "already at"
}

@test "set_cargo_version: detects workspace version and updates root" {
  mkdir -p "$TEST_TMPDIR/crates/myapp"

  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = ["crates/myapp"]

[workspace.package]
version = "3.0.0"
TOML

  cat > "$TEST_TMPDIR/crates/myapp/Cargo.toml" <<'TOML'
[package]
name = "myapp"
version.workspace = true
edition = "2024"
TOML

  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "packages": [
    {
      "name": "myapp",
      "version": "3.0.0",
      "manifest_path": "$TEST_TMPDIR/crates/myapp/Cargo.toml"
    }
  ]
}
EOF

  function cargo() { true; }
  export -f cargo

  run rust_set_cargo_version "myapp" "4.0.0"
  assert_success
  assert_output --partial "Updated"

  run grep 'version = "4.0.0"' "$TEST_TMPDIR/Cargo.toml"
  assert_success
}

# ==========================================================================
# rust_set_workspace_version
# ==========================================================================

@test "set_workspace_version: updates workspace.package version" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = ["crates/*"]

[workspace.package]
version = "1.0.0"
edition = "2024"
TOML

  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "packages": []
}
EOF

  run rust_set_workspace_version "2.0.0"
  assert_success
  assert_output --partial "Updated workspace"

  run grep 'version = "2.0.0"' "$TEST_TMPDIR/Cargo.toml"
  assert_success
}

@test "set_workspace_version: no-op when version matches" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = ["crates/*"]

[workspace.package]
version = "1.0.0"
TOML

  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "packages": []
}
EOF

  run rust_set_workspace_version "1.0.0"
  assert_success
  assert_output --partial "already at"
}

# ==========================================================================
# __rust__uses_workspace_version
# ==========================================================================

@test "uses_workspace_version: true for version.workspace = true" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name = "foo"
version.workspace = true
TOML

  run __rust__uses_workspace_version "$TEST_TMPDIR/Cargo.toml"
  assert_success
}

@test "uses_workspace_version: false for direct version" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name = "foo"
version = "1.0.0"
TOML

  run __rust__uses_workspace_version "$TEST_TMPDIR/Cargo.toml"
  assert_failure
}

# ==========================================================================
# __rust__read_workspace_package_version
# ==========================================================================

@test "read_workspace_package_version: reads from workspace.package section" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = ["crates/*"]

[workspace.package]
version = "5.6.7"
edition = "2024"
TOML

  run __rust__read_workspace_package_version "$TEST_TMPDIR/Cargo.toml"
  assert_success
  assert_output "5.6.7"
}

@test "read_workspace_package_version: returns 0.0.0 when section missing" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = ["crates/*"]
TOML

  run __rust__read_workspace_package_version "$TEST_TMPDIR/Cargo.toml"
  assert_success
  assert_output "0.0.0"
}
