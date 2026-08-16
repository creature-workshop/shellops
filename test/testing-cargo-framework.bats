#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"

  setup_cargo_stub
  setup_proj

  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"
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

# Declares the members of the workspace the suite manifest names, standing in
# for `cargo metadata` so the runner's membership filter can be asserted without
# a Rust toolchain (and without the manifest existing on disk).
mock_workspace_members() {
  MOCK_WORKSPACE_MEMBERS="$*"
  cargo_workspace_member_names() {
    # shellcheck disable=SC2086
    @arr $MOCK_WORKSPACE_MEMBERS
  }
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
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"

  run testing_adapter_ids
  assert_success
  assert_output '["cargo"]'
}

# ==========================================================================
# cargo_run_all
# ==========================================================================

@test "run_all: runs the whole workspace" {
  run cargo_run_all '{}'
  assert_success
  assert_output "cargo test --workspace"
}

@test "run_all: passes the cargo exit code through" {
  CARGO_STUB_EXIT=7 run cargo_run_all '{}'
  assert_failure 7
}

@test "run_all: targets the workspace named by the suite manifest" {
  run cargo_run_all '{"manifest":"engine/Cargo.toml"}'
  assert_success
  assert_output "cargo test --workspace --manifest-path $PROJ/engine/Cargo.toml"
}

# ==========================================================================
# cargo_run_selected
# ==========================================================================

@test "run_selected: maps a file to its owning package and runs -p" {
  make_crate "crates/foo" "foo"

  run cargo_run_selected '{}' "crates/foo/src/lib.rs"
  assert_success
  assert_output "cargo test -p foo"
}

@test "run_selected: reads the package name from Cargo.toml, not the directory" {
  # The cache crate's package is named "opcache" -- a naive dir-name mapping
  # would pick "cache" and select the wrong (or no) package.
  make_crate "engine/cache" "opcache"

  run cargo_run_selected '{}' "engine/cache/src/state.rs"
  assert_success
  assert_output "cargo test -p opcache"
}

@test "run_selected: walks up nested paths to the nearest crate manifest" {
  make_crate "engine/parser" "parser"
  make_file "engine/parser/src/grammar/expr.rs"

  run cargo_run_selected '{}' "engine/parser/src/grammar/expr.rs"
  assert_success
  assert_output "cargo test -p parser"
}

@test "run_selected: de-duplicates multiple files in the same package" {
  make_crate "crates/foo" "foo"
  make_file "crates/foo/src/a.rs"
  make_file "crates/foo/src/b.rs"

  run cargo_run_selected '{}' "crates/foo/src/a.rs" "crates/foo/src/b.rs"
  assert_success
  assert_output "cargo test -p foo"
}

@test "run_selected: unions packages across crates, sorted" {
  make_crate "crates/zeta" "zeta"
  make_crate "crates/alpha" "alpha"

  run cargo_run_selected '{}' "crates/zeta/src/lib.rs" "crates/alpha/src/lib.rs"
  assert_success
  assert_output "cargo test -p alpha -p zeta"
}

@test "run_selected: falls back to a full run when no file maps to a package" {
  make_file "docs/readme.md"

  run cargo_run_selected '{}' "docs/readme.md"
  assert_success
  assert_output "cargo test"
}

@test "run_selected: ignores unmapped files but still selects mapped ones" {
  make_crate "crates/foo" "foo"
  make_file "docs/readme.md"

  run cargo_run_selected '{}' "docs/readme.md" "crates/foo/src/lib.rs"
  assert_success
  assert_output "cargo test -p foo"
}

@test "run_selected: passes the cargo exit code through" {
  make_crate "crates/foo" "foo"

  CARGO_STUB_EXIT=3 run cargo_run_selected '{}' "crates/foo/src/lib.rs"
  assert_failure 3
}

@test "run_selected: targets the suite manifest while selecting packages" {
  make_crate "engine/cache" "opcache"
  mock_workspace_members opcache

  run cargo_run_selected '{"manifest":"engine/Cargo.toml"}' "engine/cache/src/state.rs"
  assert_success
  assert_output "cargo test --manifest-path $PROJ/engine/Cargo.toml -p opcache"
}

@test "run_selected: a source outside the target workspace contributes no -p" {
  # engine/lowering/fuzz declares its own [workspace], so lowering-fuzz owns
  # sources under engine/ without being a member of the engine workspace --
  # `-p lowering-fuzz` there aborts the whole run.
  make_crate "engine/cache" "opcache"
  make_crate "engine/lowering/fuzz" "lowering-fuzz"
  make_file "engine/lowering/fuzz/fuzz_targets/lowering.rs"
  mock_workspace_members opcache lowering

  run cargo_run_selected '{"manifest":"engine/Cargo.toml"}' \
    "engine/cache/src/state.rs" "engine/lowering/fuzz/fuzz_targets/lowering.rs"
  assert_success
  assert_output "cargo test --manifest-path $PROJ/engine/Cargo.toml -p opcache"
}

@test "run_selected: falls back to a full run when every package is a non-member" {
  make_crate "engine/lowering/fuzz" "lowering-fuzz"
  mock_workspace_members opcache lowering

  run cargo_run_selected '{"manifest":"engine/Cargo.toml"}' \
    "engine/lowering/fuzz/src/lib.rs"
  assert_success
  assert_output "cargo test --manifest-path $PROJ/engine/Cargo.toml"
}

@test "run_selected: skips the membership lookup when the suite names no manifest" {
  make_crate "crates/foo" "foo"
  cargo_workspace_member_names() {
    echo "membership lookup should not run without a manifest" >&2
    return 1
  }

  run cargo_run_selected '{}' "crates/foo/src/lib.rs"
  assert_success
  assert_output "cargo test -p foo"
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

# ==========================================================================
# cargo_suite_schema / cargo_suite_defaults (contract: self-describing plugin)
# ==========================================================================

@test "suite_schema: pins the runner const and exposes no glob (package-based)" {
  local frag
  frag="$(cargo_suite_schema)"
  assert_equal "$(@get "$frag" '.properties.runner.const')" "cargo"
  assert_equal "$(@get "$frag" '.additionalProperties')" "false"
  # Cargo selects by package, not file glob: it must NOT expose bats's layout.
  assert_equal "$(@get "$frag" '.properties.glob' 'absent')" "absent"
  assert_equal "$(@get "$frag" '.properties.root' 'absent')" "absent"
}

@test "suite_defaults: a bare cargo suite gathers Rust sources for the package walk" {
  local d
  d="$(cargo_suite_defaults)"
  assert_equal "$(@get "$d" '.runner')" "cargo"
  assert_equal "$(@get "$d" '.glob')" "*.rs"
  assert_equal "$(printf '%s' "$d" | jq -c '.discovery')" '["crate"]'
}

@test "strategies: cargo opts into its package-based crate strategy; the fragment names no discovery" {
  # The opt-in lives in cargo_strategies, not the fragment: the composer
  # generates cargo's discovery enum as "default" plus these opted-in strategies,
  # so the bare fragment carries no discovery property of its own.
  assert_equal "$(@get "$(cargo_suite_schema)" '.properties.discovery' 'absent')" "absent"
  assert_equal "$(printf '%s' "$(cargo_strategies)" | jq -c '.')" '["crate"]'
}

# ==========================================================================
# cargo_discover ("crate" strategy)
# ==========================================================================

@test "discover: crate gathers the area's Rust sources that belong to a package" {
  make_crate "crates/foo" "foo"
  make_crate "crates/bar" "bar"

  run cargo_discover "crate" '["crates"]' '["*.rs"]' '[]'
  assert_success
  assert_output '["crates/bar/src/lib.rs","crates/foo/src/lib.rs"]'
}

@test "discover: crate drops sources that resolve to no package" {
  make_crate "crates/foo" "foo"
  make_file "docs/notes.rs"

  run cargo_discover "crate" '["crates","docs"]' '["*.rs"]' '[]'
  assert_success
  assert_output '["crates/foo/src/lib.rs"]'
}

@test "discover: crate honors the exclude patterns" {
  make_crate "crates/foo" "foo"
  make_file "crates/foo/src/generated.rs"

  run cargo_discover "crate" '["crates"]' '["*.rs"]' '["generated.rs"]'
  assert_success
  assert_output '["crates/foo/src/lib.rs"]'
}

@test "discover: a strategy cargo does not own yields an empty array" {
  make_crate "crates/foo" "foo"

  # "filename" is resolver-owned and cargo does not opt into it, so cargo_discover
  # contributes nothing for it.
  run cargo_discover "filename" '["crates"]' '["*.rs"]' '[]'
  assert_success
  assert_output '[]'
}

@test "attach_tests: a cargo suite resolves its area's crate sources via crate discovery" {
  make_crate "crates/foo" "foo"

  local suites='{"cargo":{"runner":"cargo","glob":"*.rs","discovery":["crate"]}}'

  run testing_attach_tests '{"rust":{"paths":["crates"]}}' "$suites"
  assert_success
  assert_equal "$(jq -c '.rust.tests.cargo' <<< "$output")" '["crates/foo/src/lib.rs"]'
}
