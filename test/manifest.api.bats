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

@test "manifest__get: reads simple string field" {
  run manifest__get org
  assert_success
  assert_output "test-org"
}

@test "manifest__get: reads hyphenated field via schema mapping" {
  run manifest__get command_name
  assert_success
  assert_output "testcli"
}

@test "manifest__get: reads nested field" {
  run manifest__get major_name
  assert_success
  assert_output "Big Release"
}

@test "manifest__get: a manifest with no naming passes the schema, and the names read empty" {
  json_file_without "$TEST_PROJ/manifest.json" "$TEST_PROJ/manifest.json" naming

  run manifest__get major_name
  assert_success
  assert_output ""
  run manifest__get minor_name
  assert_success
  assert_output ""
}

@test "manifest__get: reads compound expression" {
  run manifest__get godot_supported
  assert_success
  assert_output "4.2,4.3"
}

@test "manifest__get: errors on unknown key" {
  run manifest__get nonexistent_key
  assert_failure
  assert_output --partial "Unknown manifest.json key"
}

@test "manifest__get: errors on null or missing field" {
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
  __manifest__API_CACHE='{}'

  run manifest__get org
  assert_failure
  assert_output --partial "Failed to read manifest key 'org'"
}

@test "manifest__get: caches value on repeated access" {
  manifest__get org > /dev/null

  echo '{"org": "changed-org"}' > "$TEST_PROJ/manifest.json"

  run manifest__get org
  assert_output "test-org"
}

@test "manifest__get: dispatches to function for labels key" {
  run manifest__get labels
  assert_success

  local area_cli
  area_cli="$(text_at "$output" .area.items.cli)"
  assert_equal "$area_cli" "CLI tools"
}

@test "manifest__get: function result includes base categories" {
  run manifest__get labels
  assert_success

  local crit_color
  crit_color="$(text_at "$output" .crit.color)"
  assert_equal "$crit_color" "#aa2222"
}

@test "manifest__get: caches function result" {
  manifest__get labels > /dev/null

  echo '{"labels": {"area": {"new-item": "added after cache"}}}' > "$TEST_PROJ/manifest.json"

  run manifest__get labels
  assert_success

  local area_cli
  area_cli="$(text_at "$output" .area.items.cli)"
  assert_equal "$area_cli" "CLI tools"
}

@test "manifest__get: propagates function errors" {
  __labels__BASE_FILE="/nonexistent/labels.base.json"
  __manifest__API_CACHE='{}'

  run manifest__get labels
  assert_failure
}

@test "manifest__get: a declared cargo ecosystem, with its defaults" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .ecosystems '{"cargo": {"path": "engine/Cargo.toml"}}'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get cargo_declared
  assert_output "true"
  run manifest__get cargo_path
  assert_output "engine/Cargo.toml"
  run manifest__get cargo_workspace
  assert_output "true"
}

@test "manifest__get: a single crate declares workspace false, and false is what it reads" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .ecosystems '{"cargo": {"path": "Cargo.toml", "workspace": false}}'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get cargo_workspace
  assert_output "false"
}

@test "manifest__get: an ecosystem with no fragment is rejected" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .ecosystems '{"node": {}}'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get cargo_declared
  assert_failure
}

@test "manifest__get: no cargo ecosystem declared" {
  run manifest__get cargo_declared
  assert_output "false"
}

@test "manifest__get: bump__default_channel is dev when the manifest is silent" {
  run manifest__get bump__default_channel
  assert_success
  assert_output "dev"
}

@test "manifest__get: bump__default_channel reads the declared channel" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."default-channel"' '"stable"'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get bump__default_channel
  assert_success
  assert_output "stable"
}

@test "manifest__get: a bump__default_channel outside dev and stable fails the schema" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."default-channel"' '"beta"'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get bump__default_channel
  assert_failure
}

@test "manifest__get: bump__auto_promote_until is stable when the manifest is silent" {
  run manifest__get bump__auto_promote_until
  assert_success
  assert_output "stable"
}

@test "manifest__get: bump__auto_promote_until reads the declared rung, stable included" {
  for value in rc stable; do
    json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."auto-promote-until"' "\"$value\""
    mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"
    @obj __manifest__API_CACHE

    run manifest__get bump__auto_promote_until
    assert_success
    assert_output "$value"
  done
}

@test "manifest__get: bump__auto_promote_until reads a bare false as the word false" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."auto-promote-until"' 'false'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get bump__auto_promote_until
  assert_success
  assert_output "false"
}

@test "manifest__get: an bump__auto_promote_until naming no rung fails the schema" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."auto-promote-until"' '"nightly"'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get bump__auto_promote_until
  assert_failure
}

@test "manifest__present: true beside a manifest, false without one" {
  assert_equal "$(manifest__present)" true

  rm "$TEST_PROJ/manifest.json"
  assert_equal "$(manifest__present)" false
}

@test "manifest__get: promotion is empty when the manifest is silent, else as declared" {
  run manifest__get promotion
  assert_output ""

  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .promotion '"short"'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"
  __manifest__API_CACHE='{}'

  run manifest__get promotion
  assert_output "short"
}

@test "manifest__get: version_format is increment when the manifest is silent, else as declared" {
  run manifest__get version_format
  assert_output "increment"

  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."version-format"' '"counter"'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"
  __manifest__API_CACHE='{}'

  run manifest__get version_format
  assert_output "counter"
}

@test "manifest__get: a version_format naming no format fails the schema" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."version-format"' '"tier"'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"
  __manifest__API_CACHE='{}'

  run manifest__get version_format
  assert_failure
}

@test "manifest__get: a null in an optional key leaves the other keys readable" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" '."command-name"' 'null'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get org
  assert_success
  assert_output "test-org"
}

@test "manifest__get: a key with no value in .ops/config/manifest.yaml is null, and the other keys read" {
  rm "$TEST_PROJ/manifest.json"
  mkdir -p "$TEST_PROJ/.ops/config"
  printf '%s\n' \
    'name: Test Project' \
    'description: A test manifest for bats' \
    'command-name:' \
    'org: test-org' \
    'repo: test-repo' \
    > "$TEST_PROJ/.ops/config/manifest.yaml"

  run manifest__get org
  assert_success
  assert_output "test-org"
  run manifest__get command_name
  assert_success
  assert_output ""
}

@test "manifest__get: a key that is null reads its default, as a key the manifest leaves out does" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" \
    '."default-channel"' null '."auto-promote-until"' null '."version-format"' null
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get bump__default_channel
  assert_success
  assert_output "dev"
  run manifest__get bump__auto_promote_until
  assert_success
  assert_output "stable"
  run manifest__get version_format
  assert_success
  assert_output "increment"
}

@test "manifest__get: a key with no default of its own reads empty when it is null and when it is left out" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" \
    '."command-name"' null .promotion null .naming null
  json_file_without "$TEST_PROJ/m.json" "$TEST_PROJ/m.json" linear-team
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  for key in command_name promotion major_name linear_team; do
    run manifest__get "$key"
    assert_success
    assert_output ""
  done
}

@test "manifest__get: null cargo settings read their defaults, and an explicit false stays false" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .ecosystems '{"cargo": {"path": null, "workspace": null}}'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get cargo_path
  assert_output "Cargo.toml"
  run manifest__get cargo_workspace
  assert_output "true"

  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .ecosystems.cargo.workspace 'false'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get cargo_workspace
  assert_success
  assert_output "false"
}

@test "manifest__get: null maps read as empty maps, and a null ecosystems declares no cargo" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .ecosystems 'null' .agents 'null'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get ecosystems
  assert_success
  assert_output "{}"
  run manifest__get agents_providers
  assert_success
  assert_output "{}"
  run manifest__get cargo_declared
  assert_success
  assert_output "false"
}

@test "manifest__get: null labels, testing, build-targets and blizz pass the schema" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" \
    .labels null .testing null '."build-targets"' null .blizz null
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get org
  assert_success
  assert_output "test-org"
}

@test "manifest__get: a null in a required key fails the schema" {
  json_file_with "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" .repo 'null'
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get org
  assert_failure
  assert_output --partial "expected string, got null"
}

@test "manifest__get: latest fails when the manifest has no release record" {
  json_file_without "$TEST_PROJ/manifest.json" "$TEST_PROJ/m.json" latest
  mv "$TEST_PROJ/m.json" "$TEST_PROJ/manifest.json"

  run manifest__get latest
  assert_failure
  assert_output --partial "manifest key 'latest' is unset, and it has no default"
}
