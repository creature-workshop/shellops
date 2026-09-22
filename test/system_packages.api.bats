#!/usr/bin/env bats
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/system_packages/api.sh"

  __system_packages__AVAILABLE=""
  __system_packages__DISTRO=""
  __system_packages__DETECTED=false
  __system_packages__INDEXES_REFRESHED=false
  __system_packages__OS_VERSION=""
  __system_packages__OS_CODENAME=""
}

@test "detect distro: reads ID from /etc/os-release" {
  function __system_packages__read_distro_id() { echo "ubuntu"; }
  function __system_packages__read_os_release_fields() { true; }
  function __system_packages__collect_available() { __system_packages__AVAILABLE="apt"; }
  function __system_packages__collect_remaining() { true; }

  __system_packages__detect_distro
  [[ "$__system_packages__DISTRO" == "ubuntu" ]]
}

@test "detect distro: identifies macos" {
  function __system_packages__read_distro_id() { echo "macos"; }
  function __system_packages__read_os_release_fields() { true; }
  function __system_packages__collect_available() { __system_packages__AVAILABLE="brew"; }
  function __system_packages__collect_remaining() { true; }

  __system_packages__detect_distro
  [[ "$__system_packages__DISTRO" == "macos" ]]
}

@test "detect distro: caches result across calls" {
  __system_packages__DETECTED=true
  __system_packages__DISTRO="fedora"
  __system_packages__AVAILABLE="dnf"

  __system_packages__detect_distro
  [[ "$__system_packages__DISTRO" == "fedora" ]]
  [[ "$__system_packages__AVAILABLE" == "dnf" ]]
}

@test "detect distro: errors when no manager found" {
  function __system_packages__read_distro_id() { echo "unknown"; }
  function __system_packages__read_os_release_fields() { true; }
  function command() { return 1; }
  export -f command

  run __system_packages__detect_distro
  assert_failure
  assert_output --partial "No supported system package manager found"
}

@test "collect: finds managers in distro priority order" {
  function command() {
    case "$2" in
      apt|brew) return 0 ;;
      *) return 1 ;;
    esac
  }
  export -f command

  __system_packages__collect_available "apt" "brew"
  [[ "$__system_packages__AVAILABLE" == "apt brew" ]]
}

@test "collect: skips unavailable managers" {
  function command() {
    [[ "$2" == "brew" ]] && return 0 || return 1
  }
  export -f command

  __system_packages__collect_available "apt" "brew"
  [[ "$__system_packages__AVAILABLE" == "brew" ]]
}

@test "collect remaining: picks up managers not in priority list" {
  function command() {
    [[ "$2" == "brew" ]] && return 0 || return 1
  }
  export -f command

  __system_packages__collect_remaining "apt"
  [[ "$__system_packages__AVAILABLE" == *"brew"* ]]
}

@test "collect remaining: does not duplicate priority managers" {
  function command() { return 0; }
  export -f command

  __system_packages__AVAILABLE="apt"
  __system_packages__collect_remaining "apt"

  local count=0
  local m
  for m in $__system_packages__AVAILABLE; do
    [[ "$m" == "apt" ]] && (( count++ )) || true
  done
  (( count == 1 ))
}

@test "refresh indexes: runs update for available managers" {
  __system_packages__AVAILABLE="apt"

  local update_called=""
  function sudo() { update_called="$*"; }

  __system_packages__refresh_indexes
  [[ "$update_called" == "apt update" ]]
  [[ "$__system_packages__INDEXES_REFRESHED" == true ]]
}

@test "refresh indexes: skips on second call" {
  __system_packages__AVAILABLE="apt"
  __system_packages__INDEXES_REFRESHED=true

  local update_called=""
  function sudo() { update_called="$*"; }

  __system_packages__refresh_indexes
  [[ -z "$update_called" ]]
}

@test "refresh indexes: tolerates update failures gracefully" {
  __system_packages__AVAILABLE="apt"

  function sudo() { return 1; }

  __system_packages__refresh_indexes
  [[ "$__system_packages__INDEXES_REFRESHED" == true ]]
}

@test "install: uses primary manager when package exists" {
  __system_packages__DETECTED=true
  __system_packages__INDEXES_REFRESHED=true
  __system_packages__AVAILABLE="apt brew"

  local install_called=""
  function __system_packages__package_exists() { [[ "$1" == "apt" ]] && echo true || echo false; }
  function __system_packages__run_install() { install_called="$1:$2"; }

  system_packages__install "jq"
  [[ "$install_called" == "apt:jq" ]]
}

@test "install: passes version through" {
  __system_packages__DETECTED=true
  __system_packages__INDEXES_REFRESHED=true
  __system_packages__AVAILABLE="apt"

  local install_called=""
  function __system_packages__package_exists() { echo true; }
  function __system_packages__run_install() { install_called="$1:$2:$3"; }

  system_packages__install "jq" "1.7.1"
  [[ "$install_called" == "apt:jq:1.7.1" ]]
}

@test "install: falls back to secondary with prompt" {
  __system_packages__DETECTED=true
  __system_packages__INDEXES_REFRESHED=true
  __system_packages__AVAILABLE="apt brew"

  local install_called=""
  function __system_packages__package_exists() { [[ "$1" == "brew" ]] && echo true || echo false; }
  function __system_packages__confirm_fallback() { return 0; }
  function __system_packages__run_install() { install_called="$1:$2"; }

  system_packages__install "jq"
  [[ "$install_called" == "brew:jq" ]]
}

@test "install: fails when fallback declined" {
  __system_packages__DETECTED=true
  __system_packages__INDEXES_REFRESHED=true
  __system_packages__AVAILABLE="apt brew"

  function __system_packages__package_exists() { [[ "$1" == "brew" ]] && echo true || echo false; }
  function __system_packages__confirm_fallback() { return 1; }

  run system_packages__install "jq"
  assert_failure
}

@test "install: fails when no manager has package" {
  __system_packages__DETECTED=true
  __system_packages__INDEXES_REFRESHED=true
  __system_packages__AVAILABLE="apt brew"

  function __system_packages__package_exists() { echo false; }

  run system_packages__install "nonexistent"
  assert_failure
  assert_output --partial "not found in any available package manager"
}

@test "run_install: pins version when format available and version exists" {
  local install_called=""
  function __system_packages__version_available() { echo true; }
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" "1.7.1"
  [[ "$install_called" == "env DEBIAN_FRONTEND=noninteractive apt install -y --no-install-recommends jq=1.7.1*" ]]
}

@test "run_install: falls back to latest when pinned version unavailable" {
  local install_called=""
  function __system_packages__version_available() { echo false; }
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" "1.7.1"
  [[ "$install_called" == "env DEBIAN_FRONTEND=noninteractive apt install -y --no-install-recommends jq" ]]
}

@test "run_install: says so when it could not honour the pinned version" {
  function __system_packages__version_available() { echo false; }
  function sudo() { true; }

  run __system_packages__run_install "apt" "jq" "1.7.1"
  assert_output --partial "1.7.1 not available"
  assert_output --partial "jq"
  assert_output --partial "installing latest"
}

@test "run_install: installs without version when none provided" {
  local install_called=""
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" ""
  [[ "$install_called" == "env DEBIAN_FRONTEND=noninteractive apt install -y --no-install-recommends jq" ]]
}

@test "run_install: apt leaves recommended packages out of the install" {
  local install_called=""
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" ""
  [[ "$install_called" == *" --no-install-recommends "* ]]
}

@test "run_install: apt installs without stopping for a prompt" {
  local install_called=""
  function sudo() { install_called="$*"; }

  __system_packages__run_install "apt" "jq" ""
  [[ "$install_called" == "env DEBIAN_FRONTEND=noninteractive "* ]]
}

@test "run_install: warns when manager lacks version support" {
  function brew() { true; }

  run __system_packages__run_install "brew" "jq" "1.7.1"
  assert_output --partial "does not support version pinning"
}

@test "run_install: dnf formats version correctly" {
  local install_called=""
  function __system_packages__version_available() { echo true; }
  function sudo() { install_called="$*"; }

  __system_packages__run_install "dnf" "jq" "1.7.1"
  [[ "$install_called" == "dnf install -y jq-1.7.1*" ]]
}

@test "exists: returns success when any manager has the package" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt brew"

  function __system_packages__package_exists() { [[ "$1" == "brew" ]] && echo true || echo false; }

  system_packages__exists "jq"
}

@test "exists: returns failure when no manager has the package" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt brew"

  function __system_packages__package_exists() { echo false; }

  run system_packages__exists "nonexistent"
  assert_failure
}

@test "installed: returns success when a manager reports the package installed" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt"

  function __system_packages__cfg() { echo "true"; }

  system_packages__installed "git"
}

@test "installed: returns failure when no manager reports it installed" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt"

  function __system_packages__cfg() { echo "false"; }

  run system_packages__installed "ghost"
  assert_failure
}

@test "installed: queries the installed db, not repo availability" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt"

  # A package available in the repo but not installed must not be reported
  # as installed (this is the regression that made ops install a no-op).
  function __system_packages__package_exists() { echo true; }
  function __system_packages__cfg() { echo "false"; }

  run system_packages__installed "git"
  assert_failure
}

@test "installed: succeeds if any available manager reports installed" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt brew"

  function __system_packages__cfg() {
    case "$1" in
      apt) echo "false" ;;
      *) echo "true" ;;
    esac
  }

  system_packages__installed "jq"
}

@test "installed: build-essential satisfied when cc present" {
  function command() { [[ "$2" == "cc" ]]; }
  export -f command

  system_packages__installed "build-essential"
}

@test "remove: delegates to primary manager" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt brew"

  local remove_called=""
  function sudo() { remove_called="$*"; }

  system_packages__remove "jq"
  [[ "$remove_called" == "apt remove -y jq" ]]
}

@test "update: delegates to primary manager" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt brew"

  local update_called=""
  function sudo() { update_called="$*"; }

  system_packages__update
  [[ "$update_called" == "apt update" ]]
}

@test "confirm fallback: rejects in non-interactive shell" {
  run __system_packages__confirm_fallback "jq" "brew" < /dev/null
  assert_failure
}

@test "expand placeholders: substitutes all supported tokens" {
  __system_packages__DISTRO="ubuntu"
  __system_packages__OS_VERSION="24.04"
  __system_packages__OS_CODENAME="noble"
  function cross_platform_arch() { echo "amd64"; }

  local result
  result=$(__system_packages__expand_placeholders \
    "https://example.com/{distro}/{arch}/{version}/{codename}")
  [[ "$result" == "https://example.com/ubuntu/amd64/24.04/noble" ]]
}

@test "expand placeholders: leaves string intact when no tokens present" {
  __system_packages__DISTRO="ubuntu"
  function cross_platform_arch() { echo "amd64"; }

  local result
  result=$(__system_packages__expand_placeholders "https://example.com/static")
  [[ "$result" == "https://example.com/static" ]]
}

@test "expand placeholders: tolerates empty state values" {
  __system_packages__DISTRO=""
  __system_packages__OS_VERSION=""
  __system_packages__OS_CODENAME=""
  function cross_platform_arch() { echo "amd64"; }

  local result
  result=$(__system_packages__expand_placeholders "https://dl.example.com/{distro}")
  [[ "$result" == "https://dl.example.com/" ]]
}

@test "add_repo: dispatches to handler for detected manager" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt"

  local handler_called=""
  function __system_packages__add_repo_apt() { handler_called="$1:$2"; }

  local repo_json='{"apt":{"url":"https://example.com","gpg":"https://example.com/key"}}'
  system_packages__add_repo "myrepo" "$repo_json"
  [[ "$handler_called" == *"myrepo:"* ]]
}

@test "add_repo: no-op when manager has no config entry" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt"

  local handler_called=false
  function __system_packages__add_repo_apt() { handler_called=true; }

  system_packages__add_repo "myrepo" '{"dnf":{"repo_file":"https://example.com/repo"}}'
  [[ "$handler_called" == false ]]
}

@test "add_repo: no-op when manager has no add_repo handler" {
  __system_packages__DETECTED=true
  __system_packages__AVAILABLE="apt"

  # Remove the handler registration
  __system_packages__CONFIG="$(jq 'del(.apt.add_repo)' <<<"$__system_packages__CONFIG")"

  local repo_json='{"apt":{"url":"https://example.com"}}'
  system_packages__add_repo "myrepo" "$repo_json"
}

@test "add_repo brew: taps the specified repository" {
  local tap_called=""
  function brew() { tap_called="$*"; }

  __system_packages__add_repo_brew "myrepo" '{"tap":"owner/repo"}'
  [[ "$tap_called" == "tap owner/repo" ]]
}

@test "add_repo brew: no-op when tap is not defined" {
  local tap_called=""
  function brew() { tap_called="$*"; }

  __system_packages__add_repo_brew "myrepo" '{}'
  [[ -z "$tap_called" ]]
}

@test "add_repo dnf: routes to repo_file handler when repo_file is defined" {
  local from_file_called=""
  function __system_packages__add_repo_dnf_from_file() { from_file_called="$1:$2"; }

  __system_packages__add_repo_dnf "myrepo" '{"repo_file":"https://example.com/repo"}'
  [[ "$from_file_called" == "myrepo:https://example.com/repo" ]]
}

@test "add_repo dnf: falls back to manual handler when repo_file is absent" {
  local manual_called=""
  function __system_packages__add_repo_dnf_manual() { manual_called="$1"; }

  __system_packages__add_repo_dnf "myrepo" '{"url":"https://example.com","gpg":"https://example.com/key"}'
  [[ "$manual_called" == "myrepo" ]]
}

@test "add_repo pacman: imports key when provided" {
  __system_packages__DISTRO="arch"
  function cross_platform_arch() { echo "amd64"; }

  local key_received="" key_signed=""
  function grep() { return 1; }
  function sudo() {
    case "$1" in
      pacman-key)
        if [[ "$2" == "--recv-keys" ]]; then
          key_received="$3";
        elif [[ "$2" == "--lsign-key" ]]; then
          key_signed="$3";
        fi
        ;;
      tee) cat > /dev/null ;;
    esac
  }

  __system_packages__add_repo_pacman "chaotic" \
    '{"server":"https://example.com","key":"ABC123"}'

  [[ "$key_received" == "ABC123" ]]
  [[ "$key_signed" == "ABC123" ]]
}

@test "add_repo pacman: resets index refresh flag" {
  __system_packages__DISTRO="arch"
  __system_packages__INDEXES_REFRESHED=true
  function cross_platform_arch() { echo "amd64"; }
  function grep() { return 1; }
  function sudo() { [[ "$1" == "tee" ]] && cat > /dev/null || true; }

  __system_packages__add_repo_pacman "chaotic" \
    '{"server":"https://example.com"}'

  [[ "$__system_packages__INDEXES_REFRESHED" == false ]]
}

@test "distro: returns detected distro name" {
  __system_packages__DETECTED=true
  __system_packages__DISTRO="ubuntu"

  local result
  result=$(system_packages__distro)
  [[ "$result" == "ubuntu" ]]
}

@test "distro: triggers detection when not yet detected" {
  function __system_packages__read_distro_id() { echo "fedora"; }
  function __system_packages__read_os_release_fields() { true; }
  function __system_packages__collect_available() { __system_packages__AVAILABLE="dnf"; }
  function __system_packages__collect_remaining() { true; }

  local result
  result=$(system_packages__distro)
  [[ "$result" == "fedora" ]]
}

fake_exists_cmd() {
  case "$1" in
    present) return 0 ;;
    missing) return 100 ;;
    *) echo "E: Could not get lock /var/lib/dpkg/lock-frontend" >&2; return 2 ;;
  esac
}

stub_apt_cfg() {
  function __system_packages__cfg() {
    case "$2" in
      exists) echo "fake_exists_cmd" ;;
      missing_status) echo 100 ;;
    esac
  }
}

@test "package_exists: a manager that exits zero carries the package" {
  stub_apt_cfg
  run __system_packages__package_exists apt present
  assert_success
  assert_output "true"
}

@test "package_exists: the manager's own missing status is a clean negative" {
  stub_apt_cfg
  run __system_packages__package_exists apt missing
  assert_success
  assert_output "false"
}

@test "package_exists: a failure the manager did not declare is not a negative" {
  stub_apt_cfg
  run __system_packages__package_exists apt wedged
  assert_failure
  refute_output --partial "false"
  assert_output --partial "could not answer whether wedged exists"
  assert_output --partial "Could not get lock"
}

@test "package_exists: a manager declaring no missing status keeps every failure a negative" {
  function __system_packages__cfg() {
    case "$2" in
      exists) echo "fake_exists_cmd" ;;
      missing_status) echo "" ;;
    esac
  }

  run __system_packages__package_exists brew wedged
  assert_success
  assert_output "false"
}

@test "find_manager_for: a manager that cannot answer stops the search" {
  __system_packages__AVAILABLE="apt"
  function __system_packages__primary() { echo apt; }
  stub_apt_cfg

  run __system_packages__find_manager_for wedged
  assert_failure
  refute_output --partial "not found in any available package manager"
}

fake_version_check_cmd() {
  case "$1" in
    offered) echo "     jq | 1.7.1-3build1 | http://archive.ubuntu.com noble/main amd64 Packages" ;;
    older) echo "     jq | 1.6-2.1ubuntu3 | http://archive.ubuntu.com noble/main amd64 Packages" ;;
    missing) return 100 ;;
    *) echo "E: Could not get lock /var/lib/dpkg/lock-frontend" >&2; return 2 ;;
  esac
}

stub_apt_version_cfg() {
  function __system_packages__cfg() {
    case "$2" in
      version_check) echo "fake_version_check_cmd" ;;
      missing_status) echo 100 ;;
    esac
  }
}

@test "version_available: a listing carrying the version offers it" {
  stub_apt_version_cfg

  run __system_packages__version_available apt offered "1.7.1"
  assert_success
  assert_output "true"
}

@test "version_available: a listing without the version is a clean negative" {
  stub_apt_version_cfg

  run __system_packages__version_available apt older "1.7.1"
  assert_success
  assert_output "false"
}

@test "version_available: the manager's own missing status is a clean negative" {
  stub_apt_version_cfg

  run __system_packages__version_available apt missing "1.7.1"
  assert_success
  assert_output "false"
}

@test "version_available: a failure the manager did not declare is not a negative" {
  stub_apt_version_cfg

  run __system_packages__version_available apt wedged "1.7.1"
  assert_failure
  refute_output --partial "false"
  assert_output --partial "could not answer whether wedged offers version 1.7.1"
  assert_output --partial "Could not get lock"
}

@test "version_available: a manager offering no version check answers no" {
  function __system_packages__cfg() { echo ""; }

  run __system_packages__version_available brew jq "1.7.1"
  assert_success
  assert_output "false"
}

@test "run_install: a manager that could not answer stops the install" {
  function __system_packages__version_available() { return 1; }
  function sudo() { echo "INSTALL RAN"; }

  run __system_packages__run_install "apt" "jq" "1.7.1"
  assert_failure
  refute_output --partial "INSTALL RAN"
  refute_output --partial "installing latest"
}
