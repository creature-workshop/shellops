#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import \
    "$SHELLOPS_DIR/lib/versions/api.sh" \
    "$SHELLOPS_DIR/lib/releases/fixtures.sh"

  export GIT_EDITOR=:

  TEST_REPO="$(mktemp -d)"
  # lib/git reads the repository from the environment; point it at this one.
  export GIT_REPO="$TEST_REPO"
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

# Stands the test in a repository at the end of an attempt: the dev tag on
# the trunk, every record tag given off it, and the git module reading it.
enter_attempt_repo() {
  releases__fixture_attempt_repo "$BATS_TEST_TMPDIR/attempt" "$@" >/dev/null
  cd "$BATS_TEST_TMPDIR/attempt" || return 1
  export GIT_REPO="$BATS_TEST_TMPDIR/attempt"
}

@test "versions__previous_channel_tag: dev tag returns previous dev in same series" {
  make_tagged_commit "v1.0.0-dev.1"
  make_tagged_commit "v1.0.0-dev.2"
  make_tagged_commit "v1.0.0-dev.3"

  run versions__previous_channel_tag "v1.0.0-dev.3"
  assert_success
  assert_output "v1.0.0-dev.2"
}

@test "versions__previous_channel_tag: alpha tag returns previous alpha in same series" {
  make_tagged_commit "v1.0.0-alpha.1"
  make_tagged_commit "v1.0.0-alpha.2"

  run versions__previous_channel_tag "v1.0.0-alpha.2"
  assert_success
  assert_output "v1.0.0-alpha.1"
}

@test "versions__previous_channel_tag: dev skips tags with different pre_type" {
  make_tagged_commit "v1.0.0-alpha.1"
  make_tagged_commit "v1.0.0-dev.1"
  make_tagged_commit "v1.0.0-dev.2"

  run versions__previous_channel_tag "v1.0.0-dev.2"
  assert_success
  assert_output "v1.0.0-dev.1"
}

@test "is_same_channel: prints the answer, false for a channel it cannot match" {
  local current
  current="$(versions__parse_version "1.2.3-nightly.4")"

  assert_equal "$(__versions__is_same_channel "1.2.3-nightly.3" "$current" nightly)" false
  assert_equal "$(__versions__is_same_channel "1.2.3-dev.1" "$(versions__parse_version "1.2.3-dev.2")" dev)" true
  assert_equal "$(__versions__is_same_channel "1.2.2" "$(versions__parse_version "1.2.3")" patch)" true
  assert_equal "$(__versions__is_same_channel "1.2.2-rc.1" "$(versions__parse_version "1.2.3")" patch)" false
}

@test "is_same_channel: fails, rather than answering, on a version it cannot parse" {
  run __versions__is_same_channel "not-a-version" "$(versions__parse_version "1.2.3")" patch
  assert_failure
  refute_output --partial false
}

@test "versions__previous_channel_tag: first dev in series returns empty" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "v1.0.1-dev.1"

  run versions__previous_channel_tag "v1.0.1-dev.1"
  assert_success
  assert_output ""
}

@test "versions__previous_channel_tag: patch returns previous patch in same minor" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2"
  make_tagged_commit "v2.0.3"

  run versions__previous_channel_tag "v2.0.3"
  assert_success
  assert_output "v2.0.2"
}

@test "versions__previous_channel_tag: patch skips prerelease tags" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2-dev.1"
  make_tagged_commit "v2.0.2-dev.2"
  make_tagged_commit "v2.0.2"

  run versions__previous_channel_tag "v2.0.2"
  assert_success
  assert_output "v2.0.1"
}

@test "versions__previous_channel_tag: minor returns previous minor-or-major in same major" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2"
  make_tagged_commit "v2.1.0"

  run versions__previous_channel_tag "v2.1.0"
  assert_success
  assert_output "v2.0.0"
}

@test "versions__previous_channel_tag: minor skips patches between minors" {
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.0.2"
  make_tagged_commit "v2.1.0"
  make_tagged_commit "v2.1.1"
  make_tagged_commit "v2.2.0"

  run versions__previous_channel_tag "v2.2.0"
  assert_success
  assert_output "v2.1.0"
}

@test "versions__previous_channel_tag: major returns previous major" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "v1.1.0"
  make_tagged_commit "v1.1.1"
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v3.0.0"

  run versions__previous_channel_tag "v3.0.0"
  assert_success
  assert_output "v2.0.0"
}

@test "versions__previous_channel_tag: first major returns empty" {
  make_tagged_commit "v1.0.0"

  run versions__previous_channel_tag "v1.0.0"
  assert_success
  assert_output ""
}

@test "versions__previous_channel_tag: channels are fully isolated from each other" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "v1.0.1"
  make_tagged_commit "v1.1.0"
  make_tagged_commit "v2.0.0"
  make_tagged_commit "v2.0.1-dev.1"
  make_tagged_commit "v2.0.1-dev.2"
  make_tagged_commit "v2.0.1"
  make_tagged_commit "v2.1.0"

  run versions__previous_channel_tag "v2.0.1-dev.2"
  assert_output "v2.0.1-dev.1"

  run versions__previous_channel_tag "v2.0.1"
  assert_output "v2.0.0"

  run versions__previous_channel_tag "v2.1.0"
  assert_output "v2.0.0"

  run versions__previous_channel_tag "v2.0.0"
  assert_output "v1.0.0"
}

@test "versions__get_relevant_baseline_tag: major release looks back to previous major" {
  make_tagged_commit "v3.0.0"
  make_tagged_commit "v3.1.0"
  make_tagged_commit "v3.1.8"
  make_tagged_commit "v4.0.0"

  run versions__get_relevant_baseline_tag "v4.0.0"
  assert_success
  assert_output "v3.0.0"
}

@test "versions__get_relevant_baseline_tag: minor release looks back to previous minor" {
  make_tagged_commit "v3.6.0"
  make_tagged_commit "v3.6.7"
  make_tagged_commit "v3.7.0"
  make_tagged_commit "v3.8.0"

  run versions__get_relevant_baseline_tag "v3.8.0"
  assert_success
  assert_output "v3.7.0"
}

@test "versions__get_relevant_baseline_tag: patch release looks back to previous patch" {
  make_tagged_commit "v3.6.5"
  make_tagged_commit "v3.6.6"
  make_tagged_commit "v3.6.7"

  run versions__get_relevant_baseline_tag "v3.6.7"
  assert_success
  assert_output "v3.6.6"
}

@test "versions__get_relevant_baseline_tag: later dev release looks back to prior dev release" {
  make_tagged_commit "v3.6.6"
  make_tagged_commit "v3.6.7-dev.1"
  make_tagged_commit "v3.6.7-dev.8"
  make_tagged_commit "v3.6.7-dev.9"

  run versions__get_relevant_baseline_tag "v3.6.7-dev.9"
  assert_success
  assert_output "v3.6.7-dev.8"
}

@test "versions__get_relevant_baseline_tag: first dev release falls back to previous stable patch" {
  make_tagged_commit "v3.6.5"
  make_tagged_commit "v3.6.6"
  make_tagged_commit "v3.6.7-dev.1"

  run versions__get_relevant_baseline_tag "v3.6.7-dev.1"
  assert_success
  assert_output "v3.6.6"
}

@test "versions__get_relevant_baseline_tag: rc release can look back to older prerelease type in same target" {
  make_tagged_commit "v3.7.0"
  make_tagged_commit "v3.8.0-alpha.8"
  make_tagged_commit "v3.8.0-rc.1"

  run versions__get_relevant_baseline_tag "v3.8.0-rc.1"
  assert_success
  assert_output "v3.8.0-alpha.8"
}

@test "versions__get_relevant_baseline_tag: first prerelease returns empty when no earlier anchor exists" {
  make_tagged_commit "v1.0.0-dev.1"

  run versions__get_relevant_baseline_tag "v1.0.0-dev.1"
  assert_success
  assert_output ""
}

@test "versions__get_relevant_baseline_tag: alpha.2 with parallel channels looks back to nearest older tag in target" {
  make_tagged_commit "v2.0.0-dev.1"
  make_tagged_commit "v2.0.0-alpha.1"
  make_tagged_commit "v2.0.0-dev.2"
  make_tagged_commit "v2.0.0-dev.3"
  make_tagged_commit "v2.0.0-alpha.2"

  run versions__get_relevant_baseline_tag "v2.0.0-alpha.2"
  assert_success
  assert_output "v2.0.0-alpha.1"
}

@test "versions__get_relevant_baseline_tag: dev.4 baseline is dev.3 across parallel channels" {
  make_tagged_commit "v2.0.0-dev.1"
  make_tagged_commit "v2.0.0-dev.2"
  make_tagged_commit "v2.0.0-alpha.1"
  make_tagged_commit "v2.0.0-dev.3"
  make_tagged_commit "v2.0.0-dev.4"

  run versions__get_relevant_baseline_tag "v2.0.0-dev.4"
  assert_success
  assert_output "v2.0.0-dev.3"
}

@test "versions__version_meets_confidence: stable always meets any gate" {
  run versions__version_meets_confidence "1.0.0" "rc"
  assert_success
}

@test "versions__version_meets_confidence: rc meets beta gate" {
  run versions__version_meets_confidence "1.0.0-rc.1" "beta"
  assert_success
}

@test "versions__version_meets_confidence: beta meets beta gate" {
  run versions__version_meets_confidence "1.0.0-beta.1" "beta"
  assert_success
}

@test "versions__version_meets_confidence: alpha below beta gate" {
  run versions__version_meets_confidence "1.0.0-alpha.1" "beta"
  assert_failure
}

@test "versions__version_meets_confidence: dev below beta gate" {
  run versions__version_meets_confidence "1.0.0-dev.5" "beta"
  assert_failure
}

@test "versions__version_meets_confidence: dev meets dev gate" {
  run versions__version_meets_confidence "1.0.0-dev.5" "dev"
  assert_success
}

@test "versions__version_meets_confidence: alpha below rc gate" {
  run versions__version_meets_confidence "1.0.0-alpha.1" "rc"
  assert_failure
}

@test "versions__tag_for_version: finds a bare tag, a v-prefixed tag, and neither" {
  make_tagged_commit "1.0.0"
  make_tagged_commit "v1.1.0"

  run versions__tag_for_version "1.0.0"
  assert_output "1.0.0"
  run versions__tag_for_version "1.1.0"
  assert_output "v1.1.0"
  run versions__tag_for_version "9.9.9"
  assert_success
  assert_output ""
}

@test "versions__nearest_tag_date: a bare nearest tag has a date" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "1.1.0"

  run --separate-stderr versions__nearest_tag_date
  assert_success
  assert_output --regexp '^20[0-9]{2}-[0-9]{2}-[0-9]{2}T'
}

@test "versions__nearest_tag_date: a v-prefixed nearest tag has a date" {
  make_tagged_commit "1.0.0"
  make_tagged_commit "v1.1.0"

  run --separate-stderr versions__nearest_tag_date
  assert_success
  assert_output --regexp '^20[0-9]{2}-[0-9]{2}-[0-9]{2}T'
}

@test "versions__nearest_tag_date: prints nothing and says so when HEAD reaches no version tag" {
  run --separate-stderr versions__nearest_tag_date
  assert_success
  assert_output ""
  [[ "$stderr" == *"HEAD reaches no version tag"* ]]
}

@test "versions__nearest_tag: the newest version tag HEAD reaches, in the form it was written" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "1.1.0-dev.1"
  make_tagged_commit "nightly"

  run versions__nearest_tag
  assert_output "1.1.0-dev.1"
}

@test "versions__nearest_tag: nothing when HEAD reaches no version tag" {
  make_tagged_commit "nightly"

  run versions__nearest_tag
  assert_success
  assert_output ""
}

@test "versions__nearest_tag: at the end of an attempt, the trunk reaches its dev tag and not the records" {
  enter_attempt_repo 1.2.0-dev.9 1.2.0-alpha.1 1.2.0-rc.1

  run versions__nearest_tag
  assert_output "1.2.0-dev.9"
  run --separate-stderr versions__nearest_tag_date
  assert_output "2026-01-01T00:01:00+00:00"
}

@test "versions__latest_version: at the end of an attempt, the release recorded off the trunk is the latest" {
  enter_attempt_repo 1.2.0-dev.9 1.2.0-alpha.1 1.2.0-rc.1

  run versions__latest_version
  assert_output "1.2.0-rc.1"
}

@test "versions__latest_version: a stable recorded off the trunk outranks every dev the trunk reaches" {
  enter_attempt_repo 1.2.0-dev.9 1.2.0
  make_tagged_commit "1.2.0-dev.10"

  run versions__latest_version
  assert_output "1.2.0"
}

@test "versions__latest_version: tags of one version rank by the ladder, not by name or by history" {
  make_tagged_commit "1.2.0-dev.9"
  make_tagged_commit "1.2.0-alpha.1"
  make_tagged_commit "1.2.0-dev.10"

  run versions__latest_version
  assert_output "1.2.0-alpha.1"
}

@test "versions__latest_version: a bare tag and a v-prefixed one rank by version, whichever is newer" {
  make_tagged_commit "v1.1.0"
  make_tagged_commit "1.0.0"

  run versions__latest_version
  assert_output "1.1.0"

  make_tagged_commit "1.2.0-dev.1"

  run versions__latest_version
  assert_output "1.2.0-dev.1"
}

@test "versions__latest_version: 0.0.0 in a repository with no version tag" {
  run versions__latest_version
  assert_output "0.0.0"

  make_tagged_commit "nightly"

  run versions__latest_version
  assert_output "0.0.0"
}

@test "versions__latest_release_version: bare and v-prefixed release tags rank by version" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "1.1.0"
  make_tagged_commit "1.2.0-dev.1"

  run versions__latest_release_version
  assert_output "1.1.0"
}

@test "versions__latest_prerelease_version: a bare prerelease tag counts" {
  make_tagged_commit "v1.1.0-dev.2"
  make_tagged_commit "1.1.0-dev.3"

  run versions__latest_prerelease_version
  assert_output "1.1.0-dev.3"
}

@test "versions__latest_zero_version: a bare 0.x tag counts" {
  make_tagged_commit "v0.2.0"
  make_tagged_commit "0.3.0"
  make_tagged_commit "1.0.0"

  run versions__latest_zero_version
  assert_output "0.3.0"
}

@test "versions__latest_version: a tag that is not a version is not the latest version" {
  make_tagged_commit "1.4.0"
  make_tagged_commit "nightly"
  make_tagged_commit "tectonic@0.15.0"

  run versions__latest_version
  assert_output "1.4.0"
}

@test "versions__latest_release_version: tags that are not versions are left out" {
  make_tagged_commit "v1.0.0"
  make_tagged_commit "nightly"
  make_tagged_commit "tectonic@0.15.0"
  make_tagged_commit "1.1.0"

  run versions__latest_release_version
  assert_output "1.1.0"
  run versions__latest_prerelease_version
  assert_output ""
}

@test "versions__tag_for_version: asks for a version, so a tag named otherwise is never found" {
  make_tagged_commit "nightly"

  run versions__tag_for_version "nightly"
  assert_output ""
}

@test "versions__bare_version: strips the tag prefix, and leaves a bare version alone" {
  run versions__bare_version "v3.1.0"
  assert_output "3.1.0"

  run versions__bare_version "3.1.0"
  assert_output "3.1.0"

  run versions__bare_version "v3.1.0-dev.4"
  assert_output "3.1.0-dev.4"
}

@test "versions__version_assert: a version this module can compare passes silently" {
  run versions__version_assert "3.1.0-dev.4" "refusing to cut it."
  assert_success
  assert_output ""
}

@test "versions__version_assert: a string that is not a version returns 1, naming it" {
  run versions__version_assert "nightly" "refusing to cut it."
  assert_failure
  assert_output --partial "nightly"
  assert_output --partial "not a version this project can compare"
  assert_output --partial "refusing to cut it."
}

@test "versions__version_assert: the consequence is optional" {
  run versions__version_assert "nightly"
  assert_failure
  assert_output --partial "not a version this project can compare"
}

@test "versions__version_is_newer: a later increment on the same channel is newer" {
  run versions__version_is_newer "3.0.0-dev.34" "3.0.0-dev.33"
  assert_output "true"

  run versions__version_is_newer "3.0.0-dev.33" "3.0.0-dev.34"
  assert_output "false"
}

@test "versions__version_is_newer: the same version is not newer than itself" {
  run versions__version_is_newer "3.0.0" "3.0.0"
  assert_output "false"
}

@test "versions__version_is_newer: a release outranks its own prereleases" {
  run versions__version_is_newer "3.0.0" "3.0.0-rc.1"
  assert_output "true"

  run versions__version_is_newer "3.0.0-rc.1" "3.0.0"
  assert_output "false"
}

@test "versions__tag_exists: answers for the exact spelling, not the other one" {
  make_tagged_commit "v1.1.0"

  run versions__tag_exists "v1.1.0"
  assert_output "true"

  run versions__tag_exists "1.1.0"
  assert_output "false"
}

@test "versions__tag_exists: a tag that is not a version is still a name that is taken" {
  make_tagged_commit "nightly"

  run versions__tag_exists "nightly"
  assert_output "true"

  run versions__tag_exists "9.9.9"
  assert_output "false"
}

@test "versions__tag_at: the version tag on the commit itself, whichever form, and not a newer one elsewhere" {
  make_tagged_commit "1.2.0-dev.9"
  make_tagged_commit "nightly"
  git -c tag.gpgSign=false tag "v1.3.0" HEAD~1

  run versions__tag_at HEAD~1
  assert_output --regexp '^(1\.2\.0-dev\.9|v1\.3\.0)$'
  run versions__tag_at HEAD
  assert_success
  assert_output ""
}

@test "versions__tag_at: at the end of an attempt, the trunk's landing carries its dev tag and nothing newer" {
  enter_attempt_repo 1.2.0-dev.9 1.2.0-rc.1

  run versions__tag_at main~1
  assert_output "1.2.0-dev.9"
  run versions__tag_at main
  assert_output ""
}

@test "versions__TIER: the tiers in certification order, dev first, each word the one a tag carries" {
  assert_equal "$(@enum_values versions__TIER)" '["dev","alpha","beta","rc"]'
  assert_equal "$versions__TIER_RC" rc
  assert_equal "$(__versions__precedence "$versions__TIER_BETA")" 2
  assert_equal "$(__versions__precedence nightly)" 0
}
