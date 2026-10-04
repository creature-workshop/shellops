#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  FIXTURES="$SHELLOPS_DIR/lib/self"

  import "$SHELLOPS_DIR/lib/self/config.sh"
}

teardown() {
  rm -rf "$TEST_PROJ"
}

write_tools_yaml() {
  mkdir -p "$TEST_PROJ/.ops/config"
  cp "$FIXTURES/config.fixture.yaml" "$TEST_PROJ/.ops/config/tools.yaml"
}

write_legacy_lock() {
  printf '{"system":{"jq":{"version":"1.7.1"}}}\n' > "$TEST_PROJ/ops.lock"
}

write_legacy_manifest() {
  printf '{"name":"tool","ecosystems":{"cargo":{}}}\n' > "$TEST_PROJ/manifest.json"
}

@test "self__config__path: prints the declaration's path under PROJ" {
  run self__config__path tools
  assert_success
  assert_output "$TEST_PROJ/.ops/config/tools.yaml"
}

@test "self__config__path: takes a root in place of PROJ" {
  run self__config__path lint /elsewhere
  assert_success
  assert_output "/elsewhere/.ops/config/lint.yaml"
}

@test "self__config__present: false when neither the file nor the root file it replaces exists" {
  run self__config__present tools
  assert_success
  assert_output "false"
}

@test "self__config__present: true when the file exists under .ops/config" {
  write_tools_yaml
  run self__config__present tools
  assert_success
  assert_output "true"
}

@test "self__config__present: true when only the root file it replaces exists" {
  write_legacy_lock
  run self__config__present tools
  assert_success
  assert_output "true"
}

@test "self__config__load: reads the YAML file as the struct its JSON twin holds" {
  write_tools_yaml
  run self__config__load tools
  assert_success
  [ "$(printf '%s' "$output" | jq -S .)" = "$(jq -S . "$FIXTURES/config.fixture.json")" ]
}

@test "self__config__load: reads the root file it replaces when the YAML file is absent" {
  write_legacy_lock
  run self__config__load tools
  assert_success
  [ "$(printf '%s' "$output" | jq -r .system.jq.version)" = "1.7.1" ]
}

@test "self__config__load: prefers the YAML file when both exist" {
  write_tools_yaml
  write_legacy_lock
  run self__config__load tools
  assert_success
  [ "$(printf '%s' "$output" | jq -r .system.jq.version)" = "1.6" ]
}

@test "self__config__load: the ecosystems declaration falls back to the ecosystems member of manifest.json" {
  write_legacy_manifest
  run self__config__load ecosystems
  assert_success
  [ "$(printf '%s' "$output" | jq -c .)" = '{"cargo":{}}' ]
}

@test "self__config__load: the manifest declaration falls back to manifest.json whole" {
  write_legacy_manifest
  run self__config__load manifest
  assert_success
  [ "$(printf '%s' "$output" | jq -r .name)" = "tool" ]
}

@test "self__config__load: fails naming both files when neither exists" {
  run self__config__load tools
  assert_failure
  assert_output --partial "$TEST_PROJ/.ops/config/tools.yaml"
  assert_output --partial "$TEST_PROJ/ops.lock"
}

@test "self__config__load: a declaration with no root file to fall back to fails naming its file" {
  run self__config__load imports
  assert_failure
  assert_output --partial "$TEST_PROJ/.ops/config/imports.yaml"
}

@test "self__config__load: takes a root in place of PROJ" {
  OTHER="$(mktemp -d)"
  mkdir -p "$OTHER/.ops/config"
  cp "$FIXTURES/config.fixture.yaml" "$OTHER/.ops/config/tools.yaml"
  run self__config__load tools "$OTHER"
  rm -rf "$OTHER"
  assert_success
  [ "$(printf '%s' "$output" | jq -r .system.jq.version)" = "1.6" ]
}

@test "self__config__get: the value at the path when the declaration has it" {
  write_tools_yaml
  run self__config__get tools '.system.jq.version' 1.7.1
  assert_success
  assert_output "1.6"
}

@test "self__config__get: the default when the declaration has nothing at the path" {
  write_tools_yaml
  run self__config__get tools '.system.awk.version' latest
  assert_success
  assert_output "latest"
}

@test "self__config__get: the default when the repository has no such declaration" {
  run self__config__get docs '.site.branch' published
  assert_success
  assert_output "published"
}

@test "self__config__get: takes a root in place of PROJ" {
  OTHER="$(mktemp -d)"
  mkdir -p "$OTHER/.ops/config"
  cp "$FIXTURES/config.fixture.yaml" "$OTHER/.ops/config/tools.yaml"
  run self__config__get tools '.system.jq.version' 1.7.1 "$OTHER"
  rm -rf "$OTHER"
  assert_success
  assert_output "1.6"
}
