#!/bin/sh

import "$SHELLOPS_DIR/lib/xplat/api.sh"
import "$SHELLOPS_DIR/lib/string/api.sh"

: <<'DOC'
Cross-platform system package management API.

Detects the current distro and available package managers, then delegates
install/remove/update/exists/add_repo operations using a data-driven config.
Manager priority is determined by distro (native first, third-party last).

When installing, tries each available manager in priority order until one
has the package. Falls back to non-preferred managers with a warning and
interactive confirmation prompt.

Version pinning is attempted on managers that support it. When the pinned
version is unavailable, falls back to latest with a warning.

Third-party repo setup is supported for apt, dnf, and pacman via
system_packages_add_repo. The repo config is keyed by manager name so a
single ops.lock entry can declare per-manager repo setup. URL strings
support {distro}, {arch}, {version}, and {codename} placeholders.

Supported managers: apt, brew, dnf, pacman
Supported distros:  ubuntu, debian, fedora, rhel, centos, arch, manjaro, macos
DOC

# ── Manager config ───────────────────────────────────────────────────
#
# Each manager defines its commands in a structs object keyed
# manager.operation, built inline via @obj. Adding a new manager means
# adding its pairs here, a row in __system_packages__MANAGERS, and an
# entry in the distro table below.

: <<'DOC'
True (0) when this shell is root on a machine without sudo -- a fresh
container, before anything is installed.
DOC
__system_packages__root_without_sudo() {
  [ "$(id -u)" -eq 0 ] && ! command -v sudo >/dev/null 2>&1
}

# Every privileged command in the config below is spelled through sudo. Root
# without sudo installed runs them directly: this stand-in strips itself, and
# installing the sudo package later shadows it back out of use.
if __system_packages__root_without_sudo; then
  sudo() {
    "$@"
  }
fi

__system_packages__MANAGERS="apt brew dnf pacman"

# Each manager's command set is its own nested @obj, composed into the
# top-level config under the manager's key — @obj within @obj, so a
# manager's keys/values live in one self-contained object rather than as
# flat dotted paths on the parent.
__system_packages__CONFIG="$(@obj \
  '.apt' "$(@obj \
    '.detect'         "apt" \
    '.exists'         "apt-cache show" \
    '.installed'      "dpkg -s" \
    '.install'        "sudo apt install -y" \
    '.remove'         "sudo apt remove -y" \
    '.update'         "sudo apt update" \
    '.version_check'  "apt-cache madison" \
    '.version_format' "{package}={version}*" \
    '.add_repo'       "__system_packages__add_repo_apt")" \
  '.brew' "$(@obj \
    '.detect'         "brew" \
    '.exists'         "brew info" \
    '.installed'      "brew list --versions" \
    '.install'        "brew install" \
    '.remove'         "brew uninstall" \
    '.update'         "brew update" \
    '.add_repo'       "__system_packages__add_repo_brew")" \
  '.dnf' "$(@obj \
    '.detect'         "dnf" \
    '.exists'         "dnf info" \
    '.installed'      "rpm -q" \
    '.install'        "sudo dnf install -y" \
    '.remove'         "sudo dnf remove -y" \
    '.update'         "sudo dnf check-update || true" \
    '.version_check'  "dnf list available" \
    '.version_format' "{package}-{version}*" \
    '.add_repo'       "__system_packages__add_repo_dnf")" \
  '.pacman' "$(@obj \
    '.detect'         "pacman" \
    '.exists'         "pacman -Si" \
    '.installed'      "pacman -Q" \
    '.install'        "sudo pacman -S --noconfirm" \
    '.remove'         "sudo pacman -R --noconfirm" \
    '.update'         "sudo pacman -Sy" \
    '.add_repo'       "__system_packages__add_repo_pacman")"
)"

# ── Distro → manager priority ───────────────────────────────────────
#
# Space-separated list of managers in order of preference per distro.
# Native package manager first, third-party (brew) last.

__system_packages__DISTROS="$(@obj \
  '.ubuntu'    "apt brew" \
  '.debian'    "apt brew" \
  '.linuxmint' "apt brew" \
  '.pop'       "apt brew" \
  '.fedora'    "dnf brew" \
  '.rhel'      "dnf brew" \
  '.centos'    "dnf brew" \
  '.arch'      "pacman brew" \
  '.manjaro'   "pacman brew" \
  '.macos'     "brew"
)"

# ── State ────────────────────────────────────────────────────────────
#
# __system_packages__available is a space-separated manager list in
# priority order (POSIX sh has no arrays).

__system_packages__available=""
__system_packages__distro=""
__system_packages__detected=false
__system_packages__indexes_refreshed=false
__system_packages__os_version=""
__system_packages__os_codename=""

# ── Helpers ──────────────────────────────────────────────────────────

__system_packages__cfg() {
  @get "$__system_packages__CONFIG" ".\"$1\".\"$2\"" ''
}

# First manager of the available list.
__system_packages__primary() {
  echo "${__system_packages__available%% *}"
}

# ── Detection ────────────────────────────────────────────────────────

__system_packages__detect_distro() {
  if [ "$__system_packages__detected" = true ]; then
    return 0
  fi

  __system_packages__distro="$(__system_packages__read_distro_id)"
  __system_packages__read_os_release_fields

  __system_packages__detect_distro__priority="$(@get "$__system_packages__DISTROS" ".\"$__system_packages__distro\"" '')"
  __system_packages__available=""

  if [ -n "$__system_packages__detect_distro__priority" ]; then
    # shellcheck disable=SC2086
    __system_packages__collect_available $__system_packages__detect_distro__priority
  fi

  # shellcheck disable=SC2086
  __system_packages__collect_remaining $__system_packages__detect_distro__priority

  if [ -z "$__system_packages__available" ]; then
    error "No supported system package manager found"
    return 1
  fi

  __system_packages__detected=true
}

__system_packages__read_distro_id() {
  if [ "$(uname -s)" = "Darwin" ]; then
    echo "macos"
    return
  fi

  if [ ! -f /etc/os-release ]; then
    error "No /etc/os-release defined"
    echo "unknown"
    return
  fi

  __system_packages__read_distro_id__id=$(. /etc/os-release && echo "${ID:-}")
  if [ -z "$__system_packages__read_distro_id__id" ]; then
    error "No release ID defined in /etc/os-release"
    echo "unknown"
    return
  fi

  echo "$__system_packages__read_distro_id__id"
}

__system_packages__read_os_release_fields() {
  [ -f /etc/os-release ] || return 0

  __system_packages__os_version="$(. /etc/os-release && echo "${VERSION_ID:-}")"
  __system_packages__os_codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
}

__system_packages__collect_available() {
  for __system_packages__collect_available__manager in "$@"; do
    __system_packages__collect_available__detect_cmd=$(__system_packages__cfg "$__system_packages__collect_available__manager" "detect")
    if [ -n "$__system_packages__collect_available__detect_cmd" ] && command -v "$__system_packages__collect_available__detect_cmd" >/dev/null 2>&1; then
      __system_packages__available="${__system_packages__available:+$__system_packages__available }$__system_packages__collect_available__manager"
    fi
  done
}

__system_packages__collect_remaining() {
  __system_packages__collect_remaining__skip_list=" $* "

  for __system_packages__collect_remaining__manager in $__system_packages__MANAGERS; do
    case "$__system_packages__collect_remaining__skip_list" in
      *" $__system_packages__collect_remaining__manager "*) continue ;;
    esac

    __system_packages__collect_remaining__detect_cmd=$(__system_packages__cfg "$__system_packages__collect_remaining__manager" "detect")
    if [ -n "$__system_packages__collect_remaining__detect_cmd" ] && command -v "$__system_packages__collect_remaining__detect_cmd" >/dev/null 2>&1; then
      __system_packages__available="${__system_packages__available:+$__system_packages__available }$__system_packages__collect_remaining__manager"
    fi
  done
}

# ── Index refresh ────────────────────────────────────────────────────

__system_packages__refresh_indexes() {
  if [ "$__system_packages__indexes_refreshed" = true ]; then
    return 0
  fi

  for __system_packages__refresh_indexes__manager in $__system_packages__available; do
    __system_packages__refresh_indexes__update_cmd=$(__system_packages__cfg "$__system_packages__refresh_indexes__manager" "update")
    if [ -n "$__system_packages__refresh_indexes__update_cmd" ]; then
      $__system_packages__refresh_indexes__update_cmd >/dev/null 2>&1 || true
    fi
  done

  __system_packages__indexes_refreshed=true
}

# ── Manager operations ───────────────────────────────────────────────

__system_packages__package_exists() {
  __system_packages__package_exists__cmd=$(__system_packages__cfg "$1" "exists")
  if [ -z "$__system_packages__package_exists__cmd" ]; then
    error "Manager $1 does not support package existence checks"
    return 1
  fi

  $__system_packages__package_exists__cmd "$2" >/dev/null 2>&1
}

__system_packages__run_install() {
  __system_packages__run_install__manager="$1"
  __system_packages__run_install__package="$2"
  __system_packages__run_install__version="${3:-}"

  __system_packages__run_install__install_cmd=$(__system_packages__cfg "$__system_packages__run_install__manager" "install")
  __system_packages__run_install__version_fmt=$(__system_packages__cfg "$__system_packages__run_install__manager" "version_format")

  if [ -n "$__system_packages__run_install__version" ] && [ -z "$__system_packages__run_install__version_fmt" ]; then
    warn "$__system_packages__run_install__manager does not support version pinning; installing latest $__system_packages__run_install__package"
    $__system_packages__run_install__install_cmd "$__system_packages__run_install__package"
    return
  fi

  if [ -z "$__system_packages__run_install__version" ] || [ -z "$__system_packages__run_install__version_fmt" ]; then
    $__system_packages__run_install__install_cmd "$__system_packages__run_install__package"
    return
  fi

  if ! __system_packages__version_available "$__system_packages__run_install__manager" "$__system_packages__run_install__package" "$__system_packages__run_install__version"; then
    warn "version $__system_packages__run_install__version not available for $__system_packages__run_install__package via $__system_packages__run_install__manager; installing latest"
    $__system_packages__run_install__install_cmd "$__system_packages__run_install__package"
    return
  fi

  __system_packages__run_install__spec="$(string_replace "$__system_packages__run_install__version_fmt" "{package}" "$__system_packages__run_install__package")"
  __system_packages__run_install__spec="$(string_replace "$__system_packages__run_install__spec" "{version}" "$__system_packages__run_install__version")"
  $__system_packages__run_install__install_cmd "$__system_packages__run_install__spec"
}

__system_packages__version_available() {
  __system_packages__version_available__check_cmd=$(__system_packages__cfg "$1" "version_check")
  if [ -z "$__system_packages__version_available__check_cmd" ]; then
    return 1
  fi

  $__system_packages__version_available__check_cmd "$2" 2>/dev/null | grep -q "$3"
}

# ── Fallback resolution ─────────────────────────────────────────────

__system_packages__find_manager_for() {
  __system_packages__find_manager_for__package="$1"
  __system_packages__find_manager_for__primary="$(__system_packages__primary)"

  for __system_packages__find_manager_for__manager in $__system_packages__available; do
    if ! __system_packages__package_exists "$__system_packages__find_manager_for__manager" "$__system_packages__find_manager_for__package"; then
      continue
    fi

    if [ "$__system_packages__find_manager_for__manager" != "$__system_packages__find_manager_for__primary" ]; then
      warn "$__system_packages__find_manager_for__package not found in $__system_packages__find_manager_for__primary; found in $__system_packages__find_manager_for__manager"
      __system_packages__confirm_fallback "$__system_packages__find_manager_for__package" "$__system_packages__find_manager_for__manager" || return 1
    fi

    echo "$__system_packages__find_manager_for__manager"
    return 0
  done

  error "$__system_packages__find_manager_for__package not found in any available package manager (checked: $__system_packages__available)"
  return 1
}

__system_packages__confirm_fallback() {
  if [ ! -t 0 ]; then
    error "Non-interactive shell; cannot confirm fallback to $2 for $1"
    return 1
  fi

  printf 'Install %s via %s instead? [y/N] ' "$1" "$2"
  read -r __system_packages__confirm_fallback__reply
  case "$__system_packages__confirm_fallback__reply" in
    [Yy]) return 0 ;;
    *) return 1 ;;
  esac
}

# ── Placeholder expansion ────────────────────────────────────────

__system_packages__expand_placeholders() {
  __system_packages__expand_placeholders__str="$1"

  __system_packages__expand_placeholders__str="$(string_replace "$__system_packages__expand_placeholders__str" "{distro}" "$__system_packages__distro")"
  __system_packages__expand_placeholders__str="$(string_replace "$__system_packages__expand_placeholders__str" "{arch}" "$(xplat_arch)")"
  __system_packages__expand_placeholders__str="$(string_replace "$__system_packages__expand_placeholders__str" "{version}" "$__system_packages__os_version")"
  string_replace "$__system_packages__expand_placeholders__str" "{codename}" "$__system_packages__os_codename"
}

# ── Repo setup: apt ─────────────────────────────────────────────

__system_packages__add_repo_apt() {
  __system_packages__add_repo_apt__name="$1"
  __system_packages__add_repo_apt__config="$2"
  __system_packages__add_repo_apt__keyring="/etc/apt/keyrings/${__system_packages__add_repo_apt__name}.gpg"
  __system_packages__add_repo_apt__sources="/etc/apt/sources.list.d/${__system_packages__add_repo_apt__name}.list"

  [ -f "$__system_packages__add_repo_apt__sources" ] && return 0

  __system_packages__add_repo_apt__url=$(__system_packages__expand_placeholders "$(@get "$__system_packages__add_repo_apt__config" '.url')")
  __system_packages__add_repo_apt__gpg=$(__system_packages__expand_placeholders "$(@get "$__system_packages__add_repo_apt__config" '.gpg')")
  __system_packages__add_repo_apt__component=$(@get "$__system_packages__add_repo_apt__config" '.component')
  __system_packages__add_repo_apt__codename=$(@get "$__system_packages__add_repo_apt__config" '.codename' '')

  if ! @defined "$__system_packages__add_repo_apt__codename"; then
    __system_packages__add_repo_apt__codename="$__system_packages__os_codename"
  fi

  __system_packages__add_repo_apt__arch="$(xplat_arch)"

  sudo mkdir -p /etc/apt/keyrings
  curl -fsSL "$__system_packages__add_repo_apt__gpg" | sudo gpg --dearmor -o "$__system_packages__add_repo_apt__keyring"

  echo "deb [arch=$__system_packages__add_repo_apt__arch signed-by=$__system_packages__add_repo_apt__keyring] $__system_packages__add_repo_apt__url $__system_packages__add_repo_apt__codename $__system_packages__add_repo_apt__component" \
    | sudo tee "$__system_packages__add_repo_apt__sources" > /dev/null

  __system_packages__indexes_refreshed=false
}

# ── Repo setup: brew ─────────────────────────────────────────────

__system_packages__add_repo_brew() {
  __system_packages__add_repo_brew__tap=$(@get "$2" '.tap')
  @defined "$__system_packages__add_repo_brew__tap" || return 0

  brew tap "$__system_packages__add_repo_brew__tap" 2>/dev/null || true
}

# ── Repo setup: dnf ─────────────────────────────────────────────

__system_packages__add_repo_dnf() {
  __system_packages__add_repo_dnf__repo_file=$(@get "$2" '.repo_file' '')
  if @defined "$__system_packages__add_repo_dnf__repo_file"; then
    __system_packages__add_repo_dnf_from_file "$1" "$__system_packages__add_repo_dnf__repo_file"
    return
  fi

  __system_packages__add_repo_dnf_manual "$1" "$2"
}

__system_packages__add_repo_dnf_from_file() {
  __system_packages__add_repo_dnf_from_file__dest="/etc/yum.repos.d/${1}.repo"

  [ -f "$__system_packages__add_repo_dnf_from_file__dest" ] && return 0

  __system_packages__add_repo_dnf_from_file__repo_file=$(__system_packages__expand_placeholders "$2")
  sudo dnf config-manager addrepo --from-repofile="$__system_packages__add_repo_dnf_from_file__repo_file" 2>/dev/null \
    || sudo dnf config-manager --add-repo "$__system_packages__add_repo_dnf_from_file__repo_file"
}

__system_packages__add_repo_dnf_manual() {
  __system_packages__add_repo_dnf_manual__name="$1"
  __system_packages__add_repo_dnf_manual__dest="/etc/yum.repos.d/${1}.repo"

  [ -f "$__system_packages__add_repo_dnf_manual__dest" ] && return 0

  __system_packages__add_repo_dnf_manual__url=$(__system_packages__expand_placeholders "$(@get "$2" '.url')")
  __system_packages__add_repo_dnf_manual__gpg=$(__system_packages__expand_placeholders "$(@get "$2" '.gpg')")
  __system_packages__add_repo_dnf_manual__repo_name=$(@get "$2" '.name' "$1")

  sudo tee "$__system_packages__add_repo_dnf_manual__dest" > /dev/null <<EOF
[$__system_packages__add_repo_dnf_manual__name]
name=$__system_packages__add_repo_dnf_manual__repo_name
baseurl=$__system_packages__add_repo_dnf_manual__url
gpgcheck=1
gpgkey=$__system_packages__add_repo_dnf_manual__gpg
enabled=1
EOF

  sudo rpm --import "$__system_packages__add_repo_dnf_manual__gpg"
}

# ── Repo setup: pacman ──────────────────────────────────────────

__system_packages__add_repo_pacman() {
  __system_packages__add_repo_pacman__name="$1"

  if grep -q "^\[$__system_packages__add_repo_pacman__name\]" /etc/pacman.conf 2>/dev/null; then
    return 0
  fi

  __system_packages__add_repo_pacman__server=$(__system_packages__expand_placeholders "$(@get "$2" '.server')")
  __system_packages__add_repo_pacman__siglevel=$(@get "$2" '.siglevel' 'Optional TrustedOnly')
  __system_packages__add_repo_pacman__key=$(@get "$2" '.key' '')

  if @defined "$__system_packages__add_repo_pacman__key"; then
    sudo pacman-key --recv-keys "$__system_packages__add_repo_pacman__key"
    sudo pacman-key --lsign-key "$__system_packages__add_repo_pacman__key"
  fi

  sudo tee -a /etc/pacman.conf > /dev/null <<EOF

[$__system_packages__add_repo_pacman__name]
SigLevel = $__system_packages__add_repo_pacman__siglevel
Server = $__system_packages__add_repo_pacman__server
EOF

  __system_packages__indexes_refreshed=false
}

# ── Public API ───────────────────────────────────────────────────────

__system_packages__normalize_build_tool() {
  __system_packages__normalize_build_tool__dist="$(__system_packages__read_distro_id)"
  if [ "$1" != "build-essential" ]; then
    echo "$1"
    return 0
  fi
  case "$__system_packages__normalize_build_tool__dist" in
    ubuntu|debian|linuxmint|pop) echo build-essential ;;
    *) echo gcc ;;
  esac
}

system_packages_exists() {
  if [ "$1" = "build-essential" ] && command -v cc >/dev/null 2>&1; then
    return 0
  fi

  __system_packages__detect_distro || return 1
  __system_packages_exists__normalized=$(__system_packages__normalize_build_tool "$1")

  for __system_packages_exists__manager in $__system_packages__available; do
    if ! __system_packages__package_exists "$__system_packages_exists__manager" "$__system_packages_exists__normalized"; then
      continue
    fi

    return 0
  done

  return 1
}

: <<'DOC'
Returns success when the package is actually installed on the system.

This differs from system_packages_exists, which only reports whether a
package is *available* in a configured repo (e.g. apt-cache show). Install
skip-logic must query the installed-package database (dpkg/rpm/pacman/brew),
otherwise every repo-known package looks "installed" and is never installed.

Usage: system_packages_installed git
DOC
system_packages_installed() {
  if [ "$1" = "build-essential" ] && command -v cc >/dev/null 2>&1; then
    return 0
  fi

  __system_packages__detect_distro || return 1
  __system_packages_installed__normalized=$(__system_packages__normalize_build_tool "$1")

  for __system_packages_installed__manager in $__system_packages__available; do
    __system_packages_installed__cmd=$(__system_packages__cfg "$__system_packages_installed__manager" "installed")
    [ -z "$__system_packages_installed__cmd" ] && continue

    if $__system_packages_installed__cmd "$__system_packages_installed__normalized" >/dev/null 2>&1; then
      return 0
    fi
  done

  return 1
}

system_packages_install() {
  __system_packages_install__package="$1"
  __system_packages_install__version="${2:-}"

  # An explicit "latest" in the lockfile means "newest available", same
  # as leaving the version empty. Normalize it so we don't probe the host
  # manager for a literal version string of "latest".
  [ "$__system_packages_install__version" = "latest" ] && __system_packages_install__version=""

  if [ "$__system_packages_install__package" = "build-essential" ] && command -v cc >/dev/null 2>&1; then
    return 0
  fi

  __system_packages__detect_distro || return 1
  __system_packages_install__package=$(__system_packages__normalize_build_tool "$__system_packages_install__package")
  __system_packages__refresh_indexes

  __system_packages_install__manager=$(__system_packages__find_manager_for "$__system_packages_install__package") || return 1

  __system_packages__run_install "$__system_packages_install__manager" "$__system_packages_install__package" "$__system_packages_install__version"
}

system_packages_remove() {
  __system_packages__detect_distro || return 1

  __system_packages_remove__package=$(__system_packages__normalize_build_tool "$1")

  __system_packages_remove__remove_cmd=$(__system_packages__cfg "$(__system_packages__primary)" "remove")

  $__system_packages_remove__remove_cmd "$__system_packages_remove__package"
}

system_packages_update() {
  __system_packages__detect_distro || return 1

  __system_packages_update__update_cmd=$(__system_packages__cfg "$(__system_packages__primary)" "update")

  $__system_packages_update__update_cmd
}

: <<'DOC'
Configures a third-party package repository for the active manager.

The repo_json argument is a JSON object keyed by manager name (apt, dnf,
pacman). Only the entry matching the detected manager is used; others are
ignored. If the detected manager has no entry, this is a no-op.

Usage: system_packages_add_repo "$name" "$repo_json"
DOC
system_packages_add_repo() {
  __system_packages__detect_distro || return 1

  __system_packages_add_repo__manager="$(__system_packages__primary)"
  __system_packages_add_repo__config=$(@get "$2" ".\"$__system_packages_add_repo__manager\"")
  @defined "$__system_packages_add_repo__config" || return 0

  __system_packages_add_repo__handler=$(__system_packages__cfg "$__system_packages_add_repo__manager" "add_repo")
  [ -n "$__system_packages_add_repo__handler" ] || return 0

  "$__system_packages_add_repo__handler" "$1" "$__system_packages_add_repo__config"
}

: <<'DOC'
Returns the detected distro ID (e.g. ubuntu, fedora, macos).

Usage: system_packages_distro
DOC
system_packages_distro() {
  __system_packages__detect_distro || return 1
  echo "$__system_packages__distro"
}
