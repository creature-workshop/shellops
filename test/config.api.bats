#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  FIXTURES="$SHELLOPS_DIR/lib/config"

  import "$SHELLOPS_DIR/lib/config/api.sh"
}

teardown() {
  rm -rf "$TEST_PROJ"
}

write_tools_yaml() {
  mkdir -p "$TEST_PROJ/.ops/config"
  cp "$FIXTURES/tools.fixture.yaml" "$TEST_PROJ/.ops/config/tools.yaml"
}

write_legacy_lock() {
  printf '{"system":{"jq":{"version":"1.7.1"}}}\n' > "$TEST_PROJ/ops.lock"
}

write_legacy_manifest() {
  printf '{"name":"tool","ecosystems":{"cargo":{}}}\n' > "$TEST_PROJ/manifest.json"
}

@test "config__path: prints the declaration's path under PROJ" {
  run config__path tools
  assert_success
  assert_output "$TEST_PROJ/.ops/config/tools.yaml"
}

@test "config__path: takes a root in place of PROJ" {
  run config__path lint /elsewhere
  assert_success
  assert_output "/elsewhere/.ops/config/lint.yaml"
}

@test "config__present: false when neither the file nor the root file it replaces exists" {
  run config__present tools
  assert_success
  assert_output "false"
}

@test "config__present: true when the file exists under .ops/config" {
  write_tools_yaml
  run config__present tools
  assert_success
  assert_output "true"
}

@test "config__present: true when only the root file it replaces exists" {
  write_legacy_lock
  run config__present tools
  assert_success
  assert_output "true"
}

@test "config__load: reads the YAML file as the struct its JSON twin holds" {
  write_tools_yaml
  run config__load tools
  assert_success
  [ "$(printf '%s' "$output" | jq -S .)" = "$(jq -S . "$FIXTURES/tools.fixture.json")" ]
}

@test "config__load: reads the root file it replaces when the YAML file is absent" {
  write_legacy_lock
  run config__load tools
  assert_success
  [ "$(printf '%s' "$output" | jq -r .system.jq.version)" = "1.7.1" ]
}

@test "config__load: prefers the YAML file when both exist" {
  write_tools_yaml
  write_legacy_lock
  run config__load tools
  assert_success
  [ "$(printf '%s' "$output" | jq -r .system.jq.version)" = "1.6" ]
}

@test "config__load: the ecosystems declaration falls back to the ecosystems member of manifest.json" {
  write_legacy_manifest
  run config__load ecosystems
  assert_success
  [ "$(printf '%s' "$output" | jq -c .)" = '{"cargo":{}}' ]
}

@test "config__load: the manifest declaration falls back to manifest.json whole" {
  write_legacy_manifest
  run config__load manifest
  assert_success
  [ "$(printf '%s' "$output" | jq -r .name)" = "tool" ]
}

@test "config__load: fails naming both files when neither exists" {
  run config__load tools
  assert_failure
  assert_output --partial "$TEST_PROJ/.ops/config/tools.yaml"
  assert_output --partial "$TEST_PROJ/ops.lock"
}

@test "config__load: a declaration with no root file to fall back to fails naming its file" {
  run config__load imports
  assert_failure
  assert_output --partial "$TEST_PROJ/.ops/config/imports.yaml"
}

@test "config__load: takes a root in place of PROJ" {
  OTHER="$(mktemp -d)"
  mkdir -p "$OTHER/.ops/config"
  cp "$FIXTURES/tools.fixture.yaml" "$OTHER/.ops/config/tools.yaml"
  run config__load tools "$OTHER"
  rm -rf "$OTHER"
  assert_success
  [ "$(printf '%s' "$output" | jq -r .system.jq.version)" = "1.6" ]
}
