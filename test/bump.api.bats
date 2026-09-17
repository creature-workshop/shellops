#!/usr/bin/env bats
# Tests stub library functions (latest_version, manifest_get, ...) so the
# unit under test runs in isolation. shellcheck sees those overrides as
# unreachable; disable SC2317 for the whole file rather than per stub.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/bump/api.sh"
}

# The manifest as plan_bump reads it: latest at $1, default-channel $2,
# auto-promote-until $3, the first two defaulting to dev and the last to
# stable, as a silent manifest does.
stub_manifest() {
  STUB_LATEST="$1"
  STUB_CHANNEL="${2:-dev}"
  STUB_UNTIL="${3:-stable}"
  manifest_present() { @true; }
  manifest_get() {
    case "$1" in
      latest) echo "$STUB_LATEST" ;;
      default_channel) echo "$STUB_CHANNEL" ;;
      auto_promote_until) echo "$STUB_UNTIL" ;;
    esac
  }
}

@test "validate_meta_labels: passes with no meta labels" {
  run validate_meta_labels '["type/feature","area/cli"]'
  assert_success
}

@test "validate_meta_labels: passes with single meta label" {
  run validate_meta_labels '["type/feature","meta/experimental"]'
  assert_success
}

@test "validate_meta_labels: rejects experimental + release" {
  run validate_meta_labels '["type/feature","meta/experimental","meta/release"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "validate_meta_labels: rejects promote + experimental" {
  run validate_meta_labels '["meta/promote","meta/experimental"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "validate_meta_labels: rejects all three meta labels" {
  run validate_meta_labels '["meta/experimental","meta/promote","meta/release"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "compute_next_version: stable channel, patch bump from fix label" {
  run compute_next_version "1.0.0" '["type/fix"]' stable
  assert_success
  assert_output "1.0.1"
}

@test "compute_next_version: stable channel, minor bump from feature label" {
  run compute_next_version "1.0.0" '["type/feature"]' stable
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: stable channel, minor bump from area/new label" {
  run compute_next_version "1.0.0" '["area/new"]' stable
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: area/new retargets patch to minor (preserves prerelease)" {
  run compute_next_version "1.0.1-beta.3" '["area/new"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "compute_next_version: stable channel, major bump from breaking label" {
  run compute_next_version "1.0.0" '["crit/breaking"]' stable
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: stable channel, major bump from removal label" {
  run compute_next_version "1.0.0" '["crit/removal"]' stable
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: stable channel, breaking wins over feature" {
  run compute_next_version "1.0.0" '["type/feature","crit/breaking"]' stable
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: stable channel, ops labels default to patch" {
  run compute_next_version "1.0.0" '["ops/chore"]' stable
  assert_success
  assert_output "1.0.1"
}

@test "compute_next_version: stable channel, patch from existing non-zero patch" {
  run compute_next_version "2.3.5" '["type/fix"]' stable
  assert_success
  assert_output "2.3.6"
}

@test "compute_next_version: dev channel, a fix opens the next patch dev series" {
  run compute_next_version "0.63.3" '["type/fix"]' dev
  assert_success
  assert_output "0.63.4-dev.1"
}

@test "compute_next_version: dev channel, a feature opens the next minor dev series" {
  run compute_next_version "0.63.3" '["type/feature"]' dev
  assert_success
  assert_output "0.64.0-dev.1"
}

@test "compute_next_version: dev channel, breaking opens the next major dev series" {
  run compute_next_version "1.2.3" '["crit/breaking"]' dev
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: dev channel, labels naming no level open a patch dev series" {
  run compute_next_version "1.5.3" '["area/cli","ops/docs"]' dev
  assert_success
  assert_output "1.5.4-dev.1"
}

@test "compute_next_version: dev channel, breaking respects the pre-1.0.0 ceiling" {
  run compute_next_version "0.3.0" '["crit/breaking"]' dev
  assert_success
  assert_output "0.4.0-dev.1"
}

@test "compute_next_version: an omitted channel reads as dev" {
  run compute_next_version "1.0.0" '["type/fix"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "compute_next_version: an empty channel reads as dev" {
  run compute_next_version "1.0.0" '["type/fix"]' ""
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "compute_next_version: dev channel, meta/release on a clean version plans the clean version" {
  run compute_next_version "0.63.3" '["type/feature","meta/release"]' dev
  assert_success
  assert_output "0.64.0"
}

@test "compute_next_version: dev channel, meta/promote on a clean version opens the dev series" {
  run compute_next_version "0.63.3" '["type/fix","meta/promote"]' dev
  assert_success
  assert_output "0.63.4-dev.1"
}

@test "compute_next_version: dev channel, meta/experimental plans the same dev series" {
  run compute_next_version "1.0.0" '["type/feature","meta/experimental"]' dev
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "compute_next_version: a prerelease plans the same on either channel" {
  run compute_next_version "1.1.0-dev.1" '["type/fix"]' stable
  assert_success
  assert_output "1.1.0-dev.2"

  run compute_next_version "1.1.0-dev.3" '["meta/promote"]' stable
  assert_success
  assert_output "1.1.0-alpha.1"

  run compute_next_version "1.1.0-rc.3" '["meta/release"]' dev
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: rejects a channel that is neither dev nor stable" {
  run compute_next_version "1.0.0" '["type/fix"]' beta
  assert_failure
  assert_output --partial "default-channel must be dev or stable, not 'beta'"
}

@test "compute_next_version: stable channel, experimental starts dev.1 at inferred level" {
  run compute_next_version "1.0.0" '["type/feature","meta/experimental"]' stable
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "compute_next_version: experimental starts dev.1 at inferred level" {
  run compute_next_version "1.0.0" '["type/feature","meta/experimental"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "compute_next_version: experimental with breaking starts major dev" {
  run compute_next_version "1.0.0" '["crit/breaking","meta/experimental"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: experimental with fix starts patch dev" {
  run compute_next_version "1.0.0" '["type/fix","meta/experimental"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "compute_next_version: increments dev counter" {
  run compute_next_version "1.1.0-dev.1" '["type/fix"]'
  assert_success
  assert_output "1.1.0-dev.2"
}

@test "compute_next_version: dev-gravity reverts alpha to dev" {
  run compute_next_version "2.0.0-alpha.3" '["type/feature"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: dev-gravity reverts rc to dev" {
  run compute_next_version "1.0.1-rc.1" '["type/fix"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "compute_next_version: retargets patch to minor on feature label" {
  run compute_next_version "1.0.1-beta.3" '["type/feature"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "compute_next_version: retargets patch to major on breaking label" {
  run compute_next_version "1.0.1-beta.3" '["crit/breaking"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: retargets minor to major on breaking label" {
  run compute_next_version "1.1.0-dev.2" '["crit/breaking"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: no retarget when bump level matches target" {
  run compute_next_version "1.1.0-dev.2" '["type/feature"]'
  assert_success
  assert_output "1.1.0-dev.3"
}

@test "compute_next_version: promote dev to alpha" {
  run compute_next_version "1.1.0-dev.3" '["meta/promote"]'
  assert_success
  assert_output "1.1.0-alpha.1"
}

@test "compute_next_version: promote alpha to beta" {
  run compute_next_version "1.1.0-alpha.2" '["meta/promote"]'
  assert_success
  assert_output "1.1.0-beta.1"
}

@test "compute_next_version: promote beta to rc" {
  run compute_next_version "1.1.0-beta.5" '["meta/promote"]'
  assert_success
  assert_output "1.1.0-rc.1"
}

@test "compute_next_version: promote rc to stable" {
  run compute_next_version "1.1.0-rc.3" '["meta/promote"]'
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: release from dev goes to stable" {
  run compute_next_version "1.1.0-dev.5" '["meta/release"]'
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: release from alpha goes to stable" {
  run compute_next_version "2.0.0-alpha.1" '["meta/release"]'
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: release from rc goes to stable" {
  run compute_next_version "1.0.1-rc.2" '["meta/release"]'
  assert_success
  assert_output "1.0.1"
}

@test "compute_next_version: stable channel, breaking caps at minor pre-1.0.0" {
  run compute_next_version "0.3.0" '["crit/breaking"]' stable
  assert_success
  assert_output "0.4.0"
}

@test "compute_next_version: stable channel, removal caps at minor pre-1.0.0" {
  run compute_next_version "0.1.2" '["crit/removal"]' stable
  assert_success
  assert_output "0.2.0"
}

@test "compute_next_version: stable channel, feature is still minor pre-1.0.0" {
  run compute_next_version "0.5.0" '["type/feature"]' stable
  assert_success
  assert_output "0.6.0"
}

@test "compute_next_version: stable channel, fix is still patch pre-1.0.0" {
  run compute_next_version "0.5.1" '["type/fix"]' stable
  assert_success
  assert_output "0.5.2"
}

@test "compute_next_version: retarget respects pre-1.0.0 ceiling" {
  run compute_next_version "0.3.1-beta.2" '["crit/breaking"]'
  assert_success
  assert_output "0.4.0-dev.1"
}

@test "compute_next_version: experimental respects pre-1.0.0 ceiling" {
  run compute_next_version "0.3.0" '["crit/breaking","meta/experimental"]'
  assert_success
  assert_output "0.4.0-dev.1"
}

@test "compute_next_version: release retargets before stripping suffix" {
  run compute_next_version "1.1.0-dev.1" '["crit/breaking","meta/release"]'
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: promote retargets before promoting channel" {
  run compute_next_version "2.1.0-alpha.1" '["meta/promote","crit/breaking"]'
  assert_success
  assert_output "3.0.0-alpha.1"
}

@test "compute_next_version: release from rc with breaking retargets" {
  run compute_next_version "1.1.0-rc.2" '["crit/breaking","meta/release"]'
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: promote with feature on patch target retargets then promotes" {
  run compute_next_version "1.0.1-dev.3" '["type/feature","meta/promote"]'
  assert_success
  assert_output "1.1.0-alpha.1"
}

@test "compute_next_version: release with feature on patch target retargets then releases" {
  run compute_next_version "1.0.1-beta.2" '["type/feature","meta/release"]'
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: promote without retarget still works normally" {
  run compute_next_version "2.0.0-dev.3" '["type/fix","meta/promote"]'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "compute_next_version: release without retarget still works normally" {
  run compute_next_version "2.0.0-beta.1" '["type/fix","meta/release"]'
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: pre-1.0.0 retarget + release respects ceiling" {
  run compute_next_version "0.3.1-dev.2" '["crit/breaking","meta/release"]'
  assert_success
  assert_output "0.4.0"
}

@test "compute_next_version: rejects contradictory meta labels" {
  run compute_next_version "1.0.0" '["meta/experimental","meta/release"]'
  assert_failure
  assert_output --partial "Contradictory"
}

@test "compute_next_version: stable channel, no version-relevant labels defaults to patch" {
  run compute_next_version "1.5.3" '["area/cli","ops/docs"]' stable
  assert_success
  assert_output "1.5.4"
}

@test "plan_bump: uses manifest version when it is ahead of git" {
  latest_version() { echo "1.0.0"; }
  stub_manifest "1.1.0"
  __bump_api__tag_exists() { @false; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.1.0"
}

@test "plan_bump: auto bump on a clean version opens the next patch dev series on the dev channel" {
  latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0"
  __bump_api__tag_exists() { @false; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "plan_bump: auto bump on a clean version cuts the next patch on the stable channel" {
  latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0" stable
  __bump_api__tag_exists() { @false; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.0.1"
}

@test "plan_bump: auto bump fails on a channel the manifest may not declare" {
  latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0" rc
  __bump_api__tag_exists() { @false; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_failure
  assert_output --partial "default-channel must be dev or stable, not 'rc'"
}

@test "default_channel: reads the manifest, dev when it is silent" {
  stub_manifest "1.0.0"
  run default_channel
  assert_success
  assert_output "dev"

  manifest_present() { @false; }
  manifest_get() { echo "manifest_get should not be called without a manifest" >&2; return 1; }
  run default_channel
  assert_success
  assert_output "dev"

  stub_manifest "1.0.0" stable
  run default_channel
  assert_success
  assert_output "stable"
}

@test "auto_promote_until: reads the manifest, stable when it is silent or absent" {
  stub_manifest "1.0.0"
  run auto_promote_until
  assert_success
  assert_output "stable"

  manifest_present() { @false; }
  manifest_get() { echo "manifest_get should not be called without a manifest" >&2; return 1; }
  run auto_promote_until
  assert_success
  assert_output "stable"
}

@test "auto_promote_until: reads back every value a repository may declare" {
  for value in false dev alpha beta rc stable; do
    stub_manifest "1.0.0" dev "$value"
    run auto_promote_until
    assert_success
    assert_output "$value"
  done
}

@test "auto_promote_until: refuses a value that names no rung" {
  stub_manifest "1.0.0" dev nightly
  run auto_promote_until
  assert_failure
  assert_output --partial "auto-promote-until must be false, dev, alpha, beta, rc or stable, not 'nightly'"
}

@test "rung_is_automatic: true at the declared rung and below it, false above" {
  stub_manifest "1.0.0" dev beta

  assert_equal "$(rung_is_automatic dev)" true
  assert_equal "$(rung_is_automatic alpha)" true
  assert_equal "$(rung_is_automatic beta)" true
  assert_equal "$(rung_is_automatic rc)" false
  assert_equal "$(rung_is_automatic stable)" false
}

@test "rung_is_automatic: a silent manifest makes every hop the pipeline's, stable included" {
  stub_manifest "1.0.0"

  assert_equal "$(rung_is_automatic alpha)" true
  assert_equal "$(rung_is_automatic stable)" true
}

@test "rung_is_automatic: false makes every hop a person's" {
  stub_manifest "1.0.0" dev false

  assert_equal "$(rung_is_automatic dev)" false
  assert_equal "$(rung_is_automatic alpha)" false
}

@test "rung_is_automatic: false for a word the ladder does not rank" {
  stub_manifest "1.0.0" dev rc

  assert_equal "$(rung_is_automatic nightly)" false
}

@test "__bump_api__rung_order: dev to stable, and nothing for a word off the ladder" {
  assert_equal "$(__bump_api__rung_order dev)" 0
  assert_equal "$(__bump_api__rung_order rc)" 3
  assert_equal "$(__bump_api__rung_order stable)" 4
  assert_equal "$(__bump_api__rung_order nightly)" ""
  assert_equal "$(__bump_api__rung_order false)" ""
}

@test "plan_bump: starts prerelease from requested channel" {
  latest_version() { echo "1.0.0"; }
  stub_manifest "1.0.0"
  __bump_api__tag_exists() { @false; }

  run plan_bump '{"release_type":"","prerelease_type":"dev","release":false}'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "dev-gravity: alpha auto-bump reverts to dev" {
  run compute_next_version "2.0.0-alpha.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "dev-gravity: beta auto-bump reverts to dev" {
  run compute_next_version "1.1.0-beta.1" '["type/fix"]'
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "dev-gravity: rc auto-bump reverts to dev" {
  run compute_next_version "1.0.1-rc.1" '["ops/chore"]'
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "dev-gravity: dev auto-bump increments normally" {
  run compute_next_version "1.1.0-dev.5" '["type/fix"]'
  assert_success
  assert_output "1.1.0-dev.6"
}

@test "dev-gravity: stable channel, a clean version auto-bumps the patch" {
  run compute_next_version "1.0.0" '["type/fix"]' stable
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

  run compute_next_version "2.0.0-alpha.1" '["type/fix"]'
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

  run compute_next_version "2.0.0-alpha.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  rm -rf "$repo"
}

@test "plan_bump: dev-gravity reverts alpha to dev" {
  latest_version() { echo "2.0.0-alpha.1"; }
  stub_manifest "2.0.0-alpha.1"

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "plan_bump: dev-gravity keeps dev on dev" {
  latest_version() { echo "2.0.0-dev.5"; }
  stub_manifest "2.0.0-dev.5"

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "2.0.0-dev.6"
}

@test "plan_bump: --dev from alpha downgrades to dev" {
  latest_version() { echo "2.0.0-alpha.1"; }
  stub_manifest "2.0.0-alpha.1"

  run plan_bump '{"release_type":"","prerelease_type":"dev","release":false}'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "plan_bump: --alpha from beta downgrades to alpha" {
  latest_version() { echo "2.0.0-beta.2"; }
  stub_manifest "2.0.0-beta.2"

  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "plan_bump: --alpha from dev upgrades to alpha" {
  latest_version() { echo "2.0.0-dev.5"; }
  stub_manifest "2.0.0-dev.5"

  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "plan_bump: --beta from dev upgrades to beta" {
  latest_version() { echo "2.0.0-dev.3"; }
  stub_manifest "2.0.0-dev.3"

  run plan_bump '{"release_type":"","prerelease_type":"beta","release":false}'
  assert_success
  assert_output "2.0.0-beta.1"
}

@test "plan_bump: --rc from alpha upgrades to rc" {
  latest_version() { echo "2.0.0-alpha.2"; }
  stub_manifest "2.0.0-alpha.2"

  run plan_bump '{"release_type":"","prerelease_type":"rc","release":false}'
  assert_success
  assert_output "2.0.0-rc.1"
}

@test "plan_bump: --alpha increments when already on alpha" {
  latest_version() { echo "2.0.0-alpha.2"; }
  stub_manifest "2.0.0-alpha.2"

  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.3"
}

@test "retarget + dev gravity: breaking retargets beta to major dev" {
  run compute_next_version "2.0.1-beta.1" '["crit/breaking"]'
  assert_success
  assert_output "3.0.0-dev.1"
}

@test "release safety: releasing from dev emits warning" {
  latest_version() { echo "1.0.1-dev.5"; }
  stub_manifest "1.0.1-dev.5"

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from dev (below beta confidence)"
  assert_output --partial "1.0.1"
}

@test "release safety: releasing from alpha emits warning" {
  latest_version() { echo "2.0.0-alpha.1"; }
  stub_manifest "2.0.0-alpha.1"

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from alpha (below beta confidence)"
}

@test "release safety: releasing from beta does not emit warning" {
  latest_version() { echo "2.0.0-beta.1"; }
  stub_manifest "2.0.0-beta.1"

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  refute_output --partial "Warning"
}

@test "release safety: releasing from rc does not emit warning" {
  latest_version() { echo "2.0.0-rc.1"; }
  stub_manifest "2.0.0-rc.1"

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  refute_output --partial "Warning"
}

@test "release safety: strict mode errors on below-gate release" {
  latest_version() { echo "1.0.1-dev.5"; }
  stub_manifest "1.0.1-dev.5"

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"true"}'
  assert_failure
  assert_output --partial "releasing from dev"
}

@test "release safety: custom gate changes threshold" {
  latest_version() { echo "2.0.0-beta.1"; }
  stub_manifest "2.0.0-beta.1"

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"rc","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from beta (below rc confidence)"
}

@test "full lifecycle: walk through example flow" {
  # v1.0.0 -> v2.0.0-dev.1 (meta/experimental + breaking)
  run compute_next_version "1.0.0" '["crit/breaking","meta/experimental"]' stable
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.1 -> v2.0.0-dev.2 (auto-bump)
  run compute_next_version "2.0.0-dev.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.2"

  # v2.0.0-dev.2 -> v2.0.0-alpha.1 (manual --alpha, tested via plan_bump)
  latest_version() { echo "2.0.0-dev.2"; }
  stub_manifest "2.0.0-dev.2"
  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"

  # v2.0.0-alpha.1 -> v2.0.0-dev.3 (auto-bump reverts to dev)
  run compute_next_version "2.0.0-alpha.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.3 -> v2.0.0-dev.4 (auto-bump stays on dev)
  run compute_next_version "2.0.0-dev.3" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.4"

  # v2.0.0-dev.4 -> v2.0.0-beta.1 (manual --beta)
  latest_version() { echo "2.0.0-dev.4"; }
  stub_manifest "2.0.0-dev.4"
  run plan_bump '{"release_type":"","prerelease_type":"beta","release":false}'
  assert_success
  assert_output "2.0.0-beta.1"

  # v2.0.0-beta.1 -> v2.0.0-dev.5 (auto-bump reverts to dev)
  run compute_next_version "2.0.0-beta.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.5 -> v2.0.0-alpha.2 (manual --alpha, downgrade allowed)
  latest_version() { echo "2.0.0-dev.5"; }
  stub_manifest "2.0.0-dev.5"
  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"

  # v2.0.0-rc.1 -> v2.0.0-dev.N+1 (auto-bump reverts)
  run compute_next_version "2.0.0-rc.1" '["type/fix"]'
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.N+1 -> v2.0.0 (manual --release)
  latest_version() { echo "2.0.0-dev.7"; }
  stub_manifest "2.0.0-dev.7"
  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "2.0.0"
}

@test "aggregate_code_review_labels: two type/feature code reviews union to one minor bump" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["type/feature","area/cli"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["type/feature"]}]'

  local labels
  labels="$(aggregate_code_review_labels "$mrs")"

  # The union de-dups the repeated type/feature; the bump state machine then
  # collapses N features into a single minor.
  run compute_next_version "1.0.0" "$labels" stable
  assert_success
  assert_output "1.1.0"
}

@test "aggregate_code_review_labels: crit/breaking across code reviews yields a major bump" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["type/feature"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["crit/breaking"]}]'

  local labels
  labels="$(aggregate_code_review_labels "$mrs")"

  run compute_next_version "1.0.0" "$labels" stable
  assert_success
  assert_output "2.0.0"
}

@test "aggregate_code_review_labels: crit/breaking across code reviews caps at minor pre-1.0.0" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["type/feature"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["crit/breaking"]}]'

  local labels
  labels="$(aggregate_code_review_labels "$mrs")"

  # Pre-1.0.0 the 0ver ceiling caps a breaking change at a minor bump, so the
  # aggregated crit/breaking advances 0.x by a minor -- not a major.
  run compute_next_version "0.3.0" "$labels" stable
  assert_success
  assert_output "0.4.0"
}

@test "aggregate_code_review_labels: repeated meta/promote across code reviews does not false-conflict" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["meta/promote"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["meta/promote"]}]'

  local labels
  labels="$(aggregate_code_review_labels "$mrs")"
  assert_equal "$labels" '["meta/promote"]'

  run validate_meta_labels "$labels"
  assert_success
}

@test "aggregate_code_review_labels: two distinct meta labels fail validate_meta_labels" {
  local mrs
  mrs='[{"iid":1,"merged_at":"2026-01-01T00:00:00Z","labels":["meta/promote"]},{"iid":2,"merged_at":"2026-01-02T00:00:00Z","labels":["meta/release"]}]'

  local labels
  labels="$(aggregate_code_review_labels "$mrs")"

  run validate_meta_labels "$labels"
  assert_failure
  assert_output --partial "Contradictory"
}

@test "aggregate_code_review_labels: no merged code reviews yields empty labels" {
  run aggregate_code_review_labels '[]'
  assert_success
  assert_output "[]"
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

@test "__bump_api__tag_exists: sees a bare tag and a v-prefixed one" {
  tagged_repo "1.0.0" "v1.1.0"

  assert_equal "$(__bump_api__tag_exists "1.0.0")" true
  assert_equal "$(__bump_api__tag_exists "1.1.0")" true
  assert_equal "$(__bump_api__tag_exists "1.2.0")" false
  rm -rf "$TAG_REPO"
}

@test "__bump_api__next_dev_inc: counts dev tags in either form" {
  tagged_repo "v1.2.0-dev.1" "1.2.0-dev.2" "v1.2.0-dev.3"

  run __bump_api__next_dev_inc 1 2 0
  assert_output "4"
  rm -rf "$TAG_REPO"
}
