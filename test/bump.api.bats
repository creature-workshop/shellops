#!/usr/bin/env bats
# Tests stub library functions (versions__latest_version, manifest__get, ...) so the
# unit under test runs in isolation. shellcheck sees those overrides as
# unreachable; disable SC2317 for the whole file rather than per stub.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/bump/api.sh"
}

# The manifest as bump__plan_bump reads it: latest at $1, default-channel $2,
# auto-promote-until $3, the first two defaulting to dev and the last to
# stable, as a silent manifest does.
stub_manifest() {
  STUB_LATEST="$1"
  STUB_CHANNEL="${2:-dev}"
  STUB_UNTIL="${3:-stable}"
  manifest__present() { @true __manifest__present__out; println "$__manifest__present__out"; }
  releases__record__get_latest() { echo "$STUB_LATEST"; }
  manifest__get() {
    case "$1" in
      bump__default_channel) echo "$STUB_CHANNEL" ;;
      bump__auto_promote_until) echo "$STUB_UNTIL" ;;
      version_format) echo "${STUB_FORMAT:-increment}" ;;
    esac
  }
}

# The manifest declares the format $1 for the plans that follow.
declare_format() {
  STUB_FORMAT="$1"
  stub_manifest "$STUB_LATEST" "$STUB_CHANNEL" "$STUB_UNTIL"
}

@test "bump__validate_release_labels: passes with no release labels" {
  run bump__validate_release_labels '["type/feature","area/cli"]'
  assert_success
}

@test "bump__validate_release_labels: passes with single release label" {
  run bump__validate_release_labels '["type/feature","release/experimental"]'
  assert_success
}

@test "bump__validate_release_labels: rejects experimental + release" {
  run bump__validate_release_labels '["type/feature","release/experimental","release/stable"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "bump__validate_release_labels: rejects promote + experimental" {
  run bump__validate_release_labels '["release/promote","release/experimental"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "bump__validate_release_labels: rejects all three release labels" {
  run bump__validate_release_labels '["release/experimental","release/promote","release/stable"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "bump__compute_next_version: stable channel, patch bump from fix label" {
  run bump__compute_next_version "1.0.0" '["type/fix"]' stable
  assert_success
  assert_output "1.0.1"
}

@test "bump__compute_next_version: stable channel, minor bump from feature label" {
  run bump__compute_next_version "1.0.0" '["type/feature"]' stable
  assert_success
  assert_output "1.1.0"
}

@test "bump__compute_next_version: stable channel, minor bump from area/new label" {
  run bump__compute_next_version "1.0.0" '["area/new"]' stable
  assert_success
  assert_output "1.1.0"
}

@test "bump__compute_next_version: area/new retargets patch to minor (preserves prerelease)" {
  run bump__compute_next_version "1.0.1-beta.3" '["area/new"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "bump__compute_next_version: stable channel, major bump from breaking label" {
  run bump__compute_next_version "1.0.0" '["type/breaking"]' stable
  assert_success
  assert_output "2.0.0"
}

@test "bump__compute_next_version: stable channel, major bump from removal label" {
  run bump__compute_next_version "1.0.0" '["type/removal"]' stable
  assert_success
  assert_output "2.0.0"
}

@test "bump__compute_next_version: stable channel, breaking wins over feature" {
  run bump__compute_next_version "1.0.0" '["type/feature","type/breaking"]' stable
  assert_success
  assert_output "2.0.0"
}

@test "bump__compute_next_version: stable channel, ops labels default to patch" {
  run bump__compute_next_version "1.0.0" '["type/chore"]' stable
  assert_success
  assert_output "1.0.1"
}

@test "bump__compute_next_version: stable channel, patch from existing non-zero patch" {
  run bump__compute_next_version "2.3.5" '["type/fix"]' stable
  assert_success
  assert_output "2.3.6"
}

@test "bump__compute_next_version: dev channel, a fix opens the next patch dev series" {
  run bump__compute_next_version "0.63.3" '["type/fix"]' dev
  assert_success
  assert_output "0.63.4-dev.1"
}

@test "bump__compute_next_version: dev channel, a feature opens the next minor dev series" {
  run bump__compute_next_version "0.63.3" '["type/feature"]' dev
  assert_success
  assert_output "0.64.0-dev.1"
}

@test "bump__compute_next_version: dev channel, breaking opens the next major dev series" {
  run bump__compute_next_version "1.2.3" '["type/breaking"]' dev
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "bump__compute_next_version: dev channel, labels naming no level open a patch dev series" {
  run bump__compute_next_version "1.5.3" '["area/cli","type/docs"]' dev
  assert_success
  assert_output "1.5.4-dev.1"
}

@test "bump__compute_next_version: dev channel, breaking respects the pre-1.0.0 ceiling" {
  run bump__compute_next_version "0.3.0" '["type/breaking"]' dev
  assert_success
  assert_output "0.4.0-dev.1"
}

@test "bump__compute_next_version: an omitted channel reads as dev" {
  run bump__compute_next_version "1.0.0" '["type/fix"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "bump__compute_next_version: an empty channel reads as dev" {
  run bump__compute_next_version "1.0.0" '["type/fix"]' ""
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "bump__compute_next_version: dev channel, release/stable on a clean version plans the clean version" {
  run bump__compute_next_version "0.63.3" '["type/feature","release/stable"]' dev
  assert_success
  assert_output "0.64.0"
}

@test "bump__compute_next_version: dev channel, release/promote on a clean version opens the dev series" {
  run bump__compute_next_version "0.63.3" '["type/fix","release/promote"]' dev
  assert_success
  assert_output "0.63.4-dev.1"
}

@test "bump__compute_next_version: dev channel, release/experimental plans the same dev series" {
  run bump__compute_next_version "1.0.0" '["type/feature","release/experimental"]' dev
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "bump__compute_next_version: a prerelease plans the same on either channel" {
  run bump__compute_next_version "1.1.0-dev.1" '["type/fix"]' stable
  assert_success
  assert_output "1.1.0-dev.2"

  run bump__compute_next_version "1.1.0-dev.3" '["release/promote"]' stable
  assert_success
  assert_output "1.1.0-alpha.1"

  run bump__compute_next_version "1.1.0-rc.3" '["release/stable"]' dev
  assert_success
  assert_output "1.1.0"
}

@test "bump__compute_next_version: rejects a channel that is neither dev nor stable" {
  run bump__compute_next_version "1.0.0" '["type/fix"]' beta
  assert_failure
  assert_output --partial "default-channel must be dev or stable, not 'beta'"
}

@test "bump__compute_next_version: stable channel, experimental starts dev.1 at inferred level" {
  run bump__compute_next_version "1.0.0" '["type/feature","release/experimental"]' stable
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "bump__compute_next_version: experimental starts dev.1 at inferred level" {
  run bump__compute_next_version "1.0.0" '["type/feature","release/experimental"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "bump__compute_next_version: experimental with breaking starts major dev" {
  run bump__compute_next_version "1.0.0" '["type/breaking","release/experimental"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "bump__compute_next_version: experimental with fix starts patch dev" {
  run bump__compute_next_version "1.0.0" '["type/fix","release/experimental"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "bump__compute_next_version: increments dev counter" {
  run bump__compute_next_version "1.1.0-dev.1" '["type/fix"]'
  assert_success
  assert_output "1.1.0-dev.2"
}

@test "bump__compute_next_version: dev-gravity reverts alpha to dev" {
  run bump__compute_next_version "2.0.0-alpha.3" '["type/feature"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "bump__compute_next_version: dev-gravity reverts rc to dev" {
  run bump__compute_next_version "1.0.1-rc.1" '["type/fix"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "bump__compute_next_version: retargets patch to minor on feature label" {
  run bump__compute_next_version "1.0.1-beta.3" '["type/feature"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "bump__compute_next_version: retargets patch to major on breaking label" {
  run bump__compute_next_version "1.0.1-beta.3" '["type/breaking"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "bump__compute_next_version: retargets minor to major on breaking label" {
  run bump__compute_next_version "1.1.0-dev.2" '["type/breaking"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "bump__compute_next_version: no retarget when bump level matches target" {
  run bump__compute_next_version "1.1.0-dev.2" '["type/feature"]'
  assert_success
  assert_output "1.1.0-dev.3"
}

@test "bump__compute_next_version: promote dev to alpha" {
  run bump__compute_next_version "1.1.0-dev.3" '["release/promote"]'
  assert_success
  assert_output "1.1.0-alpha.1"
}

@test "bump__compute_next_version: promote alpha to beta" {
  run bump__compute_next_version "1.1.0-alpha.2" '["release/promote"]'
  assert_success
  assert_output "1.1.0-beta.1"
}

@test "bump__compute_next_version: promote beta to rc" {
  run bump__compute_next_version "1.1.0-beta.5" '["release/promote"]'
  assert_success
  assert_output "1.1.0-rc.1"
}

@test "bump__compute_next_version: promote rc to stable" {
  run bump__compute_next_version "1.1.0-rc.3" '["release/promote"]'
  assert_success
  assert_output "1.1.0"
}

@test "bump__compute_next_version: release from dev goes to stable" {
  run bump__compute_next_version "1.1.0-dev.5" '["release/stable"]'
  assert_success
  assert_output "1.1.0"
}

@test "bump__compute_next_version: release from alpha goes to stable" {
  run bump__compute_next_version "2.0.0-alpha.1" '["release/stable"]'
  assert_success
  assert_output "2.0.0"
}

@test "bump__compute_next_version: release from rc goes to stable" {
  run bump__compute_next_version "1.0.1-rc.2" '["release/stable"]'
  assert_success
  assert_output "1.0.1"
}

@test "bump__compute_next_version: stable channel, breaking caps at minor pre-1.0.0" {
  run bump__compute_next_version "0.3.0" '["type/breaking"]' stable
  assert_success
  assert_output "0.4.0"
}

@test "bump__compute_next_version: stable channel, removal caps at minor pre-1.0.0" {
  run bump__compute_next_version "0.1.2" '["type/removal"]' stable
  assert_success
  assert_output "0.2.0"
}

@test "bump__compute_next_version: stable channel, feature is still minor pre-1.0.0" {
  run bump__compute_next_version "0.5.0" '["type/feature"]' stable
  assert_success
  assert_output "0.6.0"
}

@test "bump__compute_next_version: stable channel, fix is still patch pre-1.0.0" {
  run bump__compute_next_version "0.5.1" '["type/fix"]' stable
  assert_success
  assert_output "0.5.2"
}

@test "bump__compute_next_version: retarget respects pre-1.0.0 ceiling" {
  run bump__compute_next_version "0.3.1-beta.2" '["type/breaking"]'
  assert_success
  assert_output "0.4.0-dev.1"
}

@test "bump__compute_next_version: experimental respects pre-1.0.0 ceiling" {
  run bump__compute_next_version "0.3.0" '["type/breaking","release/experimental"]'
  assert_success
  assert_output "0.4.0-dev.1"
}

@test "bump__compute_next_version: release retargets before stripping suffix" {
  run bump__compute_next_version "1.1.0-dev.1" '["type/breaking","release/stable"]'
  assert_success
  assert_output "2.0.0"
}

@test "bump__compute_next_version: promote retargets before promoting channel" {
  run bump__compute_next_version "2.1.0-alpha.1" '["release/promote","type/breaking"]'
  assert_success
  assert_output "3.0.0-alpha.1"
}

@test "bump__compute_next_version: release from rc with breaking retargets" {
  run bump__compute_next_version "1.1.0-rc.2" '["type/breaking","release/stable"]'
  assert_success
  assert_output "2.0.0"
}

@test "bump__compute_next_version: promote with feature on patch target retargets then promotes" {
  run bump__compute_next_version "1.0.1-dev.3" '["type/feature","release/promote"]'
  assert_success
  assert_output "1.1.0-alpha.1"
}

@test "bump__compute_next_version: release with feature on patch target retargets then releases" {
  run bump__compute_next_version "1.0.1-beta.2" '["type/feature","release/stable"]'
  assert_success
  assert_output "1.1.0"
}

@test "bump__compute_next_version: promote without retarget still works normally" {
  run bump__compute_next_version "2.0.0-dev.3" '["type/fix","release/promote"]'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "bump__compute_next_version: release without retarget still works normally" {
  run bump__compute_next_version "2.0.0-beta.1" '["type/fix","release/stable"]'
  assert_success
  assert_output "2.0.0"
}

@test "bump__compute_next_version: pre-1.0.0 retarget + release respects ceiling" {
  run bump__compute_next_version "0.3.1-dev.2" '["type/breaking","release/stable"]'
  assert_success
  assert_output "0.4.0"
}

@test "bump__compute_next_version: rejects contradictory release labels" {
  run bump__compute_next_version "1.0.0" '["release/experimental","release/stable"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "bump__compute_next_version: stable channel, no version-relevant labels defaults to patch" {
  run bump__compute_next_version "1.5.3" '["area/cli","type/docs"]' stable
  assert_success
  assert_output "1.5.4"
}

@test "bump__plan_bump: uses manifest version when it is ahead of git" {
  versions__latest_version() { echo "1.0.0"; }
  stub_manifest "1.1.0"
  __bump__tag_exists() { @false __bump__tag_exists__out; println "$__bump__tag_exists__out"; }

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.1.0"
}

@test "bump__plan_bump: auto bump on a clean version opens the next patch dev series on the dev channel" {
  versions__latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0"
  __bump__tag_exists() { @false __bump__tag_exists__out; println "$__bump__tag_exists__out"; }

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "bump__plan_bump: auto bump on a clean version cuts the next patch on the stable channel" {
  versions__latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0" stable
  __bump__tag_exists() { @false __bump__tag_exists__out; println "$__bump__tag_exists__out"; }

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.0.1"
}

@test "bump__plan_bump: auto bump fails on a channel the manifest may not declare" {
  versions__latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0" rc
  __bump__tag_exists() { @false __bump__tag_exists__out; println "$__bump__tag_exists__out"; }

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_failure
  assert_output --partial "default-channel must be dev or stable, not 'rc'"
}

@test "bump__default_channel: reads the manifest, dev when it is silent" {
  stub_manifest "1.0.0"
  run bump__default_channel
  assert_success
  assert_output "dev"

  manifest__present() { @false __manifest__present__out; println "$__manifest__present__out"; }
  manifest__get() { echo "manifest__get should not be called without a manifest" >&2; return 1; }
  run bump__default_channel
  assert_success
  assert_output "dev"

  stub_manifest "1.0.0" stable
  run bump__default_channel
  assert_success
  assert_output "stable"
}

@test "bump__auto_promote_until: reads the manifest, stable when it is silent or absent" {
  stub_manifest "1.0.0"
  run bump__auto_promote_until
  assert_success
  assert_output "stable"

  manifest__present() { @false __manifest__present__out; println "$__manifest__present__out"; }
  manifest__get() { echo "manifest__get should not be called without a manifest" >&2; return 1; }
  run bump__auto_promote_until
  assert_success
  assert_output "stable"
}

@test "bump__auto_promote_until: reads back every value a repository may declare" {
  for value in false dev alpha beta rc stable; do
    stub_manifest "1.0.0" dev "$value"
    run bump__auto_promote_until
    assert_success
    assert_output "$value"
  done
}

@test "bump__auto_promote_until: refuses a value that names no rung" {
  stub_manifest "1.0.0" dev nightly
  run bump__auto_promote_until
  assert_failure
  assert_output --partial "auto-promote-until must be false, dev, alpha, beta, rc or stable, not 'nightly'"
}

@test "bump__rung_is_automatic: true at the declared rung and below it, false above" {
  stub_manifest "1.0.0" dev beta

  assert_equal "$(bump__rung_is_automatic dev)" true
  assert_equal "$(bump__rung_is_automatic alpha)" true
  assert_equal "$(bump__rung_is_automatic beta)" true
  assert_equal "$(bump__rung_is_automatic rc)" false
  assert_equal "$(bump__rung_is_automatic stable)" false
}

@test "bump__rung_is_automatic: a silent manifest makes every hop the pipeline's, stable included" {
  stub_manifest "1.0.0"

  assert_equal "$(bump__rung_is_automatic alpha)" true
  assert_equal "$(bump__rung_is_automatic stable)" true
}

@test "bump__rung_is_automatic: false makes every hop a person's" {
  stub_manifest "1.0.0" dev false

  assert_equal "$(bump__rung_is_automatic dev)" false
  assert_equal "$(bump__rung_is_automatic alpha)" false
}

@test "bump__rung_is_automatic: false for a word the ladder does not rank" {
  stub_manifest "1.0.0" dev rc

  assert_equal "$(bump__rung_is_automatic nightly)" false
}

@test "__bump__rung_order: dev to stable, and nothing for a word off the ladder" {
  assert_equal "$(__bump__rung_order dev)" 0
  assert_equal "$(__bump__rung_order rc)" 3
  assert_equal "$(__bump__rung_order stable)" 4
  assert_equal "$(__bump__rung_order nightly)" ""
  assert_equal "$(__bump__rung_order false)" ""
}

@test "bump__plan_bump: starts prerelease from requested channel" {
  versions__latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0"
  __bump__tag_exists() { @false __bump__tag_exists__out; println "$__bump__tag_exists__out"; }

  run bump__plan_bump '{"release_type":"","prerelease_type":"dev","release":false}'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "dev-gravity: alpha auto-bump reverts to dev" {
  run bump__compute_next_version "2.0.0-alpha.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "dev-gravity: beta auto-bump reverts to dev" {
  run bump__compute_next_version "1.1.0-beta.1" '["type/fix"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "dev-gravity: rc auto-bump reverts to dev" {
  run bump__compute_next_version "1.0.1-rc.1" '["type/chore"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "dev-gravity: dev auto-bump increments normally" {
  run bump__compute_next_version "1.1.0-dev.5" '["type/fix"]'
  assert_success
  assert_output "1.1.0-dev.6"
}

@test "dev-gravity: stable channel, a clean version auto-bumps the patch" {
  run bump__compute_next_version "1.0.0" '["type/fix"]' stable
  assert_success
  assert_output "1.0.1"
}

@test "dev-gravity: skips existing dev tags when reverting from alpha" {
  local repo
  repo="$(mktemp -d)"
  cd "$repo" || return
  git init -q
  git config user.email "test@test.com"
  git config user.name "Test"
  echo init > f.txt && git add f.txt && git commit -q -m "init"

  git tag -a "v2.0.0-dev.1" -m "dev.1"
  echo a >> f.txt && git add f.txt && git commit -q -m "a"
  git tag -a "v2.0.0-dev.2" -m "dev.2"
  echo b >> f.txt && git add f.txt && git commit -q -m "b"
  git tag -a "v2.0.0-dev.3" -m "dev.3"
  echo c >> f.txt && git add f.txt && git commit -q -m "c"
  git tag -a "v2.0.0-alpha.1" -m "alpha.1"

  run bump__compute_next_version "2.0.0-alpha.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.4"

  rm -rf "$repo"
}

@test "dev-gravity: starts at dev.1 when no prior dev tags exist" {
  local repo
  repo="$(mktemp -d)"
  cd "$repo" || return
  git init -q
  git config user.email "test@test.com"
  git config user.name "Test"
  echo init > f.txt && git add f.txt && git commit -q -m "init"

  git tag -a "v2.0.0-alpha.1" -m "alpha.1"

  run bump__compute_next_version "2.0.0-alpha.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  rm -rf "$repo"
}

@test "bump__plan_bump: dev-gravity reverts alpha to dev" {
  versions__latest_version() { echo "2.0.0-alpha.1"; }
  stub_manifest "2.0.0-alpha.1"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "bump__plan_bump: dev-gravity keeps dev on dev" {
  versions__latest_version() { echo "2.0.0-dev.5"; }
  stub_manifest "2.0.0-dev.5"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "2.0.0-dev.6"
}

@test "bump__plan_bump: --dev from alpha downgrades to dev" {
  versions__latest_version() { echo "2.0.0-alpha.1"; }
  stub_manifest "2.0.0-alpha.1"

  run bump__plan_bump '{"release_type":"","prerelease_type":"dev","release":false}'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "bump__plan_bump: --alpha from beta downgrades to alpha" {
  versions__latest_version() { echo "2.0.0-beta.2"; }
  stub_manifest "2.0.0-beta.2"

  run bump__plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "bump__plan_bump: --alpha from dev upgrades to alpha" {
  versions__latest_version() { echo "2.0.0-dev.5"; }
  stub_manifest "2.0.0-dev.5"

  run bump__plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "bump__plan_bump: --beta from dev upgrades to beta" {
  versions__latest_version() { echo "2.0.0-dev.3"; }
  stub_manifest "2.0.0-dev.3"

  run bump__plan_bump '{"release_type":"","prerelease_type":"beta","release":false}'
  assert_success
  assert_output "2.0.0-beta.1"
}

@test "bump__plan_bump: --rc from alpha upgrades to rc" {
  versions__latest_version() { echo "2.0.0-alpha.2"; }
  stub_manifest "2.0.0-alpha.2"

  run bump__plan_bump '{"release_type":"","prerelease_type":"rc","release":false}'
  assert_success
  assert_output "2.0.0-rc.1"
}

@test "bump__plan_bump: --alpha increments when already on alpha" {
  versions__latest_version() { echo "2.0.0-alpha.2"; }
  stub_manifest "2.0.0-alpha.2"

  run bump__plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.3"
}

@test "retarget + dev gravity: breaking retargets beta to major dev" {
  run bump__compute_next_version "2.0.1-beta.1" '["type/breaking"]'
  assert_success
  assert_output "3.0.0-dev.1"
}

@test "release safety: releasing from dev emits warning" {
  versions__latest_version() { echo "1.0.1-dev.5"; }
  stub_manifest "1.0.1-dev.5"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from dev (below beta confidence)"
  assert_output --partial "1.0.1"
}

@test "release safety: releasing from alpha emits warning" {
  versions__latest_version() { echo "2.0.0-alpha.1"; }
  stub_manifest "2.0.0-alpha.1"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from alpha (below beta confidence)"
}

@test "release safety: releasing from beta does not emit warning" {
  versions__latest_version() { echo "2.0.0-beta.1"; }
  stub_manifest "2.0.0-beta.1"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  refute_output --partial "Warning"
}

@test "release safety: releasing from rc does not emit warning" {
  versions__latest_version() { echo "2.0.0-rc.1"; }
  stub_manifest "2.0.0-rc.1"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  refute_output --partial "Warning"
}

@test "release safety: strict mode errors on below-gate release" {
  versions__latest_version() { echo "1.0.1-dev.5"; }
  stub_manifest "1.0.1-dev.5"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"true"}'
  assert_failure
  assert_output --partial "releasing from dev"
}

@test "release safety: custom gate changes threshold" {
  versions__latest_version() { echo "2.0.0-beta.1"; }
  stub_manifest "2.0.0-beta.1"

  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"rc","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from beta (below rc confidence)"
}

@test "full lifecycle: walk through example flow" {
  # v1.0.0 -> v2.0.0-dev.1 (release/experimental + breaking)
  run bump__compute_next_version "1.0.0" '["type/breaking","release/experimental"]' stable
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.1 -> v2.0.0-dev.2 (auto-bump)
  run bump__compute_next_version "2.0.0-dev.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.2"

  # v2.0.0-dev.2 -> v2.0.0-alpha.1 (manual --alpha, tested via bump__plan_bump)
  versions__latest_version() { echo "2.0.0-dev.2"; }
  stub_manifest "2.0.0-dev.2"
  run bump__plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"

  # v2.0.0-alpha.1 -> v2.0.0-dev.3 (auto-bump reverts to dev)
  run bump__compute_next_version "2.0.0-alpha.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.3 -> v2.0.0-dev.4 (auto-bump stays on dev)
  run bump__compute_next_version "2.0.0-dev.3" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.4"

  # v2.0.0-dev.4 -> v2.0.0-beta.1 (manual --beta)
  versions__latest_version() { echo "2.0.0-dev.4"; }
  stub_manifest "2.0.0-dev.4"
  run bump__plan_bump '{"release_type":"","prerelease_type":"beta","release":false}'
  assert_success
  assert_output "2.0.0-beta.1"

  # v2.0.0-beta.1 -> v2.0.0-dev.5 (auto-bump reverts to dev)
  run bump__compute_next_version "2.0.0-beta.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.5 -> v2.0.0-alpha.2 (manual --alpha, downgrade allowed)
  versions__latest_version() { echo "2.0.0-dev.5"; }
  stub_manifest "2.0.0-dev.5"
  run bump__plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"

  # v2.0.0-rc.1 -> v2.0.0-dev.N+1 (auto-bump reverts)
  run bump__compute_next_version "2.0.0-rc.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.N+1 -> v2.0.0 (manual --release)
  versions__latest_version() { echo "2.0.0-dev.7"; }
  stub_manifest "2.0.0-dev.7"
  run bump__plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "2.0.0"
}

@test "bump__aggregate_code_review_labels: two type/feature code reviews union to one minor bump" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["type/feature","area/cli"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["type/feature"]}]'

  local labels
  labels="$(bump__aggregate_code_review_labels "$mrs")"

  # The union de-dups the repeated type/feature; the bump state machine then
  # collapses N features into a single minor.
  run bump__compute_next_version "1.0.0" "$labels" stable
  assert_success
  assert_output "1.1.0"
}

@test "bump__aggregate_code_review_labels: type/breaking across code reviews yields a major bump" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["type/feature"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["type/breaking"]}]'

  local labels
  labels="$(bump__aggregate_code_review_labels "$mrs")"

  run bump__compute_next_version "1.0.0" "$labels" stable
  assert_success
  assert_output "2.0.0"
}

@test "bump__aggregate_code_review_labels: type/breaking across code reviews caps at minor pre-1.0.0" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["type/feature"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["type/breaking"]}]'

  local labels
  labels="$(bump__aggregate_code_review_labels "$mrs")"

  # Pre-1.0.0 the 0ver ceiling caps a breaking change at a minor bump, so the
  # aggregated type/breaking advances 0.x by a minor -- not a major.
  run bump__compute_next_version "0.3.0" "$labels" stable
  assert_success
  assert_output "0.4.0"
}

@test "bump__aggregate_code_review_labels: repeated release/promote across code reviews does not false-conflict" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["release/promote"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["release/promote"]}]'

  local labels
  labels="$(bump__aggregate_code_review_labels "$mrs")"
  assert_equal "$(json_of "$labels")" '["release/promote"]'

  run bump__validate_release_labels "$labels"
  assert_success
}

@test "bump__aggregate_code_review_labels: two distinct release labels fail bump__validate_release_labels" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["release/promote"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["release/stable"]}]'

  local labels
  labels="$(bump__aggregate_code_review_labels "$mrs")"

  run bump__validate_release_labels "$labels"
  assert_failure
  assert_output --partial "Contradictory"
}

@test "bump__aggregate_code_review_labels: no merged code reviews yields empty labels" {
  run bump__aggregate_code_review_labels '[]'
  assert_success
  assert_struct "[]"
}

# A throwaway repository for the helpers that read real tags.
tagged_repo() {
  TAG_REPO="$(mktemp -d)"
  git -C "$TAG_REPO" init -q
  git -C "$TAG_REPO" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
  for tag in "$@"; do
    git -C "$TAG_REPO" -c user.email=t@t -c user.name=t -c tag.gpgSign=false tag -a -m "$tag" "$tag"
  done
  cd "$TAG_REPO" || return 1
}

@test "__bump__tag_exists: sees a bare tag and a v-prefixed one" {
  tagged_repo "1.0.0" "v1.1.0"

  assert_equal "$(__bump__tag_exists "1.0.0")" true
  assert_equal "$(__bump__tag_exists "1.1.0")" true
  assert_equal "$(__bump__tag_exists "1.2.0")" false
  rm -rf "$TAG_REPO"
}

@test "__bump__tag_exists and __bump__ensure_tag_available: a record's tag off the trunk holds its slot" {
  import "$SHELLOPS_DIR/lib/releases/fixtures.sh"
  releases__fixture_attempt_repo "$BATS_TEST_TMPDIR/attempt" 1.2.0-dev.9 1.2.0-rc.1 >/dev/null
  cd "$BATS_TEST_TMPDIR/attempt" || return

  assert_equal "$(__bump__tag_exists "1.2.0-rc.1")" true
  @obj empty
  run --separate-stderr __bump__ensure_tag_available "1.2.0-rc.1" "$empty"
  assert_output "1.2.0-rc.2"
}

@test "__bump__ensure_tag_available: a counter name the tags already hold cannot advance, since the tags hand out the next" {
  tagged_repo "1.2.0-dev"
  declare_format counter

  @obj empty
  run --separate-stderr __bump__ensure_tag_available "1.2.0-dev" "$empty"
  assert_failure
  assert_equal "$stderr" "$(printf '%s\n' "Tag 1.2.0-dev already exists, advancing..." "ERROR: no name past 1.2.0-dev to advance to: the tags hand out the next")"
  rm -rf "$TAG_REPO"
}

@test "bump__compute_next_version: a version on a tier alone keeps the tier, the count being the tags' to hand out" {
  declare_format counter
  run bump__compute_next_version "0.67.0-dev" '["type/fix"]' dev
  assert_success
  assert_output "0.67.0-dev"

  run bump__compute_next_version "0.67.0-dev" '["type/chore"]' stable
  assert_output "0.67.0-dev"
}

@test "bump__compute_next_version: a level above a tier name's target retargets it, a tier alone at the new base" {
  declare_format counter
  run bump__compute_next_version "0.67.1-dev" '["type/feature"]' dev
  assert_output "0.68.0-dev"

  run bump__compute_next_version "1.2.1-3.alpha" '["type/breaking"]' dev
  assert_output "2.0.0-dev"
}

@test "bump__compute_next_version: release/promote moves a counter name one tier up, as the tier alone" {
  declare_format counter
  run bump__compute_next_version "0.67.0-dev" '["release/promote"]' dev
  assert_output "0.67.0-alpha"

  run bump__compute_next_version "0.67.0-3.alpha" '["release/promote"]' dev
  assert_output "0.67.0-beta"

  run bump__compute_next_version "0.67.0-6.rc" '["release/promote"]' dev
  assert_output "0.67.0"
}

@test "bump__compute_next_version: release/stable on a counter name plans the clean version" {
  declare_format counter
  run bump__compute_next_version "0.67.0-dev" '["release/stable"]' dev
  assert_output "0.67.0"

  run bump__compute_next_version "0.67.0-6.rc" '["release/stable"]' dev
  assert_output "0.67.0"
}

@test "bump__compute_next_version: dev gravity on a counter name is dev alone" {
  declare_format counter
  run bump__compute_next_version "0.67.0-3.alpha" '["type/fix"]' dev
  assert_output "0.67.0-dev"
}

@test "bump__compute_next_version: with the increment format declared, a name moves its own count whatever format it came in" {
  run bump__compute_next_version "0.67.0-dev.3" '["type/fix"]' dev
  assert_output "0.67.0-dev.4"

  run bump__compute_next_version "0.67.0-dev.3" '["release/promote"]' dev
  assert_output "0.67.0-alpha.1"

  run bump__compute_next_version "0.67.0-3.alpha" '["release/promote"]' dev
  assert_output "0.67.0-beta.1"
}

@test "bump__compute_next_version: with the counter format declared, a name in the increment format moves to the tier alone" {
  declare_format counter
  run bump__compute_next_version "0.67.0-dev.3" '["type/fix"]' dev
  assert_output "0.67.0-dev"

  run bump__compute_next_version "0.67.0-alpha.2" '["release/promote"]' dev
  assert_output "0.67.0-beta"
}

@test "bump__compute_next_version: a manifest declaring a format no plugin spells fails the plan" {
  declare_format tier
  run bump__compute_next_version "0.67.0-dev.3" '["type/fix"]' dev
  assert_failure
  assert_output --partial "Unknown version_format: tier"
}

@test "__bump__with_tier: opens the tier as the declared format spells it, whatever format the version came in" {
  assert_equal "$(versions__format_version "$(__bump__with_tier "$(versions__parse_version 0.63.4)" dev)")" "0.63.4-dev.1"
  assert_equal "$(versions__format_version "$(__bump__with_tier "$(versions__parse_version 0.63.4-dev.3)" alpha)")" "0.63.4-alpha.1"
  assert_equal "$(versions__format_version "$(__bump__with_tier "$(versions__parse_version 0.63.4-3.dev)" alpha)")" "0.63.4-alpha.1"

  declare_format counter
  assert_equal "$(versions__format_version "$(__bump__with_tier "$(versions__parse_version 0.63.4)" dev)")" "0.63.4-dev"
  assert_equal "$(versions__format_version "$(__bump__with_tier "$(versions__parse_version 0.63.4-dev.3)" alpha)")" "0.63.4-alpha"
  assert_equal "$(versions__format_version "$(__bump__with_tier "$(versions__parse_version 0.63.4-3.dev)" alpha)")" "0.63.4-alpha"
}

@test "__bump__move_on_tier: one count on in the increment format, the tier alone in the counter format" {
  assert_equal "$(versions__format_version "$(__bump__move_on_tier "$(versions__parse_version 2.0.0-alpha.2)")")" "2.0.0-alpha.3"
  assert_equal "$(versions__format_version "$(__bump__move_on_tier "$(versions__parse_version 2.0.0-3.alpha)")")" "2.0.0-alpha.4"

  declare_format counter
  assert_equal "$(versions__format_version "$(__bump__move_on_tier "$(versions__parse_version 2.0.0-alpha.2)")")" "2.0.0-alpha"
  assert_equal "$(versions__format_version "$(__bump__move_on_tier "$(versions__parse_version 2.0.0-3.alpha)")")" "2.0.0-alpha"
}

@test "bump__plan_bump: a manifest on a tier alone outranks the version's counter tags and is kept as it is" {
  tagged_repo "0.67.0-1.dev" "0.67.0-2.dev"
  stub_manifest "0.67.0-dev"
  declare_format counter

  run --separate-stderr bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "0.67.0-dev"
  rm -rf "$TAG_REPO"
}

@test "bump__plan_bump: a flagless bump from a counter tag ahead of the manifest is dev alone" {
  tagged_repo "0.67.1-1.dev"
  stub_manifest "0.67.0-dev"
  declare_format counter

  run --separate-stderr bump__plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "0.67.1-dev"

  run --separate-stderr bump__plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_output "0.67.1-alpha"
  rm -rf "$TAG_REPO"
}

@test "bump__version_at_level: the clean version the labels earn over a stable, capped at minor below 1.0.0" {
  run bump__version_at_level 0.65.0 '["type/feature","type/fix"]'
  assert_output "0.66.0"
  run bump__version_at_level 0.65.0 '["type/breaking"]'
  assert_output "0.66.0"
  run bump__version_at_level 1.2.3 '["type/breaking"]'
  assert_output "2.0.0"
  run bump__version_at_level 0.65.0 '[]'
  assert_output "0.65.1"
  run bump__version_at_level 0.65.0-6.rc '["type/fix"]'
  assert_output "0.65.1"

  run bump__version_at_level nightly '[]'
  assert_failure
}
