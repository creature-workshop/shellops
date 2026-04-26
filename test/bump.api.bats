#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/bump.api.sh"
}

# ==========================================================================
# validate_meta_labels
# ==========================================================================

@test "validate_meta_labels: passes with no meta labels" {
  run validate_meta_labels "type/feature,area/cli"
  assert_success
}

@test "validate_meta_labels: passes with single meta label" {
  run validate_meta_labels "type/feature,meta/experimental"
  assert_success
}

@test "validate_meta_labels: rejects experimental + release" {
  run validate_meta_labels "type/feature,meta/experimental,meta/release"
  assert_failure
  assert_output --partial "Contradictory"
}

@test "validate_meta_labels: rejects promote + experimental" {
  run validate_meta_labels "meta/promote,meta/experimental"
  assert_failure
  assert_output --partial "Contradictory"
}

@test "validate_meta_labels: rejects all three meta labels" {
  run validate_meta_labels "meta/experimental,meta/promote,meta/release"
  assert_failure
  assert_output --partial "Contradictory"
}

# ==========================================================================
# release -> release (default path)
# ==========================================================================

@test "compute_next_version: patch bump from fix label" {
  run compute_next_version "1.0.0" "type/fix"
  assert_success
  assert_output "1.0.1"
}

@test "compute_next_version: minor bump from feature label" {
  run compute_next_version "1.0.0" "type/feature"
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: major bump from breaking label" {
  run compute_next_version "1.0.0" "crit/breaking"
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: major bump from removal label" {
  run compute_next_version "1.0.0" "crit/removal"
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: breaking wins over feature" {
  run compute_next_version "1.0.0" "type/feature,crit/breaking"
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: ops labels default to patch" {
  run compute_next_version "1.0.0" "ops/chore"
  assert_success
  assert_output "1.0.1"
}

@test "compute_next_version: patch from existing non-zero patch" {
  run compute_next_version "2.3.5" "type/fix"
  assert_success
  assert_output "2.3.6"
}

# ==========================================================================
# release -> prerelease (meta/experimental)
# ==========================================================================

@test "compute_next_version: experimental starts dev.1 at inferred level" {
  run compute_next_version "1.0.0" "type/feature,meta/experimental"
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "compute_next_version: experimental with breaking starts major dev" {
  run compute_next_version "1.0.0" "crit/breaking,meta/experimental"
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: experimental with fix starts patch dev" {
  run compute_next_version "1.0.0" "type/fix,meta/experimental"
  assert_success
  assert_output "1.0.1-dev.1"
}

# ==========================================================================
# prerelease -> prerelease (default: increment counter)
# ==========================================================================

@test "compute_next_version: increments dev counter" {
  run compute_next_version "1.1.0-dev.1" "type/fix"
  assert_success
  assert_output "1.1.0-dev.2"
}

@test "compute_next_version: increments alpha counter" {
  run compute_next_version "2.0.0-alpha.3" "type/feature"
  assert_success
  assert_output "2.0.0-alpha.4"
}

@test "compute_next_version: increments rc counter" {
  run compute_next_version "1.0.1-rc.1" "type/fix"
  assert_success
  assert_output "1.0.1-rc.2"
}

# ==========================================================================
# prerelease -> prerelease (retarget)
# ==========================================================================

@test "compute_next_version: retargets patch to minor on feature label" {
  run compute_next_version "1.0.1-beta.3" "type/feature"
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "compute_next_version: retargets patch to major on breaking label" {
  run compute_next_version "1.0.1-beta.3" "crit/breaking"
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: retargets minor to major on breaking label" {
  run compute_next_version "1.1.0-dev.2" "crit/breaking"
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: no retarget when bump level matches target" {
  run compute_next_version "1.1.0-dev.2" "type/feature"
  assert_success
  assert_output "1.1.0-dev.3"
}

# ==========================================================================
# prerelease channel promotion (meta/promote)
# ==========================================================================

@test "compute_next_version: promote dev to alpha" {
  run compute_next_version "1.1.0-dev.3" "meta/promote"
  assert_success
  assert_output "1.1.0-alpha.1"
}

@test "compute_next_version: promote alpha to beta" {
  run compute_next_version "1.1.0-alpha.2" "meta/promote"
  assert_success
  assert_output "1.1.0-beta.1"
}

@test "compute_next_version: promote beta to rc" {
  run compute_next_version "1.1.0-beta.5" "meta/promote"
  assert_success
  assert_output "1.1.0-rc.1"
}

@test "compute_next_version: promote rc to stable" {
  run compute_next_version "1.1.0-rc.3" "meta/promote"
  assert_success
  assert_output "1.1.0"
}

# ==========================================================================
# prerelease -> stable (meta/release)
# ==========================================================================

@test "compute_next_version: release from dev goes to stable" {
  run compute_next_version "1.1.0-dev.5" "meta/release"
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: release from alpha goes to stable" {
  run compute_next_version "2.0.0-alpha.1" "meta/release"
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: release from rc goes to stable" {
  run compute_next_version "1.0.1-rc.2" "meta/release"
  assert_success
  assert_output "1.0.1"
}

# ==========================================================================
# pre-1.0.0 bump ceiling
# ==========================================================================

@test "compute_next_version: breaking caps at minor pre-1.0.0" {
  run compute_next_version "0.3.0" "crit/breaking"
  assert_success
  assert_output "0.4.0"
}

@test "compute_next_version: removal caps at minor pre-1.0.0" {
  run compute_next_version "0.1.2" "crit/removal"
  assert_success
  assert_output "0.2.0"
}

@test "compute_next_version: feature is still minor pre-1.0.0" {
  run compute_next_version "0.5.0" "type/feature"
  assert_success
  assert_output "0.6.0"
}

@test "compute_next_version: fix is still patch pre-1.0.0" {
  run compute_next_version "0.5.1" "type/fix"
  assert_success
  assert_output "0.5.2"
}

@test "compute_next_version: retarget respects pre-1.0.0 ceiling" {
  run compute_next_version "0.3.1-beta.2" "crit/breaking"
  assert_success
  assert_output "0.4.0-dev.1"
}

@test "compute_next_version: experimental respects pre-1.0.0 ceiling" {
  run compute_next_version "0.3.0" "crit/breaking,meta/experimental"
  assert_success
  assert_output "0.4.0-dev.1"
}

# ==========================================================================
# meta + retarget interaction
# ==========================================================================

@test "compute_next_version: release retargets before stripping suffix" {
  run compute_next_version "1.1.0-dev.1" "crit/breaking,meta/release"
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: promote retargets before promoting channel" {
  run compute_next_version "2.1.0-alpha.1" "meta/promote,crit/breaking"
  assert_success
  assert_output "3.0.0-alpha.1"
}

@test "compute_next_version: release from rc with breaking retargets" {
  run compute_next_version "1.1.0-rc.2" "crit/breaking,meta/release"
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: promote with feature on patch target retargets then promotes" {
  run compute_next_version "1.0.1-dev.3" "type/feature,meta/promote"
  assert_success
  assert_output "1.1.0-alpha.1"
}

@test "compute_next_version: release with feature on patch target retargets then releases" {
  run compute_next_version "1.0.1-beta.2" "type/feature,meta/release"
  assert_success
  assert_output "1.1.0"
}

@test "compute_next_version: promote without retarget still works normally" {
  run compute_next_version "2.0.0-dev.3" "type/fix,meta/promote"
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "compute_next_version: release without retarget still works normally" {
  run compute_next_version "2.0.0-beta.1" "type/fix,meta/release"
  assert_success
  assert_output "2.0.0"
}

@test "compute_next_version: pre-1.0.0 retarget + release respects ceiling" {
  run compute_next_version "0.3.1-dev.2" "crit/breaking,meta/release"
  assert_success
  assert_output "0.4.0"
}

# ==========================================================================
# Edge cases
# ==========================================================================

@test "compute_next_version: rejects contradictory meta labels" {
  run compute_next_version "1.0.0" "meta/experimental,meta/release"
  assert_failure
  assert_output --partial "Contradictory"
}

@test "compute_next_version: no version-relevant labels defaults to patch" {
  run compute_next_version "1.5.3" "area/cli,ops/docs"
  assert_success
  assert_output "1.5.4"
}

# ==========================================================================
# plan_bump: git-bump planning
# ==========================================================================

@test "plan_bump: uses manifest version when it is ahead of git" {
  # shellcheck disable=SC2317
  latest_version() { echo "1.0.0"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "1.1.0"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.1.0"
}

@test "plan_bump: auto bumps git latest when manifest is not ahead" {
  # shellcheck disable=SC2317
  latest_version() { echo "1.0.0"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "1.0.0"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.0.1"
}

@test "plan_bump: starts prerelease from requested channel" {
  # shellcheck disable=SC2317
  latest_version() { echo "1.0.0"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "1.0.0"; }

  run plan_bump '{"release_type":"","prerelease_type":"dev","release":false}'
  assert_success
  assert_output "1.0.1-dev.1"
}
