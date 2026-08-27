#!/usr/bin/env bash

:<<'DOC'
Test-only executable stubs for BATS.

An action reaches its collaborators as executables under $SHELLOPS_DIR, so a
test redirects them by building a stub tree and pointing SHELLOPS_DIR at it for
the duration of one call:

  setup() {
    load helpers/setup.bash
    load helpers/exec_stub.bash
    source "$SHELLOPS_DIR/actions/govern/suggest-version"
    exec_stub_reset
  }

  @test "..." {
    stub_exec cli/plan-version 'echo 1.3.0'
    SHELLOPS_DIR="$EXEC_STUBS" run main
  }

Source the action first: it is already loaded by the time SHELLOPS_DIR moves, so
only the runtime lookups inside it are redirected, not the imports.

Paths are given relative to the stub root, mirroring the layout the action
looks under -- 'action' for the dispatcher, 'cli/<name>' for a CLI. Stub bodies
are '#!/bin/sh' scripts, so single-quote them to keep $1 and $@ literal.
DOC

EXEC_STUBS=""

# Build an empty stub tree at $EXEC_STUBS, discarding any earlier one.
exec_stub_reset() {
  EXEC_STUBS="$BATS_TEST_TMPDIR/exec-stubs"
  rm -rf "$EXEC_STUBS"
  mkdir -p "$EXEC_STUBS/cli"
}

# Write an executable stub at $EXEC_STUBS/$1 with body $2.
stub_exec() {
  printf '#!/bin/sh\n%s\n' "$2" > "$EXEC_STUBS/$1"
  chmod +x "$EXEC_STUBS/$1"
}

# A stub that fails the test if the real step is ever reached.
stub_exec_forbidden() {
  stub_exec "$1" "echo '$1 should not have run' >&2; exit 1"
}
