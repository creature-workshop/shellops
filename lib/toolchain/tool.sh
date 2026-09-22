#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

: <<'MODULE'
The tool kind: a tool ops install provisions through a plugin of its own,
where an installer script pair would otherwise stand.

A tool plugin is a plugin of kind tool (lib/kinds/api.sh says how a kind
loads), a file named <name>.tool.op.sh defining @tool.<name>() with these
roles, each handed the tool's ops.lock entry as a struct, the pinned
version under .version (ADR 000007):

  @summary                   What the tool is, in one line.
  @install <requirements>    Provisions the pinned version and puts it on
                             the recorded PATH. Non-zero fails the install.
  @uninstall <requirements>  Removes the pinned version.
  @installed <requirements>  Prints true when the pinned version is
                             installed, false otherwise. A plugin that
                             leaves it out is judged by its channel.

A plugin sits beside the module that installs its tool, lib/cursor_agent/
cursor-agent.tool.op.sh for the Cursor CLI, and importing this module loads
every one under lib/. The script channel (lib/toolchain/
script.channel.op.sh) provisions a tool through its plugin when one is
registered under the tool's name, and through the installer script pair
under plugins/tools otherwise.
MODULE

__toolchain__tool__ROLES="summary install uninstall installed"
__toolchain__tool__REQUIRED="install uninstall"

: <<'PUB_FUN'
Loads and registers the tool plugin <name>, whose file has been imported.
See kinds__load.
PUB_FUN
toolchain__tool__load() {
  kinds__load tool "$1" "$__toolchain__tool__ROLES" "$__toolchain__tool__REQUIRED"
}

: <<'PUB_FUN'
Finds and loads every tool plugin under <root>; a root that is not a
directory holds none. See kinds__scan.
PUB_FUN
toolchain__tool__load_all() {
  if [ ! -d "$1" ]; then
    return 0
  fi

  kinds__scan tool "$1" "$__toolchain__tool__ROLES" "$__toolchain__tool__REQUIRED"
}

: <<'PUB_FUN'
Prints the names of every tool plugin, as a struct array, in load order.
PUB_FUN
toolchain__tool__names() {
  kinds__names tool
}

: <<'PUB_FUN'
Prints true when a tool plugin is registered under <name>, false otherwise.
PUB_FUN
toolchain__tool__registered() {
  kinds__registered tool "$1"
}

: <<'PUB_FUN'
Prints true when a tool plugin is registered under <name> and answers
<role>, false when none is or it leaves that role out.

    toolchain__tool__answers cursor-agent installed  ->  true

Usage: toolchain__tool__answers <name> <role>
PUB_FUN
toolchain__tool__answers() {
  if @is_true "$(kinds__registered tool "$1")"; then
    kinds__answers tool "$1" "$2"
  else
    @false
  fi
}

: <<'PUB_FUN'
Prints the tool plugin <name>'s @summary, one line.
PUB_FUN
toolchain__tool__summary() {
  kinds__call tool "$1" summary
}

: <<'PUB_FUN'
Runs the tool plugin <name>'s @install over <requirements>, returning what
it returns.

Usage: toolchain__tool__install <name> <requirements>
PUB_FUN
toolchain__tool__install() {
  kinds__call tool "$1" install "$2"
}

: <<'PUB_FUN'
Runs the tool plugin <name>'s @uninstall over <requirements>, returning
what it returns.

Usage: toolchain__tool__uninstall <name> <requirements>
PUB_FUN
toolchain__tool__uninstall() {
  kinds__call tool "$1" uninstall "$2"
}

: <<'PUB_FUN'
Prints the tool plugin <name>'s @installed over <requirements>: true when
the pinned version is installed, false otherwise. Fails when the plugin
leaves the role out; ask toolchain__tool__answers first.

Usage: toolchain__tool__installed <name> <requirements>
PUB_FUN
toolchain__tool__installed() {
  kinds__call tool "$1" installed "$2"
}

toolchain__tool__load_all "$SHELLOPS_DIR/lib"
