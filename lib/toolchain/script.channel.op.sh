#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/toolchain/tool.sh"

: <<'DOC'
Channel plugin for the tools shellops and a project provision themselves.
A project that keeps an installer script pair for a tool in its scripts
directory has the tool provisioned by that pair, and the script's exit
status is the tool's: an installer that ends in a failing command fails
the install, and `ops install` reports the tool as failed. Every other tool
is provisioned by the tool plugin registered under its name
(lib/toolchain/tool.sh).

Requirements:
  version           the pinned version, which a plugin reads
  installer_path    path to the project's installer script, when it keeps one
  uninstaller_path  path to the project's uninstaller script, likewise
DOC

: <<'FUN'
Provisions the tool $1 from its requirements $2: by the project's
installer script when the requirements name one, by the tool's plugin
otherwise.
FUN
__toolchain__script_channel__install() {
  @get __toolchain__script_channel__install__script "$2" '.installer_path' ''

  if @defined "$__toolchain__script_channel__install__script"; then
    __toolchain__script_channel__run_script "$1" "$2" "$__toolchain__script_channel__install__script"
  else
    toolchain__tool__install "$1" "$2"
  fi
}

: <<'FUN'
Removes the tool $1 from its requirements $2: by the project's uninstaller
script when the requirements name one, by the tool's plugin otherwise.
FUN
__toolchain__script_channel__uninstall() {
  @get __toolchain__script_channel__uninstall__script "$2" '.uninstaller_path' ''

  if @defined "$__toolchain__script_channel__uninstall__script"; then
    __toolchain__script_channel__run_script "$1" "$2" "$__toolchain__script_channel__uninstall__script"
  else
    toolchain__tool__uninstall "$1" "$2"
  fi
}

: <<'FUN'
Prints true when the tool $1 with requirements $2 is installed: as its
plugin judges when the plugin provisions it and answers @installed, and
otherwise by whether a command of its name is on PATH.

The plugin's answer is the difference between "the pinned build is
installed" and "a command of that name is on PATH", which a snap or a
distro package satisfies just as well.

  __toolchain__script_channel__installed tectonic '{"version":"0.15.0"}'  ->  true
FUN
__toolchain__script_channel__installed() {
  if @is_true "$(__toolchain__script_channel__plugin_judges "$1" "$2")"; then
    toolchain__tool__installed "$1" "$2"
  else
    @succeeds __toolchain__script_channel__installed__out __toolchain__script_channel__on_path "$1"
    println "$__toolchain__script_channel__installed__out"
  fi
}

: <<'FUN'
Records an installed tool's environment in the checkout by running its
installer, for a tool whose plugin can say it is installed: such an install
on a version already in the tools home puts it on PATH and into the env
fragment and does nothing else, which is what a checkout that skipped the
install is missing. A tool judged installed from PATH alone has no
environment to record and runs nothing.
FUN
__toolchain__script_channel__activate() {
  if @is_true "$(__toolchain__script_channel__plugin_judges "$1" "$2")"; then
    __toolchain__script_channel__install "$1" "$2"
  fi
}

: <<'FUN'
Prints true when the plugin of the tool $1 decides whether the tool is
installed, false otherwise: the requirements $2 name no installer script
of the project's, and the plugin answers @installed.
FUN
__toolchain__script_channel__plugin_judges() {
  @get __toolchain__script_channel__plugin_judges__script "$2" '.installer_path' ''

  if @defined "$__toolchain__script_channel__plugin_judges__script"; then
    @false __toolchain__script_channel__plugin_judges__out
    println "$__toolchain__script_channel__plugin_judges__out"
  else
    toolchain__tool__answers "$1" installed
  fi
}

: <<'FUN'
Sources the script $3 for the tool $1 with its requirements $2 in the
environment, and returns the script's status.
FUN
__toolchain__script_channel__run_script() {
  export SHELLOPS_TOOL_NAME="$1"
  export SHELLOPS_TOOL_REQUIREMENTS="$2"
  . "$3"
  __toolchain__script_channel__run_script__status=$?
  unset SHELLOPS_TOOL_NAME
  unset SHELLOPS_TOOL_REQUIREMENTS
  return "$__toolchain__script_channel__run_script__status"
}

: <<'FUN'
Succeeds when a command named $1 is on PATH, printing nothing either way.
FUN
__toolchain__script_channel__on_path() {
  command -v "$1" >/dev/null 2>&1
}

:<<'DOC'
The script channel: one channel plugin, which a lock may also name local.
See lib/toolchain/channel.sh for what the methods mean. It names no
dependency: sh is the one thing it needs, so it is always installed.
DOC
@channel.script() {
  @summary() {
    println "The tools shellops and a project provision themselves, by plugin or by the project's installer script."
  }

  @aliases() {
    @arr __channel_script__out local
    println "$__channel_script__out"
  }

  @install_tool() {
    __toolchain__script_channel__install "$@"
  }

  @uninstall_tool() {
    __toolchain__script_channel__uninstall "$@"
  }

  @probe() {
    __toolchain__script_channel__installed "$@"
  }

  @activate() {
    __toolchain__script_channel__activate "$@"
  }
}
