#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/toolchain/tool.sh"

: <<'DOC'
Channel plugin for the tools shellops and a project provision themselves,
from `plugins/tools` and the project's scripts directory: through the
tool's plugin (lib/toolchain/tool.sh) when its entry records one, and
otherwise through its installer script pair, whose exit status is the
tool's: an installer that ends in a failing command fails the install, and
`ops install` reports the tool as failed.

Requirements:
  version           the pinned version, which a plugin reads
  plugin_path       path to the tool plugin, for a tool that has one
  installer_path    path to the installer script, for a tool that has none
  uninstaller_path  path to the uninstaller script, likewise
DOC

: <<'DOC'
Provisions the tool $1 from its requirements $2: by its plugin when the
entry records one, by its installer script otherwise.
DOC
__script_channel__install() {
  __script_channel__load_plugin "$1" "$2" || return 1

  if @is_true "$(toolchain__tool__registered "$1")"; then
    toolchain__tool__install "$1" "$2"
  else
    __script_channel__run_script "$1" "$2" "$(@get "$2" '.installer_path')"
  fi
}

: <<'DOC'
Removes the tool $1 from its requirements $2: by its plugin when the entry
records one, by its uninstaller script otherwise.
DOC
__script_channel__uninstall() {
  __script_channel__load_plugin "$1" "$2" || return 1

  if @is_true "$(toolchain__tool__registered "$1")"; then
    toolchain__tool__uninstall "$1" "$2"
  else
    __script_channel__run_script "$1" "$2" "$(@get "$2" '.uninstaller_path')"
  fi
}

: <<'DOC'
Prints true when the tool $1 with requirements $2 is installed: as its
plugin judges when it has one answering @installed, and otherwise by
whether a command of its name is on PATH.
DOC
__script_channel__installed() {
  __script_channel__load_plugin "$1" "$2" || return 1

  if @is_true "$(toolchain__tool__answers "$1" installed)"; then
    toolchain__tool__installed "$1" "$2"
  else
    @succeeds __script_channel__on_path "$1"
  fi
}

: <<'DOC'
Imports and registers the plugin the requirements $2 record for the tool
$1, when they record one; a plugin already registered is left as it is,
and a tool the scripts serve loads nothing. Fails when the plugin does not
load.
DOC
__script_channel__load_plugin() {
  __script_channel__load_plugin__path="$(@get "$2" '.plugin_path' '')"
  @defined "$__script_channel__load_plugin__path" || return 0

  import "$__script_channel__load_plugin__path" || return 1
  toolchain__tool__load "$1"
}

: <<'DOC'
Sources the script $3 for the tool $1 with its requirements $2 in the
environment, and returns the script's status.
DOC
__script_channel__run_script() {
  export SHELLOPS_TOOL_NAME="$1"
  export SHELLOPS_TOOL_REQUIREMENTS="$2"
  . "$3"
  __script_channel__run_script__status=$?
  unset SHELLOPS_TOOL_NAME
  unset SHELLOPS_TOOL_REQUIREMENTS
  return "$__script_channel__run_script__status"
}

: <<'DOC'
Succeeds when a command named $1 is on PATH, printing nothing either way.
DOC
__script_channel__on_path() {
  command -v "$1" >/dev/null 2>&1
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
