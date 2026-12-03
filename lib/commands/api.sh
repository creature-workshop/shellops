#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/commands/_kind.sh" \
  "$SHELLOPS_DIR/lib/commands/traced/api.sh" \
  "$SHELLOPS_DIR/lib/commands/traced/traced.command.op.sh"

: <<'MODULE'
Commands: the ways there are to run a command. Each way runs the command it
is given and returns that command's status, and adds one thing around the
run, such as a record of the calls the command made.

A way to run a command is a plugin of kind command (lib/kinds/api.sh says
how a kind loads): a file named <name>.command.op.sh defining
@command.<name>() with these methods:

  @summary             How the plugin runs a command, in one line.
  @needs               The programs the plugin runs, as a struct array.
                       Optional.
  @permitted           Prints true when this host can run a command this
                       way, false when it cannot.
  @run <options> <command...>
                       Runs the command this way and returns the command's
                       own status. <options> is a struct, and the
                       plugin's documentation lists the members it reads.

The plugins: traced, a command run under strace, which records the calls
the command makes and returns when the command exits. Importing this
module loads every plugin under lib/commands. Loading a plugin starts about
a hundred processes, so a module on the path of every ops command imports
this one when it first runs a command, not when it is imported itself.

  commands__run traced "$options" bats test/string.api.bats
MODULE

commands__load traced
