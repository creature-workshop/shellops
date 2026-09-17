#!/usr/bin/env bash

: <<'DOC'
Channel plugin for installer scripts sourced from `plugins/tools`. A
script's exit status is the tool's: an installer that ends in a failing
command fails the install, and `ops install` reports the tool as failed.

Requirements:
  installer_path    path to the installer script
  uninstaller_path  path to the uninstaller script
DOC

function __script_channel__install() {
  local tool="$1"
  local requirements="$2"
  local script
  script=$(@get "$requirements" '.installer_path')

  export SHELLOPS_TOOL_NAME="$tool"
  export SHELLOPS_TOOL_REQUIREMENTS="$requirements"
  # shellcheck disable=SC1090
  source "$script"
  local status=$?
  unset SHELLOPS_TOOL_NAME
  unset SHELLOPS_TOOL_REQUIREMENTS
  return "$status"
}

function __script_channel__uninstall() {
  # shellcheck disable=SC2034
  local tool="$1"
  local requirements="$2"
  local script
  script=$(@get "$requirements" '.uninstaller_path')

  export SHELLOPS_TOOL_NAME="$tool"
  export SHELLOPS_TOOL_REQUIREMENTS="$requirements"
  # shellcheck disable=SC1090
  source "$script"
  local status=$?
  unset SHELLOPS_TOOL_NAME
  unset SHELLOPS_TOOL_REQUIREMENTS
  return "$status"
}

: <<'DOC'
Prints true when the tool's own library judges the pinned version installed.

A script-channel tool is paired with a library that knows where the tool lands
and which version sits there: lib/tectonic/api.sh answers tectonic_installed
<version> by reading the tools home. Asking it is the difference between "the
pinned build is installed" and "a command of that name is on PATH", which a
snap or a distro package satisfies just as well.

A tool with no such library, or whose library declares no <tool>_installed,
falls back to the name being on PATH.

The library is loaded here rather than in a helper, because a helper called in
a command substitution would load it into that subshell and leave the caller
with a name it cannot call.

  __script_channel__installed tectonic '{"version":"0.15.0"}'  ->  true
DOC
__script_channel__installed() {
  __script_channel__installed__api="$SHELLOPS_DIR/lib/$1/api.sh"
  __script_channel__installed__fn="${1}_installed"

  if [ -f "$__script_channel__installed__api" ]; then
    import "$__script_channel__installed__api"
  fi

  if __script_channel__on_path "$__script_channel__installed__fn"; then
    "$__script_channel__installed__fn" "$(@get "$2" '.version' '')"
    return 0
  fi

  @succeeds __script_channel__on_path "$1"
}

: <<'DOC'
Succeeds when a command of the name is resolvable, printing nothing either way.
DOC
__script_channel__on_path() {
  command -v "$1" >/dev/null 2>&1
}

: <<'DOC'
Records an installed tool's environment in the checkout by running its
installer, for a tool whose library answered __script_channel__installed. A
library that answers <tool>_installed installs idempotently: <tool>_install on
a version already in the tools home puts it on PATH and into the env fragment
and does nothing else, which is what a checkout that skipped the install is
missing. A tool judged installed from PATH alone has no environment to record
and runs nothing.
DOC
__script_channel__activate() {
  __script_channel__activate__api="$SHELLOPS_DIR/lib/$1/api.sh"

  if [ -f "$__script_channel__activate__api" ]; then
    import "$__script_channel__activate__api"
  fi

  if __script_channel__on_path "${1}_installed"; then
    __script_channel__install "$1" "$2"
  fi
}

register_channel \
  --name "script" \
  --name "local" \
  --installer __script_channel__install \
  --uninstaller __script_channel__uninstall \
  --probe __script_channel__installed \
  --activate __script_channel__activate
