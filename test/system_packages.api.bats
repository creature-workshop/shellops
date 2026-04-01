#!/usr/bin/env bats
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/system_packages.api.sh"

  __system_packages__available=()
  __system_packages__distro=""
  __system_packages__detected=false
  __system_packages__indexes_refreshed=false
}

# ==========================================================================
# distro detection
# ==========================================================================

@test "detect distro: reads ID from /etc/os-release" {
  function __system_packages__read_distro_id() { echo "ubuntu"; }
  function __system_packages__collect_available() { __system_packages__available=("apt"); }
  function __system_packages__collect_remaining() { true; }

  __system_packages__detect_distro
  [[ "$__system_packages__distro" == "ubuntu" ]]
}

@test "detect distro: identifies macos" {
  function __system_packages__read_distro_id() { echo "macos"; }
  function __system_packages__collect_available() { __system_packages__available=("brew"); }
  function __system_packages__collect_remaining() { true; }

  __system_packages__detect_distro
  [[ "$__system_packages__distro" == "macos" ]]
}

@test "detect distro: caches result across calls" {
  __system_packages__detected=true
  __system_packages__distro="fedora"
  __system_packages__available=("dnf")

  __system_packages__detect_distro
  [[ "$__system_packages__distro" == "fedora" ]]
  [[ "${__system_packages__available[0]}" == "dnf" ]]
}

@test "detect distro: errors when no manager found" {
  function __system_packages__read_distro_id() { echo "unknown"; }
  function command() { return 1; }
  export -f command

  run __system_packages__detect_distro
  assert_failure
  assert_output --partial "No supported system package manager found"
}

# ==========================================================================
# manager priority ordering
# ==========================================================================

@test "collect: finds managers in distro priority order" {
  function command() {
    case "$2" in
      apt|brew) return 0 ;;
      *) return 1 ;;
    esac
  }
  export -f command

  __system_packages__collect_available "apt" "brew"
  [[ "${__system_packages__available[0]}" == "apt" ]]
  [[ "${__system_packages__available[1]}" == "brew" ]]
}

@test "collect: skips unavailable managers" {
  function command() {
    [[ "$2" == "brew" ]] && return 0 || return 1
  }
  export -f command

  __system_packages__collect_available "apt" "brew"
  (( ${#__system_packages__available[@]} == 1 ))
  [[ "${__system_packages__available[0]}" == "brew" ]]
}

@test "collect remaining: picks up managers not in priority list" {
  function command() {
    [[ "$2" == "brew" ]] && return 0 || return 1
  }
  export -f command

  __system_packages__collect_remaining "apt"
  [[ "${__system_packages__available[*]}" == *"brew"* ]]
}

@test "collect remaining: does not duplicate priority managers" {
  function command() { return 0; }
  export -f command

  __system_packages__available=("apt")
  __system_packages__collect_remaining "apt"

  local count=0
  local m
  for m in "${__system_packages__available[@]}"; do
    [[ "$m" == "apt" ]] && (( count++ )) || true
  done
  (( count == 1 ))
}

# ==========================================================================
# index refresh
# ==========================================================================

@test "refresh indexes: runs update for available managers" {
  __system_packages__available=("apt")

  local update_called=""
  function sudo() { update_called="$*"; }

  __system_packages__refresh_indexes
  [[ "$update_called" == "apt update" ]]
  [[ "$__system_packages__indexes_refreshed" == true ]]
}

@test "refresh indexes: skips on second call" {
  __system_packages__available=("apt")
  __system_packages__indexes_refreshed=true

  local update_called=""
  function sudo() { update_called="$*"; }

  __system_packages__refresh_indexes
  [[ -z "$update_called" ]]
}

@test "refresh indexes: tolerates update failures gracefully" {
  __system_packages__available=("apt")

  function sudo() { return 1; }

  __system_packages__refresh_indexes
  [[ "$__system_packages__indexes_refreshed" == true ]]
}

# ==========================================================================
# install delegation
# ==========================================================================

@test "install: uses primary manager when package exists" {
  __system_packages__detected=true
  __system_packages__indexes_refreshed=true
  __system_packages__available=("apt" "brew")

  local install_called=""
  function __system_packages__package_exists() { [[ "$1" == "apt" ]]; }
  function __system_packages__run_install() { install_called="$1:$2"; }

  system_packages_install "jq"
  [[ "$install_called" == "apt:jq" ]]
}

@test "install: passes version through" {
  __system_packages__detected=true
  __system_packages__indexes_refreshed=true
  __system_packages__available=("apt")

  local install_called=""
  function __system_packages__package_exists() { return 0; }
  function __system_packages__run_install() { install_called="$1:$2:$3"; }

  system_packages_install "jq" "1.7.1"
  [[ "$install_called" == "apt:jq:1.7.1" ]]
}

@test "install: falls back to secondary with prompt" {
  __system_packages__detected=true
  __system_packages__indexes_refreshed=true
  __system_packages__available=("apt" "brew")

  local install_called=""
  function __system_packages__package_exists() { [[ "$1" == "brew" ]]; }
  function __system_packages__confirm_fallback() { return 0; }
  function __system_packages__run_install() { install_called="$1:$2"; }

  system_packages_install "jq"
  [[ "$install_called" == "brew:jq" ]]
}

@test "install: fails when fallback declined" {
  __system_packages__detected=true
  __system_packages__indexes_refreshed=true
  __system_packages__available=("apt" "brew")

  function __system_packages__package_exists() { [[ "$1" == "brew" ]]; }
  function __system_packages__confirm_fallback() { return 1; }

  run system_packages_install "jq"
  assert_failure
}

@test "install: fails when no manager has package" {
  __system_packages__detected=true
  __system_packages__indexes_refreshed=true
  __system_packages__available=("apt" "brew")

  function __system_packages__package_exists() { return 1; }

  run system_packages_install "nonexistent"
  assert_failure
  assert_output --partial "not found in any available package manager"
}

# ==========================================================================
# version pinning
# ==========================================================================

@test "run_install: pins version when format available and version exists" {
  local install_called=""
  function __system_packages__version_available() { return 0; }
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" "1.7.1"
  [[ "$install_called" == "apt install -y jq=1.7.1*" ]]
}

@test "run_install: falls back to latest when pinned version unavailable" {
  local install_called=""
  function __system_packages__version_available() { return 1; }
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" "1.7.1"
  [[ "$install_called" == "apt install -y jq" ]]
}

@test "run_install: installs without version when none provided" {
  local install_called=""
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" ""
  [[ "$install_called" == "apt install -y jq" ]]
}

@test "run_install: warns when manager lacks version support" {
  function brew() { true; }

  run __system_packages__run_install "brew" "jq" "1.7.1"
  assert_output --partial "does not support version pinning"
}

@test "run_install: dnf formats version correctly" {
  local install_called=""
  function __system_packages__version_available() { return 0; }
  function sudo() { install_called="$*"; }

  __system_packages__run_install "dnf" "jq" "1.7.1"
  [[ "$install_called" == "dnf install -y jq-1.7.1*" ]]
}

# ==========================================================================
# exists
# ==========================================================================

@test "exists: returns success when any manager has the package" {
  __system_packages__detected=true
  __system_packages__available=("apt" "brew")

  function __system_packages__package_exists() { [[ "$1" == "brew" ]]; }

  system_packages_exists "jq"
}

@test "exists: returns failure when no manager has the package" {
  __system_packages__detected=true
  __system_packages__available=("apt" "brew")

  function __system_packages__package_exists() { return 1; }

  run system_packages_exists "nonexistent"
  assert_failure
}

# ==========================================================================
# remove / update
# ==========================================================================

@test "remove: delegates to primary manager" {
  __system_packages__detected=true
  __system_packages__available=("apt" "brew")

  local remove_called=""
  function sudo() { remove_called="$*"; }

  system_packages_remove "jq"
  [[ "$remove_called" == "apt remove -y jq" ]]
}

@test "update: delegates to primary manager" {
  __system_packages__detected=true
  __system_packages__available=("apt" "brew")

  local update_called=""
  function sudo() { update_called="$*"; }

  system_packages_update
  [[ "$update_called" == "apt update" ]]
}

# ==========================================================================
# fallback confirmation
# ==========================================================================

@test "confirm fallback: rejects in non-interactive shell" {
  run __system_packages__confirm_fallback "jq" "brew" < /dev/null
  assert_failure
}
