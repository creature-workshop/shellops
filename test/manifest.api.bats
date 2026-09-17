#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"

  import "$SHELLOPS_DIR/lib/manifest/api.sh"

  write_test_manifest
}

teardown() {
  rm -rf "$TEST_PROJ"
}

write_test_manifest() {
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{
  "name": "Test Project",
  "description": "A test manifest for bats",
  "command-name": "testcli",
  "org": "test-org",
  "repo": "test-repo",
  "latest": "1.2.3-dev.1",
  "stable": "1.2.0",
  "releases": 5,
  "naming": {
    "major": "Big Release",
    "minor": "Small Update",
    "patch": "Hotfix"
  },
  "engines": {
    "godot": {
      "version": "4.3",
      "url": "https://godotengine.org",
      "supported": ["4.2", "4.3"]
    }
  },
  "labels": {
    "area": {
      "cli": "CLI tools",
      "lib": "Libraries"
    }
  }
}
JSON
}

@test "manifest_get: reads simple string field" {
  run manifest_get org
  assert_success
  assert_output "test-org"
}

@test "manifest_get: reads hyphenated field via schema mapping" {
  run manifest_get command_name
  assert_success
  assert_output "testcli"
}

@test "manifest_get: reads nested field" {
  run manifest_get major_name
  assert_success
  assert_output "Big Release"
}

@test "manifest_get: reads numeric field as string" {
  run manifest_get releases
  assert_success
  assert_output "5"
}

@test "manifest_get: reads compound expression" {
  run manifest_get godot_supported
  assert_success
  assert_output "4.2,4.3"
}

@test "manifest_get: errors on unknown key" {
  run manifest_get nonexistent_key
  assert_failure
  assert_output --partial "Unknown manifest.json key"
}

@test "manifest_get: errors on null or missing field" {
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{
  "name": "Test Project",
  "description": "A test manifest for bats",
  "org": null,
  "repo": "test-repo",
  "latest": "1.2.3-dev.1",
  "stable": "1.2.0",
  "naming": {
    "major": "Big Release",
    "minor": "Small Update"
  }
}
JSON
  __manifest_api_cache='{}'

  run manifest_get org
  assert_failure
  assert_output --partial "Failed to read manifest.json key"
}

@test "manifest_get: caches value on repeated access" {
  manifest_get org > /dev/null

  echo '{"org": "changed-org"}' > "$TEST_PROJ/manifest.json"

  run manifest_get org
  assert_output "test-org"
}

@test "manifest_get: dispatches to function for labels key" {
  run manifest_get labels
  assert_success

  local area_cli
  area_cli="$(jq -r '.area.items.cli' <<< "$output")"
  assert_equal "$area_cli" "CLI tools"
}

@test "manifest_get: function result includes base categories" {
  run manifest_get labels
  assert_success

  local crit_color
  crit_color="$(jq -r '.crit.color' <<< "$output")"
  assert_equal "$crit_color" "#aa2222"
}

@test "manifest_get: caches function result" {
  manifest_get labels > /dev/null

  echo '{"labels": {"area": {"new-item": "added after cache"}}}' > "$TEST_PROJ/manifest.json"

  run manifest_get labels
  assert_success

  local area_cli
  area_cli="$(jq -r '.area.items.cli' <<< "$output")"
  assert_equal "$area_cli" "CLI tools"
}

@test "manifest_get: propagates function errors" {
  __labels_api__BASE_FILE="/nonexistent/labels.base.json"
  __manifest_api_cache='{}'

  run manifest_get labels
  assert_failure
}

@test "manifest_set: updates string field in file" {
  manifest_set org "new-org"

  local file_value
  file_value="$(jq -r '.org' < "$TEST_PROJ/manifest.json")"
  assert_equal "$file_value" "new-org"
}

@test "manifest_set: preserves numeric type" {
  manifest_set releases "42"

  local file_value
  file_value="$(jq '.releases | type' < "$TEST_PROJ/manifest.json")"
  assert_equal "$file_value" "\"number\""
}

@test "manifest_set: updates cache for subsequent get" {
  manifest_set latest "9.9.9"

  run manifest_get latest
  assert_success
  assert_output "9.9.9"
}

@test "manifest_set: errors on unknown key" {
  run manifest_set nonexistent_key "value"
  assert_failure
  assert_output --partial "Unknown manifest.json key"
}

@test "manifest_get: a declared cargo ecosystem, with its defaults" {
  jq '.ecosystems = {cargo: {path: "engine/Cargo.toml"}}' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest_get cargo_declared
  assert_output "true"
  run manifest_get cargo_path
  assert_output "engine/Cargo.toml"
  run manifest_get cargo_workspace
  assert_output "true"
}

@test "manifest_get: a single crate declares workspace false, and false is what it reads" {
  jq '.ecosystems = {cargo: {path: "Cargo.toml", workspace: false}}' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest_get cargo_workspace
  assert_output "false"
}

@test "manifest_get: an ecosystem with no fragment is rejected" {
  jq '.ecosystems = {node: {}}' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest_get cargo_declared
  assert_failure
}

@test "manifest_get: no cargo ecosystem declared" {
  run manifest_get cargo_declared
  assert_output "false"
}

@test "manifest_get: default_channel is dev when the manifest is silent" {
  run manifest_get default_channel
  assert_success
  assert_output "dev"
}

@test "manifest_get: default_channel reads the declared channel" {
  jq '."default-channel" = "stable"' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest_get default_channel
  assert_success
  assert_output "stable"
}

@test "manifest_get: a default_channel outside dev and stable fails the schema" {
  jq '."default-channel" = "beta"' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest_get default_channel
  assert_failure
}

@test "manifest_get: auto_promote_until is stable when the manifest is silent" {
  run manifest_get auto_promote_until
  assert_success
  assert_output "stable"
}

@test "manifest_get: auto_promote_until reads the declared rung, stable included" {
  for value in rc stable; do
    jq --arg v "$value" '."auto-promote-until" = $v' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
    mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"
    __manifest_api_cache="$(@obj)"

    run manifest_get auto_promote_until
    assert_success
    assert_output "$value"
  done
}

@test "manifest_get: auto_promote_until reads a bare false as the word false" {
  jq '."auto-promote-until" = false' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest_get auto_promote_until
  assert_success
  assert_output "false"
}

@test "manifest_get: an auto_promote_until naming no rung fails the schema" {
  jq '."auto-promote-until" = "nightly"' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest_get auto_promote_until
  assert_failure
}

@test "manifest_present: true beside a manifest, false without one" {
  assert_equal "$(manifest_present)" true

  rm "$TEST_PROJ/manifest.json"
  assert_equal "$(manifest_present)" false
}

@test "manifest_get: promotion is default when the manifest is silent, else as declared" {
  run manifest_get promotion
  assert_output "default"

  jq '.promotion = "short"' "$TEST_PROJ/manifest.json" > "$TEST_PROJ/m.json"
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"
  __manifest_api_cache='{}'

  run manifest_get promotion
  assert_output "short"
}
