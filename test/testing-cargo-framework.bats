#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"

  setup_cargo_stub
  setup_proj

  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/api.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  if [[ -n "${STUB_BIN:-}" ]]; then
    rm -rf "$STUB_BIN"
  fi
  return 0
}

setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

# A `cargo` stub on PATH that records the args it was invoked with and exits
# with $CARGO_STUB_EXIT (default 0), so the adapter's argument mapping and
# exit-code passthrough can be asserted without a Rust toolchain.
setup_cargo_stub() {
  STUB_BIN="$(mktemp -d)"
  cat > "$STUB_BIN/cargo" <<'STUB'
#!/bin/sh
echo "cargo $*"
exit "${CARGO_STUB_EXIT:-0}"
STUB
  chmod +x "$STUB_BIN/cargo"
  export PATH="$STUB_BIN:$PATH"
}

# Creates a crate at <dir> whose Cargo.toml declares package name <name> (which
# need not equal the directory name), plus a source file under it.
make_crate() {
  local dir="$1" name="$2"
  mkdir -p "$TEST_PROJ/$dir/src"
  cat > "$TEST_PROJ/$dir/Cargo.toml" <<EOF
[package]
name = "$name"
version = "0.0.0"
edition = "2021"
EOF
  touch "$TEST_PROJ/$dir/src/lib.rs"
}

make_file() {
  local path="$1"
  mkdir -p "$TEST_PROJ/$(dirname "$path")"
  touch "$TEST_PROJ/$path"
}

# ==========================================================================
# registration
# ==========================================================================

@test "cargo: registers itself under the 'cargo' id" {
  run testing_adapter_registered "cargo"
  assert_success
}

@test "cargo: appears in the adapter id registry" {
  run testing_adapter_ids
  assert_success
  assert_output --partial '"cargo"'
}

@test "cargo: re-importing the module does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/api.sh"

  run testing_adapter_ids
  assert_success
  assert_output '["cargo"]'
}

# ==========================================================================
# cargo_run_all
# ==========================================================================

@test "run_all: runs the whole workspace" {
  run cargo_run_all
  assert_success
  assert_output "cargo test --workspace"
}

@test "run_all: passes the cargo exit code through" {
  CARGO_STUB_EXIT=7 run cargo_run_all
  assert_failure 7
}

# ==========================================================================
# cargo_run_selected
# ==========================================================================

@test "run_selected: maps a file to its owning package and runs -p" {
  make_crate "crates/foo" "foo"

  run cargo_run_selected "crates/foo/src/lib.rs"
  assert_success
  assert_output "cargo test -p foo"
}

@test "run_selected: reads the package name from Cargo.toml, not the directory" {
  # The cache crate's package is named "opcache" -- a naive dir-name mapping
  # would pick "cache" and select the wrong (or no) package.
  make_crate "engine/cache" "opcache"

  run cargo_run_selected "engine/cache/src/state.rs"
  assert_success
  assert_output "cargo test -p opcache"
}

@test "run_selected: walks up nested paths to the nearest crate manifest" {
  make_crate "engine/parser" "parser"
  make_file "engine/parser/src/grammar/expr.rs"

  run cargo_run_selected "engine/parser/src/grammar/expr.rs"
  assert_success
  assert_output "cargo test -p parser"
}

@test "run_selected: de-duplicates multiple files in the same package" {
  make_crate "crates/foo" "foo"
  make_file "crates/foo/src/a.rs"
  make_file "crates/foo/src/b.rs"

  run cargo_run_selected "crates/foo/src/a.rs" "crates/foo/src/b.rs"
  assert_success
  assert_output "cargo test -p foo"
}

@test "run_selected: unions packages across crates, sorted" {
  make_crate "crates/zeta" "zeta"
  make_crate "crates/alpha" "alpha"

  run cargo_run_selected "crates/zeta/src/lib.rs" "crates/alpha/src/lib.rs"
  assert_success
  assert_output "cargo test -p alpha -p zeta"
}

@test "run_selected: falls back to a full run when no file maps to a package" {
  make_file "docs/readme.md"

  run cargo_run_selected "docs/readme.md"
  assert_success
  assert_output "cargo test"
}

@test "run_selected: ignores unmapped files but still selects mapped ones" {
  make_crate "crates/foo" "foo"
  make_file "docs/readme.md"

  run cargo_run_selected "docs/readme.md" "crates/foo/src/lib.rs"
  assert_success
  assert_output "cargo test -p foo"
}

@test "run_selected: passes the cargo exit code through" {
  make_crate "crates/foo" "foo"

  CARGO_STUB_EXIT=3 run cargo_run_selected "crates/foo/src/lib.rs"
  assert_failure 3
}

# ==========================================================================
# cargo_package_for_file
# ==========================================================================

@test "package_for_file: returns the owning package name" {
  make_crate "engine/opgen" "op_gen"

  run cargo_package_for_file "engine/opgen/src/main.rs"
  assert_success
  assert_output "op_gen"
}

@test "package_for_file: returns empty when no manifest owns the file" {
  make_file "docs/readme.md"

  run cargo_package_for_file "docs/readme.md"
  assert_success
  assert_output ""
}
