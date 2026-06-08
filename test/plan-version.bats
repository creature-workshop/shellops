#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  source "$SHELLOPS_DIR/cli/plan-version"

  # Override after sourcing to prevent real git tag lookup
  # shellcheck disable=SC2317
  latest_version() { echo "0.0.8"; }
  # shellcheck disable=SC2317
  __bump_api__tag_exists() { return 1; }

  export CI_COMMIT_PULL_REQUEST_LABELS="type/feature"
}

teardown() {
  rm -rf "$TEST_PROJ"
  unset CI_COMMIT_PULL_REQUEST_LABELS
}

write_manifest() {
  cat > "$TEST_PROJ/manifest.json" <<JSON
{
  "name": "Test",
  "description": "Test manifest for plan-version bats",
  "org": "test-org",
  "repo": "test-repo",
  "latest": "$1",
  "stable": "$1",
  "naming": {
    "major": "Major",
    "minor": "Minor"
  },
  "labels": {}
}
JSON
}

@test "main: skips when manifest already has planned version" {
  write_manifest "0.1.0"

  run main
  assert_success
  assert_output --partial "Version already planned at 0.1.0"

  local latest
  latest="$(jq -r '.latest' "$TEST_PROJ/manifest.json")"
  assert_equal "$latest" "0.1.0"
}

@test "main: corrects manifest when a previous run over-bumped" {
  write_manifest "0.2.0"

  run main
  assert_success
  assert_output --partial "Planned version: 0.2.0 -> 0.1.0"

  local latest stable
  latest="$(jq -r '.latest' "$TEST_PROJ/manifest.json")"
  stable="$(jq -r '.stable' "$TEST_PROJ/manifest.json")"

  assert_equal "$latest" "0.1.0"
  assert_equal "$stable" "0.1.0"
}
