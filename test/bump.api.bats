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

@test "compute_next_version: dev-gravity reverts alpha to dev" {
  run compute_next_version "2.0.0-alpha.3" "type/feature"
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "compute_next_version: dev-gravity reverts rc to dev" {
  run compute_next_version "1.0.1-rc.1" "type/fix"
  assert_success
  assert_output "1.0.1-dev.1"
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
  # shellcheck disable=SC2317
  __bump_api__tag_exists() { return 1; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.1.0"
}

@test "plan_bump: auto bumps git latest when manifest is not ahead" {
  # shellcheck disable=SC2317
  latest_version() { echo "1.0.0"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "1.0.0"; }
  # shellcheck disable=SC2317
  __bump_api__tag_exists() { return 1; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "1.0.1"
}

@test "plan_bump: starts prerelease from requested channel" {
  # shellcheck disable=SC2317
  latest_version() { echo "1.0.0"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "1.0.0"; }
  # shellcheck disable=SC2317
  __bump_api__tag_exists() { return 1; }

  run plan_bump '{"release_type":"","prerelease_type":"dev","release":false}'
  assert_success
  assert_output "1.0.1-dev.1"
}

# ==========================================================================
# dev-gravity: auto-bump (compute_next_version, no meta labels)
# ==========================================================================

@test "dev-gravity: alpha auto-bump reverts to dev" {
  run compute_next_version "2.0.0-alpha.1" "type/fix"
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "dev-gravity: beta auto-bump reverts to dev" {
  run compute_next_version "1.1.0-beta.1" "type/fix"
  assert_success
  assert_output "1.1.0-dev.1"
}

@test "dev-gravity: rc auto-bump reverts to dev" {
  run compute_next_version "1.0.1-rc.1" "ops/chore"
  assert_success
  assert_output "1.0.1-dev.1"
}

@test "dev-gravity: dev auto-bump increments normally" {
  run compute_next_version "1.1.0-dev.5" "type/fix"
  assert_success
  assert_output "1.1.0-dev.6"
}

@test "dev-gravity: stable auto-bump increments patch" {
  run compute_next_version "1.0.0" "type/fix"
  assert_success
  assert_output "1.0.1"
}

# ==========================================================================
# dev-gravity: tag-aware increment (skips existing dev tags)
# ==========================================================================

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

  run compute_next_version "2.0.0-alpha.1" "type/fix"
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

  run compute_next_version "2.0.0-alpha.1" "type/fix"
  assert_success
  assert_output "2.0.0-dev.1"

  rm -rf "$repo"
}

# ==========================================================================
# dev-gravity: plan_bump (git-bump with no flags)
# ==========================================================================

@test "plan_bump: dev-gravity reverts alpha to dev" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-alpha.1"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-alpha.1"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "plan_bump: dev-gravity keeps dev on dev" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-dev.5"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-dev.5"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":false}'
  assert_success
  assert_output "2.0.0-dev.6"
}

# ==========================================================================
# Explicit channel selection (plan_bump with prerelease flags)
# ==========================================================================

@test "plan_bump: --dev from alpha downgrades to dev" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-alpha.1"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-alpha.1"; }

  run plan_bump '{"release_type":"","prerelease_type":"dev","release":false}'
  assert_success
  assert_output "2.0.0-dev.1"
}

@test "plan_bump: --alpha from beta downgrades to alpha" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-beta.2"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-beta.2"; }

  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "plan_bump: --alpha from dev upgrades to alpha" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-dev.5"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-dev.5"; }

  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"
}

@test "plan_bump: --beta from dev upgrades to beta" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-dev.3"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-dev.3"; }

  run plan_bump '{"release_type":"","prerelease_type":"beta","release":false}'
  assert_success
  assert_output "2.0.0-beta.1"
}

@test "plan_bump: --rc from alpha upgrades to rc" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-alpha.2"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-alpha.2"; }

  run plan_bump '{"release_type":"","prerelease_type":"rc","release":false}'
  assert_success
  assert_output "2.0.0-rc.1"
}

@test "plan_bump: --alpha increments when already on alpha" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-alpha.2"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-alpha.2"; }

  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.3"
}

# ==========================================================================
# Retarget + dev gravity
# ==========================================================================

@test "retarget + dev gravity: breaking retargets beta to major dev" {
  run compute_next_version "2.0.1-beta.1" "crit/breaking"
  assert_success
  assert_output "3.0.0-dev.1"
}

# ==========================================================================
# Release safety
# ==========================================================================

@test "release safety: releasing from dev emits warning" {
  # shellcheck disable=SC2317
  latest_version() { echo "1.0.1-dev.5"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "1.0.1-dev.5"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from dev (below beta confidence)"
  assert_output --partial "1.0.1"
}

@test "release safety: releasing from alpha emits warning" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-alpha.1"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-alpha.1"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from alpha (below beta confidence)"
}

@test "release safety: releasing from beta does not emit warning" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-beta.1"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-beta.1"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  refute_output --partial "Warning"
}

@test "release safety: releasing from rc does not emit warning" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-rc.1"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-rc.1"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  refute_output --partial "Warning"
}

@test "release safety: strict mode errors on below-gate release" {
  # shellcheck disable=SC2317
  latest_version() { echo "1.0.1-dev.5"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "1.0.1-dev.5"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"true"}'
  assert_failure
  assert_output --partial "releasing from dev"
}

@test "release safety: custom gate changes threshold" {
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-beta.1"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-beta.1"; }

  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"rc","strict_release":"false"}'
  assert_success
  assert_output --partial "Warning: releasing from beta (below rc confidence)"
}

# ==========================================================================
# Full lifecycle (design section example)
# ==========================================================================

@test "full lifecycle: walk through example flow" {
  # v1.0.0 -> v2.0.0-dev.1 (meta/experimental + breaking)
  run compute_next_version "1.0.0" "crit/breaking,meta/experimental"
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.1 -> v2.0.0-dev.2 (auto-bump)
  run compute_next_version "2.0.0-dev.1" "type/fix"
  assert_success
  assert_output "2.0.0-dev.2"

  # v2.0.0-dev.2 -> v2.0.0-alpha.1 (manual --alpha, tested via plan_bump)
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-dev.2"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-dev.2"; }
  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"

  # v2.0.0-alpha.1 -> v2.0.0-dev.3 (auto-bump reverts to dev)
  run compute_next_version "2.0.0-alpha.1" "type/fix"
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.3 -> v2.0.0-dev.4 (auto-bump stays on dev)
  run compute_next_version "2.0.0-dev.3" "type/fix"
  assert_success
  assert_output "2.0.0-dev.4"

  # v2.0.0-dev.4 -> v2.0.0-beta.1 (manual --beta)
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-dev.4"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-dev.4"; }
  run plan_bump '{"release_type":"","prerelease_type":"beta","release":false}'
  assert_success
  assert_output "2.0.0-beta.1"

  # v2.0.0-beta.1 -> v2.0.0-dev.5 (auto-bump reverts to dev)
  run compute_next_version "2.0.0-beta.1" "type/fix"
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.5 -> v2.0.0-alpha.2 (manual --alpha, downgrade allowed)
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-dev.5"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-dev.5"; }
  run plan_bump '{"release_type":"","prerelease_type":"alpha","release":false}'
  assert_success
  assert_output "2.0.0-alpha.1"

  # v2.0.0-rc.1 -> v2.0.0-dev.N+1 (auto-bump reverts)
  run compute_next_version "2.0.0-rc.1" "type/fix"
  assert_success
  assert_output "2.0.0-dev.1"

  # v2.0.0-dev.N+1 -> v2.0.0 (manual --release)
  # shellcheck disable=SC2317
  latest_version() { echo "2.0.0-dev.7"; }
  # shellcheck disable=SC2317
  manifest_get() { echo "2.0.0-dev.7"; }
  run plan_bump '{"release_type":"","prerelease_type":"","release":"true","confidence_gate":"","strict_release":"false"}'
  assert_success
  assert_output --partial "2.0.0"
}
