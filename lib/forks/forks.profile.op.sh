#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/forks/api.sh"

:<<'DOC'
The forks profiler: one profile plugin. See lib/profile/api.sh for what the
roles mean.
DOC
@profile.forks() {
  @summary() {
    printf '%s\n' "Measures how many subprocesses a command spawns."
  }

  @needs() {
    @arr strace
  }

  @run() {
    forks__trace "$@"
  }

  @report() {
    forks__table "$1"
  }
}
