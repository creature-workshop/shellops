#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
The kind command: its methods, and loading its plugins. lib/commands/api.sh
says what a plugin is and what each method means.
FRAGMENT

# CONST: The methods a plugin of the kind may define.
__commands__METHODS="summary needs permitted run"

# CONST: The methods every plugin of the kind defines.
__commands__REQUIRED="summary permitted run"

: <<'PUB_FUN'
Loads and registers the plugin <name>, whose file has been imported. See
kinds__load.

Usage: commands__load <name>
PUB_FUN
commands__load() {
  kinds__load command "$1" "$__commands__METHODS" "$__commands__REQUIRED"
}

: <<'PUB_FUN'
Prints the names of every plugin of the kind, as a struct array, in load
order.

  commands__names  ->  ["traced"]
PUB_FUN
commands__names() {
  kinds__names command
}

: <<'PUB_FUN'
Prints the plugin <name>'s @summary: how it runs a command, in one line.

Usage: commands__summary <name>
PUB_FUN
commands__summary() {
  kinds__call command "$1" summary
}

: <<'PUB_FUN'
Returns 0 and prints nothing when every program the plugin <name> runs is
on the PATH. Otherwise it prints what is missing and what installs it, and
returns 1. See kinds__assert_needs.

Usage: commands__assert_needs <name> || exit 1
PUB_FUN
commands__assert_needs() {
  kinds__assert_needs command "$1"
}

: <<'PUB_FUN'
Prints true when this host can run a command the way the plugin <name>
does, false when it cannot.

  commands__permitted traced  ->  true

Usage: commands__permitted <name>
PUB_FUN
commands__permitted() {
  kinds__call command "$1" permitted
}

: <<'PUB_FUN'
Runs <command> the way the plugin <name> does, and returns the command's
own status. <options> is a struct, and the plugin's documentation lists the
members it reads.

  commands__run traced "$options" bats test/string.api.bats

Usage: commands__run <name> <options> <command...>
PUB_FUN
commands__run() {
  __commands__run__name="$1"
  shift
  kinds__call command "$__commands__run__name" run "$@"
}
