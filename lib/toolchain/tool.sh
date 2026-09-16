#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

: <<'DOC'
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

The script channel (plugins/channels/script.channel.sh) provisions a tool
through its plugin when the tool's entry records one, and through the
installer script pair otherwise; ops install records the plugin's path the
way it records a script's, from shellops' plugins/tools and then the
project's scripts directory, the project's winning.
DOC

__toolchain__tool__ROLES="summary install uninstall installed"
__toolchain__tool__REQUIRED="install uninstall"

: <<'DOC'
Loads and registers the tool plugin <name>, whose file has been imported.
See kinds_load.
DOC
toolchain__tool__load() {
  kinds_load tool "$1" "$__toolchain__tool__ROLES" "$__toolchain__tool__REQUIRED"
}

: <<'DOC'
Finds and loads every tool plugin under <root>; a root that is not a
directory holds none. See kinds_scan.
DOC
toolchain__tool__load_all() {
  if [ ! -d "$1" ]; then
    return 0
  fi

  kinds_scan tool "$1" "$__toolchain__tool__ROLES" "$__toolchain__tool__REQUIRED"
}

: <<'DOC'
Prints the names of every tool plugin, as a struct array, in load order.
DOC
toolchain__tool__names() {
  kinds_names tool
}

: <<'DOC'
Prints true when a tool plugin is registered under <name>, false otherwise.
DOC
toolchain__tool__registered() {
  kinds_registered tool "$1"
}

: <<'DOC'
Prints true when a tool plugin is registered under <name> and answers
<role>, false when none is or it leaves that role out.

    toolchain__tool__answers cursor-agent installed  ->  true

Usage: toolchain__tool__answers <name> <role>
DOC
toolchain__tool__answers() {
  if @is_true "$(kinds_registered tool "$1")"; then
    kinds_answers tool "$1" "$2"
  else
    @false
  fi
}

: <<'DOC'
Prints the tool plugin <name>'s @summary, one line.
DOC
toolchain__tool__summary() {
  kinds_call tool "$1" summary
}

: <<'DOC'
Runs the tool plugin <name>'s @install over <requirements>, returning what
it returns.

Usage: toolchain__tool__install <name> <requirements>
DOC
toolchain__tool__install() {
  kinds_call tool "$1" install "$2"
}

: <<'DOC'
Runs the tool plugin <name>'s @uninstall over <requirements>, returning
what it returns.

Usage: toolchain__tool__uninstall <name> <requirements>
DOC
toolchain__tool__uninstall() {
  kinds_call tool "$1" uninstall "$2"
}

: <<'DOC'
Prints the tool plugin <name>'s @installed over <requirements>: true when
the pinned version is installed, false otherwise. Fails when the plugin
leaves the role out; ask toolchain__tool__answers first.

Usage: toolchain__tool__installed <name> <requirements>
DOC
toolchain__tool__installed() {
  kinds_call tool "$1" installed "$2"
}
