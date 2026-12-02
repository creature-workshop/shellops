#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/cli/pr-hygiene"

  unset CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_LABELS

  FAKE_EVENT="$(mktemp)"
}

teardown() {
  rm -f "$FAKE_EVENT"
}

@test "try_auto_detect_pr_env: no-op when GITHUB_ACTIONS is unset" {
  unset GITHUB_ACTIONS GITHUB_EVENT_PATH
  unset CI_COMMIT_PULL_REQUEST CI_COMMIT_PULL_REQUEST_LABELS

  run try_auto_detect_pr_env
  assert_success
  assert_output ""
}

@test "try_auto_detect_pr_env: no-op when GITHUB_EVENT_PATH is unset" {
  export GITHUB_ACTIONS=true
  unset GITHUB_EVENT_PATH
  unset CI_COMMIT_PULL_REQUEST CI_COMMIT_PULL_REQUEST_LABELS

  run try_auto_detect_pr_env
  assert_success
  assert_output ""
}

@test "try_auto_detect_pr_env: extracts pr number and labels from event JSON" {
  cat > "$FAKE_EVENT" <<'JSON'
{
  "pull_request": {
    "number": 42,
    "labels": [
      {"name": "type/feature"},
      {"name": "area/extensions"}
    ]
  }
}
JSON

  export GITHUB_ACTIONS=true
  export GITHUB_EVENT_PATH="$FAKE_EVENT"
  unset CI_COMMIT_PULL_REQUEST CI_COMMIT_PULL_REQUEST_LABELS

  try_auto_detect_pr_env

  assert_equal "$CI_COMMIT_PULL_REQUEST" "42"
  assert_equal "$CI_COMMIT_PULL_REQUEST_LABELS" "type/feature,area/extensions"
}

@test "try_auto_detect_pr_env: handles PR with no labels" {
  cat > "$FAKE_EVENT" <<'JSON'
{
  "pull_request": {
    "number": 7,
    "labels": []
  }
}
JSON

  export GITHUB_ACTIONS=true
  export GITHUB_EVENT_PATH="$FAKE_EVENT"
  unset CI_COMMIT_PULL_REQUEST CI_COMMIT_PULL_REQUEST_LABELS

  try_auto_detect_pr_env

  assert_equal "$CI_COMMIT_PULL_REQUEST" "7"
  assert_equal "$CI_COMMIT_PULL_REQUEST_LABELS" ""
}

@test "validate_env: passes when CI_COMMIT_PULL_REQUEST is already set" {
  export CI_COMMIT_PULL_REQUEST=99

  run validate_env
  assert_success
}

@test "validate_env: fails when no PR context is available" {
  unset CI_COMMIT_PULL_REQUEST CI_COMMIT_PULL_REQUEST_LABELS
  unset GITHUB_ACTIONS GITHUB_EVENT_PATH

  run validate_env
  assert_failure
  assert_output --partial "CI_COMMIT_PULL_REQUEST is not set"
}

@test "validate_env: auto-detects and passes when GitHub Actions context is available" {
  cat > "$FAKE_EVENT" <<'JSON'
{
  "pull_request": {
    "number": 15,
    "labels": [{"name": "type/fix"}]
  }
}
JSON

  unset CI_COMMIT_PULL_REQUEST CI_COMMIT_PULL_REQUEST_LABELS
  export GITHUB_ACTIONS=true
  export GITHUB_EVENT_PATH="$FAKE_EVENT"

  run validate_env
  assert_success
}

# Writes a manifest.json (with or without a testing block) into a temp PROJ.
_write_manifest() {
  PROJ="$(mktemp -d)"
  printf '%s' "$1" > "$PROJ/manifest.json"
}

@test "check_area_label: skips (passes) when the manifest has no testing block" {
  _write_manifest '{}'

  run check_area_label '{"labels": [{"name": "type/fix"}]}'
  assert_success
}

@test "check_area_label: passes when a testing block is declared and an area/* label is present" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'

  run check_area_label '{"labels": [{"name": "type/fix"}, {"name": "area/lib"}]}'
  assert_success
}

@test "check_area_label: fails when a testing block is declared but no area/* label is present" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'

  run check_area_label '{"labels": [{"name": "type/fix"}]}'
  assert_failure
  assert_output --partial "no area/* label"
}

@test "check_derived_labels: a promotion passes with no area label and no lane label" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'

  run check_derived_labels '{"head": "promote/1.2.0", "changed_files": 0, "labels": [{"name": "release/stable"}]}'
  assert_success
  assert_output --partial "A promotion"
}

@test "check_derived_labels: a code review that is not a promotion is asked for both labels" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'

  run check_derived_labels '{"head": "fix/a-bug", "changed_files": 0, "labels": [{"name": "release/stable"}]}'
  assert_failure
  assert_output --partial "no area/* label"
  assert_output --partial "no lane label"
}

@test "check_derived_labels: a code review on a promotion branch that changes a file is asked for both labels" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'

  run check_derived_labels '{"head": "promote/1.2.0", "changed_files": 2, "labels": [{"name": "release/stable"}]}'
  assert_failure
  assert_output --partial "no lane label"
}

@test "check_hat_label: passes when exactly one role/* label is present" {
  run check_hat_label '{"labels": [{"name": "type/fix"}, {"name": "role/platform"}]}'
  assert_success
}

@test "check_hat_label: passes when exactly one hat/* label is present" {
  run check_hat_label '{"labels": [{"name": "type/fix"}, {"name": "hat/platform"}]}'
  assert_success
}

@test "check_hat_label: fails when no lane label is present" {
  run check_hat_label '{"labels": [{"name": "type/fix"}, {"name": "area/lib"}]}'
  assert_failure
  assert_output --partial "no lane label"
}

@test "check_hat_label: fails when two role/* labels are present" {
  run check_hat_label '{"labels": [{"name": "role/platform"}, {"name": "role/ktlo"}]}'
  assert_failure
  assert_output --partial "more than one lane label"
}

@test "check_hat_label: a hat/* beside a role/* is two lane labels" {
  run check_hat_label '{"labels": [{"name": "hat/platform"}, {"name": "role/platform"}]}'
  assert_failure
  assert_output --partial "more than one lane label (hat/platform, role/platform)"
}

@test "check_area_new_mapped: skips (passes) when the manifest has no testing block" {
  _write_manifest '{}'

  run check_area_new_mapped '{"labels": [{"name": "area/new"}]}'
  assert_success
}

@test "check_area_new_mapped: passes when area/new is not on the PR" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'

  run check_area_new_mapped '{"labels": [{"name": "area/lib"}]}'
  assert_success
}

@test "check_area_new_mapped: passes when area/new is present and the diff updates the config" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'
  export CI_MERGE_REQUEST_DIFF_BASE_SHA="base"
  __pr_hygiene__diff_touches_config() { return 0; }

  run check_area_new_mapped '{"labels": [{"name": "area/new"}]}'
  assert_success
}

@test "check_area_new_mapped: fails when area/new is present but the config is untouched" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'
  export CI_MERGE_REQUEST_DIFF_BASE_SHA="base"
  __pr_hygiene__diff_touches_config() { return 1; }

  run check_area_new_mapped '{"labels": [{"name": "area/new"}]}'
  assert_failure
  assert_output --partial "does not update the testing config"
}

@test "check_area_new_mapped: skips when area/new is present but the diff range is unavailable" {
  _write_manifest '{"testing": {"areas": {"lib": {"source": "lib"}}}}'
  unset CI_MERGE_REQUEST_DIFF_BASE_SHA
  __pr_hygiene__diff_touches_config() { echo "UNEXPECTED DIFF" >&2; return 1; }

  run check_area_new_mapped '{"labels": [{"name": "area/new"}]}'
  assert_success
}

@test "check_version_bump: passes when no commit mixes a version file with another" {
  export CI_MERGE_REQUEST_DIFF_BASE_SHA="base"
  releases__commits_mixing_version_files() { @arr __releases__commits_mixing_version_files__out; println "$__releases__commits_mixing_version_files__out"; }

  run check_version_bump
  assert_success
}

@test "check_version_bump: fails naming each commit that touches a version file beside other files" {
  export CI_MERGE_REQUEST_DIFF_BASE_SHA="base"
  releases__commits_mixing_version_files() {
    @arr files README.md lib/x.sh
    @obj commit '.commit' 3f1c0000 '.files' "$files"
    @arr at_out "$commit"
    println "$at_out"
  }

  run check_version_bump
  assert_failure
  assert_output --partial "commit 3f1c0000 moves a version file and also touches README.md, lib/x.sh"
  assert_output --partial "check B"
}

@test "check_version_bump: skips when the diff range is unavailable" {
  unset CI_MERGE_REQUEST_DIFF_BASE_SHA
  releases__commits_mixing_version_files() { echo "UNEXPECTED" >&2; return 1; }

  run check_version_bump
  assert_success
  assert_output --partial "skipping the version-bump check"
}

@test "check_version_bump: fails when the version files or the commits cannot be read" {
  export CI_MERGE_REQUEST_DIFF_BASE_SHA="base"
  releases__commits_mixing_version_files() { return 1; }

  run check_version_bump
  assert_failure
}
