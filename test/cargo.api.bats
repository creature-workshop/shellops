#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  load helpers/path_without.bash
  source "$SHELLOPS_DIR/lib/cargo/api.sh"
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  TEST_TMPDIR="$(mktemp -d)"
  export PROJ="$TEST_TMPDIR"
}

teardown() {
  rm -rf "$TEST_TMPDIR"
}

mock_metadata() {
  local json_file="$TEST_TMPDIR/.metadata.json"
  cat > "$json_file"
  eval "function cargo__metadata() { cat '$json_file'; }"
}

write_blizz_workspace_metadata() {
  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "workspace_members": ["path+file://$TEST_TMPDIR#2.0.1", "path+file://$TEST_TMPDIR/blizz-derive#2.0.1"],
  "packages": [
    {
      "name": "blizz",
      "id": "path+file://$TEST_TMPDIR#2.0.1",
      "version": "2.0.1",
      "manifest_path": "$TEST_TMPDIR/Cargo.toml",
      "dependencies": [
        {"name": "blizz-derive", "path": "$TEST_TMPDIR/blizz-derive"}
      ]
    },
    {
      "name": "blizz-derive",
      "id": "path+file://$TEST_TMPDIR/blizz-derive#2.0.1",
      "version": "2.0.1",
      "manifest_path": "$TEST_TMPDIR/blizz-derive/Cargo.toml",
      "dependencies": []
    }
  ]
}
EOF
}

write_engine_workspace_metadata() {
  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "workspace_members": ["path+file://$TEST_TMPDIR/ast#0.1.0", "path+file://$TEST_TMPDIR/errors#0.1.0", "path+file://$TEST_TMPDIR/parser#0.1.0", "path+file://$TEST_TMPDIR/cli#0.1.0", "path+file://$TEST_TMPDIR/posix#0.1.0"],
  "packages": [
    {
      "name": "ast",
      "id": "path+file://$TEST_TMPDIR/ast#0.1.0",
      "version": "0.1.0",
      "manifest_path": "$TEST_TMPDIR/ast/Cargo.toml",
      "dependencies": []
    },
    {
      "name": "errors",
      "id": "path+file://$TEST_TMPDIR/errors#0.1.0",
      "version": "0.1.0",
      "manifest_path": "$TEST_TMPDIR/errors/Cargo.toml",
      "dependencies": []
    },
    {
      "name": "parser",
      "id": "path+file://$TEST_TMPDIR/parser#0.1.0",
      "version": "0.1.0",
      "manifest_path": "$TEST_TMPDIR/parser/Cargo.toml",
      "dependencies": [
        {"name": "ast", "path": "$TEST_TMPDIR/ast"},
        {"name": "errors", "path": "$TEST_TMPDIR/errors"}
      ]
    },
    {
      "name": "cli",
      "id": "path+file://$TEST_TMPDIR/cli#0.1.0",
      "version": "0.1.0",
      "manifest_path": "$TEST_TMPDIR/cli/Cargo.toml",
      "dependencies": [
        {"name": "parser", "path": "$TEST_TMPDIR/parser"},
        {"name": "errors", "path": "$TEST_TMPDIR/errors"}
      ]
    },
    {
      "name": "posix",
      "id": "path+file://$TEST_TMPDIR/posix#0.1.0",
      "version": "0.1.0",
      "manifest_path": "$TEST_TMPDIR/posix/Cargo.toml",
      "dependencies": []
    }
  ]
}
EOF
}

write_single_crate_metadata() {
  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "workspace_members": ["path+file://$TEST_TMPDIR#1.0.0"],
  "packages": [
    {
      "name": "myapp",
      "id": "path+file://$TEST_TMPDIR#1.0.0",
      "version": "1.0.0",
      "manifest_path": "$TEST_TMPDIR/Cargo.toml",
      "dependencies": [
        {"name": "serde", "version": "1.0"}
      ]
    }
  ]
}
EOF
}

write_multi_crate_workspace_metadata() {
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

write_insights_metadata() {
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

write_with_unpublishable_metadata() {
  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "workspace_members": ["path+file://$TEST_TMPDIR#1.0.0", "path+file://$TEST_TMPDIR/fuzz#0.0.0"],
  "packages": [
    {
      "name": "app",
      "id": "path+file://$TEST_TMPDIR#1.0.0",
      "version": "1.0.0",
      "manifest_path": "$TEST_TMPDIR/Cargo.toml",
      "dependencies": []
    },
    {
      "name": "app-fuzz",
      "id": "path+file://$TEST_TMPDIR/fuzz#0.0.0",
      "version": "0.0.0",
      "publish": false,
      "manifest_path": "$TEST_TMPDIR/fuzz/Cargo.toml",
      "dependencies": [
        {"name": "app", "path": "$TEST_TMPDIR"}
      ]
    }
  ]
}
EOF
}

write_cargo_toml() {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = [".", "blizz-derive"]

[workspace.package]
version = "2.0.1"
edition = "2024"

[workspace.dependencies]
blizz-derive = { path = "blizz-derive", version = "=2.0.1" }

[package]
name = "blizz"
version.workspace = true

[dependencies]
blizz-derive.workspace = true
crossterm = "0.29"
rand = "0.10.1"

[dev-dependencies]
tempfile = "3"
TOML
}

@test "cargo__bin_name_is_valid: accepts mixed case, digits, hyphen and underscore" {
  [ "$(cargo__bin_name_is_valid "Api2-worker_v3")" = true ]
}

@test "cargo__bin_name_is_valid: accepts a lone lowercase name" {
  [ "$(cargo__bin_name_is_valid "api")" = true ]
}

@test "cargo__bin_name_is_valid: rejects an embedded newline in the whole value" {
  [ "$(cargo__bin_name_is_valid "$(printf 'api\nworker')")" = false ]
}

@test "cargo__bin_name_is_valid: rejects a leading hyphen, which cargo reads as a flag" {
  [ "$(cargo__bin_name_is_valid "-api")" = false ]
}

@test "cargo__bin_name_is_valid: rejects an empty name" {
  [ "$(cargo__bin_name_is_valid "")" = false ]
}

@test "cargo__bin_name_is_valid: rejects list punctuation" {
  [ "$(cargo__bin_name_is_valid "api,worker")" = false ]
}

@test "cargo__bin_name_is_valid: rejects a dot" {
  [ "$(cargo__bin_name_is_valid "api.worker")" = false ]
}

@test "cargo__has_dep: finds dep in dependencies section" {
  write_cargo_toml

  assert_equal "$(cargo__has_dep "$TEST_TMPDIR/Cargo.toml" "crossterm")" true
}

@test "cargo__has_dep: finds dep in workspace.dependencies" {
  write_cargo_toml

  assert_equal "$(cargo__has_dep "$TEST_TMPDIR/Cargo.toml" "blizz-derive")" true
}

@test "cargo__has_dep: finds dep in dev-dependencies" {
  write_cargo_toml

  assert_equal "$(cargo__has_dep "$TEST_TMPDIR/Cargo.toml" "tempfile")" true
}

@test "cargo__has_dep: false for a missing dep" {
  write_cargo_toml

  assert_equal "$(cargo__has_dep "$TEST_TMPDIR/Cargo.toml" "nonexistent")" false
}

@test "internal_deps: detects blizz -> blizz-derive" {
  write_blizz_workspace_metadata

  run cargo__workspace_get_internal_deps
  assert_success
  assert_output --partial '"dep":"blizz-derive"'
  assert_output --partial '"consumer"'
}

@test "internal_deps: detects multi-level deps in engine workspace" {
  write_engine_workspace_metadata

  result="$(cargo__workspace_get_internal_deps)"
  count="$(echo "$result" | jq 'length')"

  # parser depends on ast + errors, cli depends on parser + errors = 4 internal deps
  assert_equal "$count" "4"
}

@test "internal_deps: returns empty for single crate" {
  write_single_crate_metadata

  run cargo__workspace_get_internal_deps
  assert_success
  assert_struct "[]"
}

@test "internal_deps: ignores external deps" {
  write_single_crate_metadata

  result="$(cargo__workspace_get_internal_deps)"
  count="$(echo "$result" | jq 'length')"
  assert_equal "$count" "0"
}

@test "sync_manifests: workspace toml plus each consumer manifest, once each" {
  write_engine_workspace_metadata

  # shellcheck disable=SC2119  # the bare call exercises the default manifest path
  result="$(cargo__workspace_sync_manifests)"

  # parser and cli each pin two internal deps; each manifest appears once.
  assert_equal "$(echo "$result" | jq 'length')" "3"
  assert_equal "$(echo "$result" | jq -r '.[0]')" "$TEST_TMPDIR/Cargo.toml"
  assert_equal "$(echo "$result" | jq -r 'sort | join(",")')" \
    "$TEST_TMPDIR/Cargo.toml,$TEST_TMPDIR/cli/Cargo.toml,$TEST_TMPDIR/parser/Cargo.toml"
}

@test "sync_manifests: a crate without internal deps is just its own toml" {
  write_single_crate_metadata

  # shellcheck disable=SC2119  # the bare call exercises the default manifest path
  result="$(cargo__workspace_sync_manifests)"

  assert_equal "$(echo "$result" | jq -r 'join(",")')" "$TEST_TMPDIR/Cargo.toml"
}

@test "publishable_members: returns both members of blizz workspace" {
  write_blizz_workspace_metadata

  run cargo__workspace_get_publishable_members
  assert_success

  local members
  members="$(echo "$output" | jq -r '. | sort | join(",")')"
  assert_equal "$members" "blizz,blizz-derive"
}

@test "publishable_members: returns all publishable engine members" {
  write_engine_workspace_metadata

  run cargo__workspace_get_publishable_members
  assert_success

  local members
  members="$(echo "$output" | jq -r '. | sort | join(",")')"
  # engine workspace ships ast, cli, errors, opcache, op_gen, parser, posix
  assert [ -n "$(echo "$members" | grep -E '^(ast|cli|errors|op_gen|opcache|parser|posix)(,|$)')" ]
}

@test "publishable_members: single crate returns just that crate" {
  write_single_crate_metadata

  run cargo__workspace_get_publishable_members
  assert_success
  assert_struct '["myapp"]'
}

@test "publishable_members: skips publish=false members" {
  write_with_unpublishable_metadata

  run cargo__workspace_get_publishable_members
  assert_success
  assert_struct '["app"]'
  refute_output --partial "app-fuzz"
}

@test "member_names: returns every member of the workspace" {
  write_blizz_workspace_metadata

  run cargo__workspace_member_names
  assert_success
  assert_struct '["blizz","blizz-derive"]'
}

@test "member_names: keeps members that opt out of publishing" {
  # Membership is what `-p NAME` accepts; publishability is a separate axis.
  write_with_unpublishable_metadata

  run cargo__workspace_member_names
  assert_success
  assert_struct '["app","app-fuzz"]'
}

@test "sync_versions: updates version in workspace.dependencies section" {
  write_blizz_workspace_metadata
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace.dependencies]
blizz-derive = { path = "blizz-derive", version = "=1.0.0" }

[dependencies]
blizz-derive.workspace = true
TOML

  cargo__workspace_sync_versions "2.0.1"
  run grep 'version' "$TEST_TMPDIR/Cargo.toml"
  assert_output --partial '= "=2.0.1"'
}

@test "sync_versions: inserts version when missing" {
  write_blizz_workspace_metadata
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace.dependencies]
blizz-derive = { path = "blizz-derive" }
TOML

  cargo__workspace_sync_versions "2.0.1"
  run grep 'version' "$TEST_TMPDIR/Cargo.toml"
  assert_output --partial '= "=2.0.1"'
}

@test "sync_versions: updates inline dep version in member Cargo.toml" {
  write_engine_workspace_metadata
  mkdir -p "$TEST_TMPDIR/parser"
  cat > "$TEST_TMPDIR/parser/Cargo.toml" <<'TOML'
[package]
name = "parser"

[dependencies]
ast = { path = "../ast", version = "=0.0.0" }
errors = { path = "../errors", version = "=0.0.0" }
TOML

  cargo__workspace_sync_versions "0.1.0"
  run grep 'version' "$TEST_TMPDIR/parser/Cargo.toml"
  assert_output --partial '= "=0.1.0"'
  refute_output --partial '= "=0.0.0"'
}

@test "validate: passes when versions match" {
  write_blizz_workspace_metadata
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace.dependencies]
blizz-derive = { path = "blizz-derive", version = "=2.0.1" }
TOML

  run cargo__workspace_validate_versions "2.0.1"
  assert_success
}

@test "validate: fails when version is stale" {
  write_blizz_workspace_metadata
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace.dependencies]
blizz-derive = { path = "blizz-derive", version = "=1.0.0" }
TOML

  run cargo__workspace_validate_versions "2.0.1"
  assert_failure
}

@test "validate: fails when version is missing" {
  write_blizz_workspace_metadata
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace.dependencies]
blizz-derive = { path = "blizz-derive" }
TOML

  run cargo__workspace_validate_versions "2.0.1"
  assert_failure
}

@test "validate: passes with dep.workspace = true indirection" {
  write_blizz_workspace_metadata

  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = [".", "blizz-derive"]

[workspace.dependencies]
blizz-derive = { path = "blizz-derive", version = "=2.0.1" }

[package]
name = "blizz"
version.workspace = true

[dependencies]
blizz-derive.workspace = true
TOML

  run cargo__workspace_validate_versions "2.0.1"
  assert_success
}

@test "validate: fails with stale version via workspace indirection" {
  write_blizz_workspace_metadata

  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = [".", "blizz-derive"]

[workspace.dependencies]
blizz-derive = { path = "blizz-derive", version = "=1.0.0" }

[package]
name = "blizz"
version.workspace = true

[dependencies]
blizz-derive.workspace = true
TOML

  run cargo__workspace_validate_versions "2.0.1"
  assert_failure
  assert_output --partial "stale version spec"
}

@test "publishable_count: counts both members in workspace" {
  write_blizz_workspace_metadata

  run cargo__workspace_get_publishable_count
  assert_success
  assert_output "2"
}

@test "publishable_count: excludes publish=false members" {
  write_with_unpublishable_metadata

  run cargo__workspace_get_publishable_count
  assert_success
  assert_output "1"
}

@test "publishable_count: single crate returns 1" {
  write_single_crate_metadata

  run cargo__workspace_get_publishable_count
  assert_success
  assert_output "1"
}

@test "publishable_count: handles publish=null (default)" {
  mock_metadata <<EOF
{
  "workspace_root": "$TEST_TMPDIR",
  "workspace_members": ["path+file://$TEST_TMPDIR#1.0.0"],
  "packages": [
    {
      "name": "mylib",
      "id": "path+file://$TEST_TMPDIR#1.0.0",
      "version": "1.0.0",
      "publish": null,
      "manifest_path": "$TEST_TMPDIR/Cargo.toml"
    }
  ]
}
EOF

  run cargo__workspace_get_publishable_count
  assert_success
  assert_output "1"
}

@test "workspace_root: returns workspace_root from metadata" {
  write_insights_metadata

  run cargo__workspace_root
  assert_success
  assert_output "$TEST_TMPDIR"
}

@test "workspace_root: workspace with multiple crates" {
  write_multi_crate_workspace_metadata

  run cargo__workspace_root
  assert_success
  assert_output "$TEST_TMPDIR"
}

@test "workspace_toml: appends Cargo.toml to workspace root" {
  write_insights_metadata

  run cargo__workspace_toml
  assert_success
  assert_output "$TEST_TMPDIR/Cargo.toml"
}

@test "resolve_manifest_path: empty argument searches PROJ" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'EOF'
[workspace]
members = []
resolver = "2"
EOF

  run __cargo__resolve_manifest_path ""
  assert_success
  assert_output "$TEST_TMPDIR/Cargo.toml"
}

@test "resolve_manifest_path: relative path is resolved against PROJ" {
  mkdir -p "$TEST_TMPDIR/engine"
  cat > "$TEST_TMPDIR/engine/Cargo.toml" <<'EOF'
[workspace]
members = []
resolver = "2"
EOF

  run __cargo__resolve_manifest_path "engine/Cargo.toml"
  assert_success
  assert_output "$TEST_TMPDIR/engine/Cargo.toml"
}

: <<'DOC'
A workspace manifest, and a PATH the test owns that holds every command the
host offers except cargo, so the metadata helpers take the "cargo not found"
branch rather than calling a real toolchain. Hiding one name rather than
listing the survivors is what makes the absence unconditional: a distro that
ships cargo in /usr/bin cannot put it back, and the helpers, bats and the
assertions keep every other tool they call.
DOC
given_manifest_without_cargo() {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'EOF'
[workspace]
members = []
resolver = "2"
EOF
  PATH="$(path_without cargo)"
}

@test "cargo__workspace_root: fails clearly when cargo is unavailable" {
  given_manifest_without_cargo

  run cargo__workspace_root "$TEST_TMPDIR/Cargo.toml"
  assert_failure
  refute_output "/Cargo.toml"
  assert_output --partial "cargo"
}

@test "cargo__workspace_toml: fails instead of inventing /Cargo.toml when cargo is unavailable" {
  given_manifest_without_cargo

  run cargo__workspace_toml "$TEST_TMPDIR/Cargo.toml"
  assert_failure
  refute_output "/Cargo.toml"
  assert_output --partial "cargo"
}

@test "cargo__workspace_sync_manifests: fails instead of inventing /Cargo.toml when cargo is unavailable" {
  given_manifest_without_cargo

  run cargo__workspace_sync_manifests "$TEST_TMPDIR/Cargo.toml"
  assert_failure
  refute_output "/Cargo.toml"
  assert_output --partial "cargo"
}

@test "find_crate: finds crate by name in single-crate project" {
  write_insights_metadata

  run cargo__find_crate "insights"
  assert_success
  assert_output "$TEST_TMPDIR"
}

@test "find_crate: finds crate by name in workspace" {
  write_multi_crate_workspace_metadata
  mkdir -p "$TEST_TMPDIR/crates/cli"

  run cargo__find_crate "cli"
  assert_success
  assert_output "$TEST_TMPDIR/crates/cli"
}

@test "find_crate: returns error for unknown crate" {
  write_multi_crate_workspace_metadata

  run cargo__find_crate "nonexistent"
  assert_failure
  assert_output --partial "not found"
}

@test "get_crate_version: returns version for named crate" {
  write_multi_crate_workspace_metadata

  run cargo__get_crate_version "utils"
  assert_success
  assert_output "1.5.0"
}

@test "get_crate_version: returns first package version when no name given" {
  write_multi_crate_workspace_metadata

  run cargo__get_crate_version
  assert_success
  assert_output "2.0.0"
}

@test "get_crate_version: returns error for unknown crate" {
  write_multi_crate_workspace_metadata

  run cargo__get_crate_version "nonexistent"
  assert_failure
  assert_output --partial "not found"
}

@test "set_crate_version: updates version in crate Cargo.toml" {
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

  run cargo__set_crate_version "myapp" "2.0.0"
  assert_success
  assert_output --partial "Updated"

  run grep 'version = "2.0.0"' "$TEST_TMPDIR/crates/myapp/Cargo.toml"
  assert_success
}

@test "set_crate_version: no-op when version matches" {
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

  run cargo__set_crate_version "myapp" "1.0.0"
  assert_success
  assert_output --partial "already at"
}

@test "set_crate_version: detects workspace version and updates root" {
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

  run cargo__set_crate_version "myapp" "4.0.0"
  assert_success
  assert_output --partial "Updated"

  run grep 'version = "4.0.0"' "$TEST_TMPDIR/Cargo.toml"
  assert_success
}

@test "set_crate_version: workspace delegation syncs dep pins" {
  write_blizz_workspace_metadata
  mkdir -p "$TEST_TMPDIR/blizz-derive"

  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = [".", "blizz-derive"]

[workspace.package]
version = "2.0.1"

[workspace.dependencies]
blizz-derive = { path = "blizz-derive", version = "=2.0.1" }

[package]
name = "blizz"
version.workspace = true

[dependencies]
blizz-derive.workspace = true
TOML

  cat > "$TEST_TMPDIR/blizz-derive/Cargo.toml" <<'TOML'
[package]
name = "blizz-derive"
version.workspace = true
TOML

  function cargo() { true; }
  export -f cargo

  run cargo__set_crate_version "blizz" "3.0.0"
  assert_success

  run grep 'version = "3.0.0"' "$TEST_TMPDIR/Cargo.toml"
  assert_success
  run grep 'version = "=3.0.0"' "$TEST_TMPDIR/Cargo.toml"
  assert_success
}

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

  run cargo__set_workspace_version "2.0.0"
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

  run cargo__set_workspace_version "1.0.0"
  assert_success
  assert_output --partial "already at"
}

@test "uses_workspace_version: true for version.workspace = true" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name = "foo"
version.workspace = true
TOML

  run __cargo__uses_workspace_version "$TEST_TMPDIR/Cargo.toml"
  assert_success
}

@test "uses_workspace_version: false for direct version" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name = "foo"
version = "1.0.0"
TOML

  run __cargo__uses_workspace_version "$TEST_TMPDIR/Cargo.toml"
  assert_failure
}

@test "read_workspace_package_version: reads from workspace.package section" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = ["crates/*"]

[workspace.package]
version = "5.6.7"
edition = "2024"
TOML

  run __cargo__read_workspace_package_version "$TEST_TMPDIR/Cargo.toml"
  assert_success
  assert_output "5.6.7"
}

@test "read_workspace_package_version: returns 0.0.0 when section missing" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = ["crates/*"]
TOML

  run __cargo__read_workspace_package_version "$TEST_TMPDIR/Cargo.toml"
  assert_success
  assert_output "0.0.0"
}

setup_dual_publish() {
  __cargo__workspace_publish__CARGO_PUBLISH_CONFIDENCE_GATE="beta"
  __cargo__workspace_publish__CARGO_PUBLISH_INTERNAL_REGISTRY="internal"
  __cargo__CARGO_PUBLISH_REGISTRY=""
  __cargo__CARGO_PUBLISH_NO_VERIFY=""
  __cargo__workspace_publish__CARGO_PUBLISH_DRY_RUN=""
  __cargo__CARGO_PUBLISH_MANIFEST=""
  unset CARGO_REGISTRIES_INTERNAL_TOKEN CARGO_REGISTRY_TOKEN 2>/dev/null || true

  function cargo__workspace_root() { echo "$TEST_TMPDIR/workspace"; }
  function tar() { echo "TAR_CALLED"; }
  function cargo__workspace_inject_dep_registry() { echo "INJECT:registry=$1,manifest=$2"; }
  function __cargo__run_workspace_publish() {
    echo "PUBLISH:REGISTRY=${__cargo__CARGO_PUBLISH_REGISTRY},NO_VERIFY=${__cargo__CARGO_PUBLISH_NO_VERIFY},MANIFEST=${__cargo__CARGO_PUBLISH_MANIFEST}"
  }
}

@test "dual_publish: fails when neither token is set" {
  setup_dual_publish

  run __cargo__dual_publish "1.0.0-beta.1"
  assert_failure
  assert_output --partial "cannot publish"
  assert_output --partial "CARGO_REGISTRIES_INTERNAL_TOKEN"
  assert_output --partial "CARGO_REGISTRY_TOKEN"
  refute_output --partial "PUBLISH:"
}

@test "dual_publish: reaches crates.io with only CARGO_REGISTRY_TOKEN" {
  setup_dual_publish
  export CARGO_REGISTRY_TOKEN="fake-crates-token"

  run __cargo__dual_publish "1.0.0-beta.1"
  assert_success
  assert_output --partial "CARGO_REGISTRIES_INTERNAL_TOKEN is not set"
  refute_output --partial "TAR_CALLED"
  refute_output --partial "PUBLISH:REGISTRY=internal"
  assert_output --partial "PUBLISH:REGISTRY=crates-io,NO_VERIFY=,MANIFEST="

  unset CARGO_REGISTRY_TOKEN
}

@test "dual_publish: only CARGO_REGISTRY_TOKEN and a version below the gate publishes nothing" {
  setup_dual_publish
  export CARGO_REGISTRY_TOKEN="fake-crates-token"

  run __cargo__dual_publish "1.0.0-dev.5"
  assert_success
  assert_output --partial "not publishing to crates.io"
  refute_output --partial "PUBLISH:"

  unset CARGO_REGISTRY_TOKEN
}

@test "dual_publish: internal token alone skips crates.io with a warning" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"

  run __cargo__dual_publish "1.0.0"
  assert_success
  assert_output --partial "PUBLISH:REGISTRY=internal,NO_VERIFY=--no-verify,MANIFEST="
  assert_output --partial "CARGO_REGISTRY_TOKEN is not set"
  refute_output --partial "crates-io"

  unset CARGO_REGISTRIES_INTERNAL_TOKEN
}

@test "dual_publish: phase 1 creates sandbox and injects registry" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"

  run __cargo__dual_publish "1.0.0-dev.5"
  assert_success
  assert_output --partial "TAR_CALLED"
  assert_output --partial "INJECT:registry=internal,manifest="
  assert_output --partial "PUBLISH:REGISTRY=internal,NO_VERIFY=--no-verify,MANIFEST="

  unset CARGO_REGISTRIES_INTERNAL_TOKEN
}

@test "dual_publish: phase 1 publishes from temp manifest" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"

  run __cargo__dual_publish "1.0.0-dev.5"
  assert_success
  assert_output --partial "MANIFEST=/tmp/"

  unset CARGO_REGISTRIES_INTERNAL_TOKEN
}

@test "dual_publish: phase 2 skipped when below gate" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"

  run __cargo__dual_publish "1.0.0-dev.5"
  assert_success
  refute_output --partial "also publishing to crates.io"

  unset CARGO_REGISTRIES_INTERNAL_TOKEN
}

@test "dual_publish: alpha below beta gate skips phase 2" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"

  run __cargo__dual_publish "1.0.0-alpha.2"
  assert_success
  assert_output --partial "PUBLISH:REGISTRY=internal,NO_VERIFY=--no-verify,MANIFEST="
  refute_output --partial "crates-io"

  unset CARGO_REGISTRIES_INTERNAL_TOKEN
}

@test "dual_publish: phase 2 fires when version meets gate" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"
  export CARGO_REGISTRY_TOKEN="fake-crates-token"

  run __cargo__dual_publish "1.0.0-beta.1"
  assert_success
  assert_output --partial "PUBLISH:REGISTRY=internal,NO_VERIFY=--no-verify,MANIFEST="
  assert_output --partial "also publishing to crates.io"
  assert_output --partial "PUBLISH:REGISTRY=crates-io,NO_VERIFY=,MANIFEST="

  unset CARGO_REGISTRIES_INTERNAL_TOKEN CARGO_REGISTRY_TOKEN
}

@test "dual_publish: phase 2 restores original manifest" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"
  export CARGO_REGISTRY_TOKEN="fake-crates-token"

  run __cargo__dual_publish "1.0.0-beta.1"
  assert_success

  local last_publish
  last_publish="$(echo "$output" | grep "^PUBLISH:" | tail -1)"
  [[ "$last_publish" != *"/tmp/"* ]]

  unset CARGO_REGISTRIES_INTERNAL_TOKEN CARGO_REGISTRY_TOKEN
}

@test "dual_publish: stable version fires both phases" {
  setup_dual_publish
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"
  export CARGO_REGISTRY_TOKEN="fake-crates-token"

  run __cargo__dual_publish "1.0.0"
  assert_success
  assert_output --partial "PUBLISH:REGISTRY=internal,NO_VERIFY=--no-verify,MANIFEST="
  assert_output --partial "PUBLISH:REGISTRY=crates-io,NO_VERIFY=,MANIFEST="

  unset CARGO_REGISTRIES_INTERNAL_TOKEN CARGO_REGISTRY_TOKEN
}

@test "dual_publish: respects custom internal registry name" {
  setup_dual_publish
  __cargo__workspace_publish__CARGO_PUBLISH_INTERNAL_REGISTRY="forgejo"
  export CARGO_REGISTRIES_FORGEJO_TOKEN="fake-token"

  run __cargo__dual_publish "1.0.0-dev.1"
  assert_success
  assert_output --partial "INJECT:registry=forgejo"
  assert_output --partial "PUBLISH:REGISTRY=forgejo,NO_VERIFY=--no-verify,MANIFEST="

  unset CARGO_REGISTRIES_FORGEJO_TOKEN
}

@test "dual_publish: custom registry name checks correct token var" {
  setup_dual_publish
  __cargo__workspace_publish__CARGO_PUBLISH_INTERNAL_REGISTRY="forgejo"
  unset CARGO_REGISTRIES_FORGEJO_TOKEN 2>/dev/null || true

  run __cargo__dual_publish "1.0.0-dev.1"
  assert_failure
  assert_output --partial "CARGO_REGISTRIES_FORGEJO_TOKEN"

  # wrong token var should not satisfy it
  export CARGO_REGISTRIES_INTERNAL_TOKEN="fake-token"
  run __cargo__dual_publish "1.0.0-dev.1"
  assert_failure
  assert_output --partial "cannot publish"
  unset CARGO_REGISTRIES_INTERNAL_TOKEN
}

# The job's own directories under the workspace, as a CI job lays them out:
# the cargo and rustup homes and the ops cache, each under the root.
given_job_homes_under_root() {
  export CARGO_HOME="$TEST_TMPDIR/.cargo"
  export RUSTUP_HOME="$TEST_TMPDIR/.rustup"
  export PROJ="$TEST_TMPDIR"
}

@test "job_homes_under: prints the cargo home, the rustup home and the ops cache when they sit under the root" {
  given_job_homes_under_root

  run __cargo__job_homes_under "$TEST_TMPDIR"
  assert_success
  assert_output "$(printf '.cargo\n.rustup\n.ops/cache')"
}

@test "job_homes_under: prints nothing for homes outside the root" {
  export CARGO_HOME="$BATS_TEST_TMPDIR/elsewhere/.cargo"
  export RUSTUP_HOME="$BATS_TEST_TMPDIR/elsewhere/.rustup"
  export PROJ="$BATS_TEST_TMPDIR/elsewhere"

  run __cargo__job_homes_under "$TEST_TMPDIR"
  assert_success
  assert_output ""
}

@test "exclude_job_homes: writes each home once to the repository's exclude file" {
  given_job_homes_under_root
  git init -q "$TEST_TMPDIR"

  run __cargo__exclude_job_homes "$TEST_TMPDIR"
  assert_success
  run __cargo__exclude_job_homes "$TEST_TMPDIR"
  assert_success

  run grep -v '^#' "$TEST_TMPDIR/.git/info/exclude"
  assert_output "$(printf '/.cargo/\n/.rustup/\n/.ops/cache/')"
}

@test "exclude_job_homes: keeps what the exclude file already held" {
  given_job_homes_under_root
  git init -q "$TEST_TMPDIR"
  printf '/scratch/\n' > "$TEST_TMPDIR/.git/info/exclude"

  run __cargo__exclude_job_homes "$TEST_TMPDIR"
  assert_success

  run cat "$TEST_TMPDIR/.git/info/exclude"
  assert_output "$(printf '/scratch/\n/.cargo/\n/.rustup/\n/.ops/cache/')"
}

@test "exclude_job_homes: leaves a root outside any repository alone" {
  given_job_homes_under_root

  run __cargo__exclude_job_homes "$TEST_TMPDIR"
  assert_success
  assert_output ""
  [ ! -e "$TEST_TMPDIR/.git" ]
}

@test "copy_tree_without_job_homes: the sandbox copy leaves the job's homes, the build output and the repository behind" {
  given_job_homes_under_root
  mkdir -p "$TEST_TMPDIR/src" "$TEST_TMPDIR/.cargo/registry" "$TEST_TMPDIR/.rustup/toolchains" "$TEST_TMPDIR/.ops/cache" "$TEST_TMPDIR/target/release" "$TEST_TMPDIR/.git"
  echo 'fn main() {}' > "$TEST_TMPDIR/src/main.rs"
  echo x > "$TEST_TMPDIR/.cargo/registry/f"
  echo x > "$TEST_TMPDIR/.rustup/toolchains/f"
  echo x > "$TEST_TMPDIR/.ops/cache/env.sh"
  echo x > "$TEST_TMPDIR/target/release/bin"
  echo x > "$TEST_TMPDIR/.git/HEAD"
  mkdir -p "$BATS_TEST_TMPDIR/sandbox"

  run __cargo__copy_tree_without_job_homes "$TEST_TMPDIR" "$BATS_TEST_TMPDIR/sandbox"
  assert_success

  run find "$BATS_TEST_TMPDIR/sandbox" -type f
  assert_output "$BATS_TEST_TMPDIR/sandbox/src/main.rs"
}

@test "publish_to_internal: copies the tree through the job-home exclusion" {
  setup_dual_publish
  mkdir -p "$TEST_TMPDIR/workspace"
  function __cargo__copy_tree_without_job_homes() { echo "COPY:root=$1"; }

  run __cargo__publish_to_internal "1.0.0-dev.5"
  assert_success
  assert_output --partial "COPY:root=$TEST_TMPDIR/workspace"
}

@test "tar_argv_without_job_homes: names the root, the standing excludes, each job home and the archive" {
  given_job_homes_under_root

  run __cargo__tar_argv_without_job_homes "$TEST_TMPDIR"
  assert_success
  @arr at1 -C "$TEST_TMPDIR" --exclude=target --exclude=.git --exclude=./.cargo --exclude=./.rustup --exclude=./.ops/cache -cf - .
  assert_output "$at1"
}
