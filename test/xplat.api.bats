#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/xplat/api.sh"
}

@test "xplat__target_triple: 3-part triple without abi" {
  run xplat__target_triple "aarch64" "apple" "darwin"
  assert_success
  assert_output "aarch64-apple-darwin"
}

@test "xplat__target_triple: 4-part triple with abi" {
  run xplat__target_triple "x86_64" "unknown" "linux" "gnu"
  assert_success
  assert_output "x86_64-unknown-linux-gnu"
}

@test "xplat__target_triple: empty abi treated as 3-part" {
  run xplat__target_triple "x86_64" "apple" "darwin" ""
  assert_success
  assert_output "x86_64-apple-darwin"
}

@test "xplat__build_triples: default config produces 4 triples" {
  PROJ="$(mktemp -d)"

  run xplat__build_triples
  assert_success

  local count
  @len count "$output"
  assert_equal "$count" "4"

  rm -rf "$PROJ"
}

@test "xplat__build_triples: default config includes all expected triples" {
  PROJ="$(mktemp -d)"

  run xplat__build_triples
  assert_success

  @get first "$output" '.[0]'
  [[ "$first" == "x86_64-apple-darwin" ]]
  @get second "$output" '.[1]'
  [[ "$second" == "aarch64-apple-darwin" ]]
  @get third "$output" '.[2]'
  [[ "$third" == "x86_64-unknown-linux-gnu" ]]
  @get fourth "$output" '.[3]'
  [[ "$fourth" == "aarch64-unknown-linux-gnu" ]]

  rm -rf "$PROJ"
}

@test "xplat__build_triples: manifest override replaces defaults" {
  PROJ="$(mktemp -d)"
  cat > "$PROJ/manifest.json" <<'JSON'
{
  "name": "test",
  "build-targets": [
    {
      "os": "darwin",
      "vendor": "apple",
      "archs": ["aarch64"]
    }
  ]
}
JSON

  run xplat__build_triples
  assert_success

  local count
  @len count "$output"
  assert_equal "$count" "1"
  @get first "$output" '.[0]'
  [[ "$first" == "aarch64-apple-darwin" ]]

  rm -rf "$PROJ"
}

@test "xplat__build_triples: manifest without build-targets falls back to default" {
  PROJ="$(mktemp -d)"
  echo '{"name": "test"}' > "$PROJ/manifest.json"

  run xplat__build_triples
  assert_success

  local count
  @len count "$output"
  assert_equal "$count" "4"

  rm -rf "$PROJ"
}

@test "schema: default config validates against schema" {
  local config default_config schema
  default_config="${SHELLOPS_DIR}/lib/xplat/build_targets.default.json"
  schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"
  config="$(<"$default_config")"

  run @validate "$config" "$schema"
  assert_success
}

@test "schema: rejects non-array config" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run @validate '{}' "$schema"
  assert_failure
}

@test "schema: rejects empty array" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run @validate '[]' "$schema"
  assert_failure
}

@test "schema: rejects target missing required fields" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run @validate '[{"os": "linux"}]' "$schema"
  assert_failure
}

@test "schema: rejects empty archs array" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run @validate '[{"os": "linux", "vendor": "unknown", "archs": []}]' "$schema"
  assert_failure
}

@test "xplat__os_of_kernel: names the OS of the kernel name uname -s prints" {
  run xplat__os_of_kernel Linux
  assert_success
  assert_output "linux"

  run xplat__os_of_kernel Darwin
  assert_success
  assert_output "darwin"
}

@test "xplat__os_of_kernel: fails on a kernel name it does not know, and says which" {
  run xplat__os_of_kernel Plan9
  assert_failure
  assert_output --partial "Unsupported OS: Plan9"
}

@test "xplat__os: names the OS of this machine as xplat__os_of_kernel names its kernel" {
  run xplat__os
  assert_success
  assert_output "$(xplat__os_of_kernel "$(uname -s)")"
}
