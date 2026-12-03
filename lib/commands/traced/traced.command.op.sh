#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/commands/traced/api.sh"

:<<'DOC'
The traced command: a command run under strace. lib/commands/traced/api.sh
says how it is run; see lib/commands/api.sh for what the methods mean.
DOC
@command.traced() {
  :<<'FUN'
Says how the plugin runs a command, in one line.
FUN
  @summary() {
    println "Runs a command under strace and records the calls it makes."
  }

  :<<'FUN'
Prints the programs the plugin runs, as a struct array.
FUN
  @needs() {
    commands__traced__needs
  }

  :<<'FUN'
Prints true when this host can trace a command, false when it cannot.
FUN
  @permitted() {
    commands__traced__permitted
  }

  :<<'FUN'
Runs the command after the options $1 under strace, and returns the
command's own status.
FUN
  @run() {
    commands__traced__run "$@"
  }
}
