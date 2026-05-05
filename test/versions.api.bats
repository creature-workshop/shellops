#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  export GIT_EDITOR=:

  TEST_REPO="$(mktemp -d)"
  cd "$TEST_REPO" || return
  git init -q
  git config user.email "test@test.com"
  git config user.name "Test"

  echo "init" > file.txt
  git add file.txt
  git commit -q -m "initial"
}

teardown() {
  rm -rf "$TEST_REPO"
}

make_tagged_commit() {
  local tag="$1"
  echo "$tag" >> file.txt
  git add file.txt
  git commit -q -m "commit for $tag"
  git tag -a "$tag" -m "$tag"
}

# ==========================================================================
# previous_channel_tag: prerelease channels
# ==========================================================================

@test "previous_channel_tag: dev tag returns previous dev in same series" {
  make_tagged_commit "v1.0.0-dev.1"
  make_tagged_commit "v1.0.0-dev.2"
  make_tagged_commit "v1.0.0-dev.3"

  run previous_channel_tag "v1.0.0-dev.3"
  assert_success
  assert_output "v1.0.0-dev.2"
}

@test "previous_channel_tag: alpha tag returns previous alpha in same series" {
  make_tagged_commit "v1.0.0-alpha.1"
  make_tagged_commit "v1.0.0-alpha.2"

  run previous_channel_tag "v1.0.0-alpha.2"
  assert_success
  assert_output "v1.0.0-alpha.1"
}

@test "previous_channel_tag: dev skips tags with different pre_type" {
  make_tagged_commit "v1.0.0-alpha.1"
  make_tagged_commit "v1.0.0-dev.1"
  make_tagged_commit "v1.0.0-dev.2"

  run previous_channel_tag "v1.0.0-dev.2"
  assert_success
  assert_output "v1.0.0-dev.1"
}

@test "previous_channel_tag: first dev in series returns empty" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "v1.0.1-dev.1"

  run previous_channel_tag "v1.0.1-dev.1"
  assert_success
  assert_output ""
}

# ==========================================================================
# previous_channel_tag: patch channel
# ==========================================================================

@test "previous_channel_tag: patch returns previous patch in same minor" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2"
  make_tagged_commit "v2.0.3"

  run previous_channel_tag "v2.0.3"
  assert_success
  assert_output "v2.0.2"
}

@test "previous_channel_tag: patch skips prerelease tags" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2-dev.1"
  make_tagged_commit "v2.0.2-dev.2"
  make_tagged_commit "v2.0.2"

  run previous_channel_tag "v2.0.2"
  assert_success
  assert_output "v2.0.1"
}

# ==========================================================================
# previous_channel_tag: minor channel
# ==========================================================================

@test "previous_channel_tag: minor returns previous minor-or-major in same major" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2"
  make_tagged_commit "v2.1.0"

  run previous_channel_tag "v2.1.0"
  assert_success
  assert_output "v2.0.0"
}

@test "previous_channel_tag: minor skips patches between minors" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2"
  make_tagged_commit "v2.1.0"
  make_tagged_commit "v2.1.1"
  make_tagged_commit "v2.2.0"

  run previous_channel_tag "v2.2.0"
  assert_success
  assert_output "v2.1.0"
}

# ==========================================================================
# previous_channel_tag: major channel
# ==========================================================================

@test "previous_channel_tag: major returns previous major" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "v1.1.0"
  make_tagged_commit "v1.1.1"
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v3.0.0"

  run previous_channel_tag "v3.0.0"
  assert_success
  assert_output "v2.0.0"
}

@test "previous_channel_tag: first major returns empty" {
  make_tagged_commit "v1.0.0"

  run previous_channel_tag "v1.0.0"
  assert_success
  assert_output ""
}

# ==========================================================================
# previous_channel_tag: cross-channel isolation
# ==========================================================================

@test "previous_channel_tag: channels are fully isolated from each other" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "v1.0.1"
  make_tagged_commit "v1.1.0"
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1-dev.1"
  make_tagged_commit "v2.0.1-dev.2"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.1.0"

  run previous_channel_tag "v2.0.1-dev.2"
  assert_output "v2.0.1-dev.1"

  run previous_channel_tag "v2.0.1"
  assert_output "v2.0.0"

  run previous_channel_tag "v2.1.0"
  assert_output "v2.0.0"

  run previous_channel_tag "v2.0.0"
  assert_output "v1.0.0"
}

# ==========================================================================
# get_relevant_baseline_tag
# ==========================================================================

@test "get_relevant_baseline_tag: major release looks back to previous major" {
  make_tagged_commit "v3.0.0"
  make_tagged_commit "v3.1.0"
  make_tagged_commit "v3.1.8"
  make_tagged_commit "v4.0.0"

  run get_relevant_baseline_tag "v4.0.0"
  assert_success
  assert_output "v3.0.0"
}

@test "get_relevant_baseline_tag: minor release looks back to previous minor" {
  make_tagged_commit "v3.6.0"
  make_tagged_commit "v3.6.7"
  make_tagged_commit "v3.7.0"
  make_tagged_commit "v3.8.0"

  run get_relevant_baseline_tag "v3.8.0"
  assert_success
  assert_output "v3.7.0"
}

@test "get_relevant_baseline_tag: patch release looks back to previous patch" {
  make_tagged_commit "v3.6.5"
  make_tagged_commit "v3.6.6"
  make_tagged_commit "v3.6.7"

  run get_relevant_baseline_tag "v3.6.7"
  assert_success
  assert_output "v3.6.6"
}

@test "get_relevant_baseline_tag: later dev release looks back to prior dev release" {
  make_tagged_commit "v3.6.6"
  make_tagged_commit "v3.6.7-dev.1"
  make_tagged_commit "v3.6.7-dev.8"
  make_tagged_commit "v3.6.7-dev.9"

  run get_relevant_baseline_tag "v3.6.7-dev.9"
  assert_success
  assert_output "v3.6.7-dev.8"
}

@test "get_relevant_baseline_tag: first dev release falls back to previous stable patch" {
  make_tagged_commit "v3.6.5"
  make_tagged_commit "v3.6.6"
  make_tagged_commit "v3.6.7-dev.1"

  run get_relevant_baseline_tag "v3.6.7-dev.1"
  assert_success
  assert_output "v3.6.6"
}

@test "get_relevant_baseline_tag: rc release can look back to older prerelease type in same target" {
  make_tagged_commit "v3.7.0"
  make_tagged_commit "v3.8.0-alpha.8"
  make_tagged_commit "v3.8.0-rc.1"

  run get_relevant_baseline_tag "v3.8.0-rc.1"
  assert_success
  assert_output "v3.8.0-alpha.8"
}

@test "get_relevant_baseline_tag: first prerelease returns empty when no earlier anchor exists" {
  make_tagged_commit "v1.0.0-dev.1"

  run get_relevant_baseline_tag "v1.0.0-dev.1"
  assert_success
  assert_output ""
}

# ==========================================================================
# get_relevant_baseline_tag: release notes baselines with parallel channels
# ==========================================================================

@test "get_relevant_baseline_tag: alpha.2 with parallel channels looks back to nearest older tag in target" {
  make_tagged_commit "v2.0.0-dev.1"
  make_tagged_commit "v2.0.0-alpha.1"
  make_tagged_commit "v2.0.0-dev.2"
  make_tagged_commit "v2.0.0-dev.3"
  make_tagged_commit "v2.0.0-alpha.2"

  run get_relevant_baseline_tag "v2.0.0-alpha.2"
  assert_success
  assert_output "v2.0.0-alpha.1"
}

@test "get_relevant_baseline_tag: dev.4 baseline is dev.3 across parallel channels" {
  make_tagged_commit "v2.0.0-dev.1"
  make_tagged_commit "v2.0.0-dev.2"
  make_tagged_commit "v2.0.0-alpha.1"
  make_tagged_commit "v2.0.0-dev.3"
  make_tagged_commit "v2.0.0-dev.4"

  run get_relevant_baseline_tag "v2.0.0-dev.4"
  assert_success
  assert_output "v2.0.0-dev.3"
}

# ==========================================================================
# version_meets_confidence
# ==========================================================================

@test "version_meets_confidence: stable always meets any gate" {
  run version_meets_confidence "1.0.0" "rc"
  assert_success
}

@test "version_meets_confidence: rc meets beta gate" {
  run version_meets_confidence "1.0.0-rc.1" "beta"
  assert_success
}

@test "version_meets_confidence: beta meets beta gate" {
  run version_meets_confidence "1.0.0-beta.1" "beta"
  assert_success
}

@test "version_meets_confidence: alpha below beta gate" {
  run version_meets_confidence "1.0.0-alpha.1" "beta"
  assert_failure
}

@test "version_meets_confidence: dev below beta gate" {
  run version_meets_confidence "1.0.0-dev.5" "beta"
  assert_failure
}

@test "version_meets_confidence: dev meets dev gate" {
  run version_meets_confidence "1.0.0-dev.5" "dev"
  assert_success
}

@test "version_meets_confidence: alpha below rc gate" {
  run version_meets_confidence "1.0.0-alpha.1" "rc"
  assert_failure
}
