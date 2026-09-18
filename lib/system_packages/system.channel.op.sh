#!/usr/bin/env bash

: <<'FUN'
Channel plugin for tools installed by the system package manager layer.

Requirements:
  version   preferred package version when supported by the host manager
  repo      per-manager third-party repo config (passed to system_packages_add_repo)
  needs     list of other system tools that must be installed first
DOC
FUN
function __system_channel__install() {
  local tool="$1"
  local requirements="$2"
  local version repo_json

  version=$(@get "$requirements" '.version' '')
  repo_json=$(@get "$requirements" '.repo' '')

  if @defined "$repo_json"; then
    system_packages_add_repo "$tool" "$repo_json"
  fi

  system_packages_install "$tool" "$version"
}

function __system_channel__uninstall() {
  local tool="$1"
  system_packages_remove "$tool"
}

: <<'FUN'
Prints true when the host's package manager reports the package installed.

  __system_channel__installed git  ->  true
FUN
__system_channel__installed() {
  @succeeds system_packages_installed "$1"
}

:<<'DOC'
The system channel: one channel plugin. See lib/toolchain/channel.sh for
what the roles mean.
DOC
@channel.system() {
  @summary() {
    printf '%s\n' "Packages from the host's own package manager."
  }

  @install_tool() {
    __system_channel__install "$@"
  }

  @uninstall_tool() {
    __system_channel__uninstall "$@"
  }

  @probe() {
    __system_channel__installed "$@"
  }
}
