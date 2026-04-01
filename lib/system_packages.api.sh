#!/usr/bin/env bash

: <<'DOC'
Cross-platform system package management API.

Detects the current distro and available package managers, then delegates
install/remove/update/exists operations using a data-driven config.
Manager priority is determined by distro (native first, third-party last).

When installing, tries each available manager in priority order until one
has the package. Falls back to non-preferred managers with a warning and
interactive confirmation prompt.

Version pinning is attempted on managers that support it. When the pinned
version is unavailable, falls back to latest with a warning.

Supported managers: apt, brew, dnf, pacman
Supported distros:  ubuntu, debian, fedora, rhel, centos, arch, manjaro, macos
DOC

# ── Manager config ───────────────────────────────────────────────────
#
# Each manager defines its commands via associative array keys in the
# format "manager~operation". Adding a new manager means adding rows
# here and an entry in the distro table below.

declare -gA __system_packages__config=(
  [apt~detect]="apt"
  [apt~exists]="apt-cache show"
  [apt~install]="sudo apt install -y"
  [apt~remove]="sudo apt remove -y"
  [apt~update]="sudo apt update"
  [apt~version_check]="apt-cache madison"
  [apt~version_format]="{package}={version}*"

  [brew~detect]="brew"
  [brew~exists]="brew info"
  [brew~install]="brew install"
  [brew~remove]="brew uninstall"
  [brew~update]="brew update"

  [dnf~detect]="dnf"
  [dnf~exists]="dnf info"
  [dnf~install]="sudo dnf install -y"
  [dnf~remove]="sudo dnf remove -y"
  [dnf~update]="sudo dnf check-update || true"
  [dnf~version_check]="dnf list available"
  [dnf~version_format]="{package}-{version}*"

  [pacman~detect]="pacman"
  [pacman~exists]="pacman -Si"
  [pacman~install]="sudo pacman -S --noconfirm"
  [pacman~remove]="sudo pacman -R --noconfirm"
  [pacman~update]="sudo pacman -Sy"
)

# ── Distro → manager priority ───────────────────────────────────────
#
# Space-separated list of managers in order of preference per distro.
# Native package manager first, third-party (brew) last.

declare -gA __system_packages__distros=(
  [ubuntu]="apt brew"
  [debian]="apt brew"
  [linuxmint]="apt brew"
  [pop]="apt brew"
  [fedora]="dnf brew"
  [rhel]="dnf brew"
  [centos]="dnf brew"
  [arch]="pacman brew"
  [manjaro]="pacman brew"
  [macos]="brew"
)

# ── State ────────────────────────────────────────────────────────────

__system_packages__available=()
__system_packages__distro=""
__system_packages__detected=false
__system_packages__indexes_refreshed=false

# ── Helpers ──────────────────────────────────────────────────────────

function __system_packages__cfg() {
  local key="${1}~${2}"
  echo "${__system_packages__config[$key]:-}"
}

# ── Detection ────────────────────────────────────────────────────────

function __system_packages__detect_distro() {
  if [[ "$__system_packages__detected" == true ]]; then
    return 0
  fi

  __system_packages__distro="$(__system_packages__read_distro_id)"

  local priority="${__system_packages__distros[$__system_packages__distro]:-}"
  __system_packages__available=()

  if [[ -n "$priority" ]]; then
    # shellcheck disable=SC2086
    __system_packages__collect_available $priority
  fi

  # shellcheck disable=SC2086
  __system_packages__collect_remaining $priority

  if (( ${#__system_packages__available[@]} == 0 )); then
    error "No supported system package manager found"
    return 1
  fi

  __system_packages__detected=true
}

function __system_packages__read_distro_id() {
  local id

  if [[ "$(uname -s)" == "Darwin" ]]; then
    echo "macos"
    return
  fi

  if [[ ! -f /etc/os-release ]]; then
    error "No /etc/os-release defined"
    echo "unknown"
    return
  fi

  id=$(. /etc/os-release && echo "${ID:-}")
  if [[ -z "$id" ]]; then
    error "No release ID defined in /etc/os-release"
    echo "unknown"
    return
  fi

  echo "$id"
}

function __system_packages__collect_available() {
  local manager
  for manager in "$@"; do
    local detect_cmd
    detect_cmd=$(__system_packages__cfg "$manager" "detect")
    if [[ -n "$detect_cmd" ]] && command -v "$detect_cmd" >/dev/null 2>&1; then
      __system_packages__available+=("$manager")
    fi
  done
}

function __system_packages__collect_remaining() {
  local skip_list=" $* "
  local key
  for key in "${!__system_packages__config[@]}"; do
    if [[ "$key" != *"~detect" ]]; then
      continue
    fi

    local manager="${key%%~detect}"
    if [[ "$skip_list" == *" $manager "* ]]; then
      continue
    fi

    local detect_cmd
    detect_cmd=$(__system_packages__cfg "$manager" "detect")
    if [[ -n "$detect_cmd" ]] && command -v "$detect_cmd" >/dev/null 2>&1; then
      __system_packages__available+=("$manager")
    fi
  done
}

# ── Index refresh ────────────────────────────────────────────────────

function __system_packages__refresh_indexes() {
  if [[ "$__system_packages__indexes_refreshed" == true ]]; then
    return 0
  fi

  local manager update_cmd
  for manager in "${__system_packages__available[@]}"; do
    update_cmd=$(__system_packages__cfg "$manager" "update")
    if [[ -n "$update_cmd" ]]; then
      $update_cmd >/dev/null 2>&1 || true
    fi
  done

  __system_packages__indexes_refreshed=true
}

# ── Manager operations ───────────────────────────────────────────────

function __system_packages__package_exists() {
  local manager="$1"
  local package="$2"
  local cmd

  cmd=$(__system_packages__cfg "$manager" "exists")
  if [[ -z "$cmd" ]]; then
    error "Manager $manager does not support package existence checks"
    return 1
  fi

  $cmd "$package" >/dev/null 2>&1
}

function __system_packages__run_install() {
  local manager="$1"
  local package="$2"
  local version="${3:-}"
  local install_cmd version_fmt spec

  install_cmd=$(__system_packages__cfg "$manager" "install")
  version_fmt=$(__system_packages__cfg "$manager" "version_format")

  if [[ -n "$version" && -z "$version_fmt" ]]; then
    warn "$manager does not support version pinning; installing latest $package"
    $install_cmd "$package"
    return
  fi

  if [[ -z "$version" || -z "$version_fmt" ]]; then
    $install_cmd "$package"
    return
  fi

  if ! __system_packages__version_available "$manager" "$package" "$version"; then
    warn "version $version not available for $package via $manager; installing latest"
    $install_cmd "$package"
    return
  fi

  spec="${version_fmt//\{package\}/$package}"
  spec="${spec//\{version\}/$version}"
  $install_cmd "$spec"
}

function __system_packages__version_available() {
  local manager="$1"
  local package="$2"
  local version="$3"

  local check_cmd
  check_cmd=$(__system_packages__cfg "$manager" "version_check")
  if [[ -z "$check_cmd" ]]; then
    return 1
  fi

  $check_cmd "$package" 2>/dev/null | grep -q "$version"
}

# ── Fallback resolution ─────────────────────────────────────────────

function __system_packages__find_manager_for() {
  local package="$1"
  local primary="${__system_packages__available[0]}"
  local manager

  for manager in "${__system_packages__available[@]}"; do
    if ! __system_packages__package_exists "$manager" "$package"; then
      continue
    fi

    if [[ "$manager" != "$primary" ]]; then
      warn "$package not found in $primary; found in $manager"
      __system_packages__confirm_fallback "$package" "$manager" || return 1
    fi

    echo "$manager"
    return 0
  done

  error "$package not found in any available package manager (checked: ${__system_packages__available[*]})"
  return 1
}

function __system_packages__confirm_fallback() {
  local package="$1"
  local manager="$2"

  if [[ ! -t 0 ]]; then
    error "Non-interactive shell; cannot confirm fallback to $manager for $package"
    return 1
  fi

  local reply
  read -r -p "Install $package via $manager instead? [y/N] " reply
  [[ "$reply" =~ ^[Yy]$ ]]
}

# ── Public API ───────────────────────────────────────────────────────

function system_packages_exists() {
  local package="$1"
  __system_packages__detect_distro || return 1
  local manager

  for manager in "${__system_packages__available[@]}"; do
    if ! __system_packages__package_exists "$manager" "$package"; then
      continue
    fi

    return 0
  done

  return 1
}

function system_packages_install() {
  local package="$1"
  local version="${2:-}"

  __system_packages__detect_distro || return 1
  __system_packages__refresh_indexes

  local manager
  manager=$(__system_packages__find_manager_for "$package") || return 1

  __system_packages__run_install "$manager" "$package" "$version"
}

function system_packages_remove() {
  local package="$1"

  __system_packages__detect_distro || return 1

  local primary="${__system_packages__available[0]}"
  local remove_cmd
  remove_cmd=$(__system_packages__cfg "$primary" "remove")

  $remove_cmd "$package"
}

function system_packages_update() {
  __system_packages__detect_distro || return 1

  local primary="${__system_packages__available[0]}"
  local update_cmd
  update_cmd=$(__system_packages__cfg "$primary" "update")

  $update_cmd
}
