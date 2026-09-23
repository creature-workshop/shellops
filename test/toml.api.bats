#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/toml/api.sh"
  source "$SHELLOPS_DIR/lib/cargo/api.sh"

  TEST_TMPDIR="$(mktemp -d)"
}

teardown() {
  rm -rf "$TEST_TMPDIR"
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

write_dotted_cargo_toml() {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = [
  "ast",
  "cli",
  "errors",
]
resolver = "2"
package.version = "0.2.0-dev.21"
package.edition = "2024"

[workspace.dependencies]
anyhow = "1.0.102"
TOML
}

write_inline_deps_toml() {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name = "parser"
version = "0.1.0"

[dependencies]
ast = { path = "../ast", version = "=0.0.0" }
errors = { path = "../errors", version = "=0.0.0" }
serde = "1.0"
TOML
}

@test "toml__get: reads string value from section" {
  write_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_success
  assert_output "2.0.1"
}

@test "toml__get: reads non-quoted value" {
  write_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "edition"
  assert_success
  assert_output "2024"
}

@test "toml__get: returns empty for missing key" {
  write_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "nonexistent"
  assert_success
  assert_output ""
}

@test "toml__get: returns empty for missing section" {
  write_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "nonexistent" "version"
  assert_success
  assert_output ""
}

@test "toml__get: reads from correct section when key exists in multiple" {
  write_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "package" "name"
  assert_success
  assert_output "blizz"
}

@test "toml__has_key: returns 0 for existing key" {
  write_cargo_toml

  run toml__has_key "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_success
}

@test "toml__has_key: returns 1 for missing key" {
  write_cargo_toml

  run toml__has_key "$TEST_TMPDIR/Cargo.toml" "workspace.package" "nonexistent"
  assert_failure
}

@test "toml__has_key: returns 1 for missing section" {
  write_cargo_toml

  run toml__has_key "$TEST_TMPDIR/Cargo.toml" "nonexistent" "version"
  assert_failure
}

@test "toml__set: updates existing key" {
  write_cargo_toml

  toml__set "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version" '"3.0.0"'
  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_output "3.0.0"
}

@test "toml__set: appends new key to existing section" {
  write_cargo_toml

  toml__set "$TEST_TMPDIR/Cargo.toml" "workspace.package" "license" '"MIT"'
  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "license"
  assert_output "MIT"
}

@test "toml__set: creates section if missing" {
  write_cargo_toml

  toml__set "$TEST_TMPDIR/Cargo.toml" "new-section" "key" '"value"'
  run toml__get "$TEST_TMPDIR/Cargo.toml" "new-section" "key"
  assert_output "value"
}

@test "toml__replace: replaces old value with new in correct section" {
  write_cargo_toml

  toml__replace "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version" "2.0.1" "3.0.0"
  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_output "3.0.0"
}

@test "toml__replace: does not affect other sections" {
  write_inline_deps_toml

  toml__replace "$TEST_TMPDIR/Cargo.toml" "package" "version" "0.1.0" "0.2.0"
  # Dep versions should be unchanged
  run grep "ast" "$TEST_TMPDIR/Cargo.toml"
  assert_output --partial '= "=0.0.0"'
}

@test "toml__get: reads dotted-key under parent section" {
  write_dotted_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_success
  assert_output "0.2.0-dev.21"
}

@test "toml__get: reads dotted-key edition under parent section" {
  write_dotted_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "edition"
  assert_success
  assert_output "2024"
}

@test "toml__has_key: finds dotted-key under parent section" {
  write_dotted_cargo_toml

  run toml__has_key "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_success
}

@test "toml__has_key: returns 1 for missing dotted-key" {
  write_dotted_cargo_toml

  run toml__has_key "$TEST_TMPDIR/Cargo.toml" "workspace.package" "license"
  assert_failure
}

@test "toml__replace: replaces dotted-key value under parent section" {
  write_dotted_cargo_toml

  toml__replace "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version" "0.2.0-dev.21" "0.2.0-dev.22"
  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_output "0.2.0-dev.22"
}

@test "toml__replace: dotted-key does not affect other keys in same section" {
  write_dotted_cargo_toml

  toml__replace "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version" "0.2.0-dev.21" "0.2.0-dev.22"
  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "edition"
  assert_output "2024"
}

@test "toml__set: updates existing dotted-key value" {
  write_dotted_cargo_toml

  toml__set "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version" '"1.0.0"'
  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_output "1.0.0"
}

@test "toml__get: prefers explicit section header over dotted-key" {
  write_cargo_toml

  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace.package" "version"
  assert_success
  assert_output "2.0.1"
}

@test "toml__inline_set: replaces existing field value" {
  run toml__inline_set 'foo = { path = "bar", version = "=1.0.0" }' "version" '"=2.0.0"'
  assert_success
  assert_output 'foo = { path = "bar", version = "=2.0.0" }'
}

@test "toml__inline_set: inserts field when missing" {
  run toml__inline_set 'foo = { path = "bar" }' "version" '"=2.0.0"'
  assert_success
  assert_output 'foo = { path = "bar", version = "=2.0.0" }'
}

@test "toml__inline_remove: removes trailing field" {
  run toml__inline_remove 'foo = { path = "bar", registry = "internal" }' "registry"
  assert_success
  assert_output 'foo = { path = "bar" }'
}

@test "toml__inline_remove: removes middle field" {
  run toml__inline_remove 'foo = { path = "bar", registry = "internal", version = "=1.0.0" }' "registry"
  assert_success
  assert_output 'foo = { path = "bar", version = "=1.0.0" }'
}

@test "toml__inline_remove: no-op when field absent" {
  run toml__inline_remove 'foo = { path = "bar", version = "=1.0.0" }' "registry"
  assert_success
  assert_output 'foo = { path = "bar", version = "=1.0.0" }'
}

@test "toml__inline_remove: removes only field besides path" {
  run toml__inline_remove 'foo = { path = "bar", registry = "internal" }' "registry"
  assert_success
  assert_output 'foo = { path = "bar" }'
}

@test "toml__get: reads value with no spaces around equals" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name="blizz"
TOML

  run toml__get "$TEST_TMPDIR/Cargo.toml" "package" "name"
  assert_success
  assert_output "blizz"
}

@test "toml__get: reads value with extra spaces around equals" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
edition  =  "2024"
TOML

  run toml__get "$TEST_TMPDIR/Cargo.toml" "package" "edition"
  assert_success
  assert_output "2024"
}

@test "toml__get: reads value separated by a tab" {
  printf '[package]\nname\t=\t"blizz"\n' > "$TEST_TMPDIR/Cargo.toml"

  run toml__get "$TEST_TMPDIR/Cargo.toml" "package" "name"
  assert_success
  assert_output "blizz"
}

@test "toml__get and toml__has_key agree on a no-space key" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[package]
name="blizz"
TOML

  run toml__has_key "$TEST_TMPDIR/Cargo.toml" "package" "name"
  assert_success
  run toml__get "$TEST_TMPDIR/Cargo.toml" "package" "name"
  assert_output "blizz"
}

@test "toml__get: preserves an equals sign inside a quoted value" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[dependencies]
foo = "=1.2.3"
TOML

  run toml__get "$TEST_TMPDIR/Cargo.toml" "dependencies" "foo"
  assert_success
  assert_output "=1.2.3"
}

@test "toml__get: returns an inline array value verbatim" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace]
members = [".", "blizz-derive"]
TOML

  run toml__get "$TEST_TMPDIR/Cargo.toml" "workspace" "members"
  assert_success
  assert_output '[".", "blizz-derive"]'
}

@test "toml__inline_set: inserts field when name only appears inside a value" {
  run toml__inline_set 'foo = { path = "myversion" }' "version" '"=2.0.0"'
  assert_success
  assert_output 'foo = { path = "myversion", version = "=2.0.0" }'
}

@test "toml__inline_set: inserts into an empty inline table without a leading comma" {
  run toml__inline_set 'foo = {}' "version" '"=2.0.0"'
  assert_success
  assert_output 'foo = { version = "=2.0.0" }'
}

@test "toml__inline_set: replaces the real field, not a substring-named field" {
  run toml__inline_set 'foo = { subversion = "1", version = "=1.0.0" }' "version" '"=2.0.0"'
  assert_success
  assert_output 'foo = { subversion = "1", version = "=2.0.0" }'
}

@test "toml__inline_remove: no-op when name only appears inside a value" {
  run toml__inline_remove 'foo = { path = "registry-thing" }' "registry"
  assert_success
  assert_output 'foo = { path = "registry-thing" }'
}

@test "toml__inline_remove: does not strip a substring-named field" {
  run toml__inline_remove 'foo = { path = "x", subversion = "1" }' "version"
  assert_success
  assert_output 'foo = { path = "x", subversion = "1" }'
}

@test "cargo__set_dep_version: updates existing version" {
  write_inline_deps_toml

  cargo__set_dep_version "$TEST_TMPDIR/Cargo.toml" "ast" "0.2.0"
  run grep "ast" "$TEST_TMPDIR/Cargo.toml"
  assert_output --partial 'version = "=0.2.0"'
}

@test "cargo__set_dep_version: inserts version when missing" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[dependencies]
ast = { path = "../ast" }
TOML

  cargo__set_dep_version "$TEST_TMPDIR/Cargo.toml" "ast" "1.0.0"
  run grep "ast" "$TEST_TMPDIR/Cargo.toml"
  assert_output --partial 'version = "=1.0.0"'
}

@test "cargo__set_dep_version: does not touch non-path deps" {
  write_inline_deps_toml

  cargo__set_dep_version "$TEST_TMPDIR/Cargo.toml" "serde" "2.0.0"
  run grep "serde" "$TEST_TMPDIR/Cargo.toml"
  assert_output 'serde = "1.0"'
}

@test "cargo__set_workspace_dep_version: updates in workspace.dependencies" {
  write_cargo_toml

  cargo__set_workspace_dep_version "$TEST_TMPDIR/Cargo.toml" "blizz-derive" "3.0.0"
  run grep "blizz-derive" "$TEST_TMPDIR/Cargo.toml"
  assert_output --partial 'version = "=3.0.0"'
}

@test "cargo__set_workspace_dep_version: does not touch deps in other sections" {
  cat > "$TEST_TMPDIR/Cargo.toml" <<'TOML'
[workspace.dependencies]
core = { path = "core", version = "=1.0.0" }

[dependencies]
core = { path = "../core", version = "=1.0.0" }
TOML

  cargo__set_workspace_dep_version "$TEST_TMPDIR/Cargo.toml" "core" "2.0.0"

  # workspace.dependencies should be updated
  local ws_line
  ws_line="$(sed -n '/\[workspace.dependencies\]/,/^\[/p' "$TEST_TMPDIR/Cargo.toml" | grep "core")"
  [[ "$ws_line" == *'version = "=2.0.0"'* ]]

  # [dependencies] should be unchanged
  local dep_line
  dep_line="$(sed -n '/^\[dependencies\]/,/^\[/p' "$TEST_TMPDIR/Cargo.toml" | grep "core")"
  [[ "$dep_line" == *'version = "=1.0.0"'* ]]
}
