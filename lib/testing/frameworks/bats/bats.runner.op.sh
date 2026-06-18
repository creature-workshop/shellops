#!/usr/bin/env bash

# Bats runner plugin for Test Impact Analysis (TIA).

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh"

:<<'DOC'
Echoes the bats binary to run, preferring the project's vendored copy, then
shellops' own, then any bats on PATH; returns 1 (echoing nothing) when none is
found. A top-level helper shared by the run_* roles, not a contract role.
DOC
__bats__binary() {
  if [ -x "$PROJ/test/lib/bats-core/bin/bats" ]; then
    printf '%s' "$PROJ/test/lib/bats-core/bin/bats"
    return 0
  fi
  if [ -x "$SHELLOPS_DIR/test/lib/bats-core/bin/bats" ]; then
    printf '%s' "$SHELLOPS_DIR/test/lib/bats-core/bin/bats"
    return 0
  fi
  if command -v bats >/dev/null 2>&1; then
    command -v bats
    return 0
  fi
  return 1
}

:<<'DOC'
The bats framework runner; inner @-roles re-home to bats_<role> on load.
DOC
@runner.bats() {
  :<<'DOC'
Runs bats against the given $PROJ-relative test files, passing its exit code. The
leading suite config is unused -- bats runs exactly the files it is handed.
DOC
  @run_selected() {
    shift
    if [ "$#" -eq 0 ]; then
      error "bats_run_selected: no test files specified"
      return 1
    fi

    __bats_run_selected__bin="$(__bats__binary)"
    if [ -z "$__bats_run_selected__bin" ]; then
      error "bats_run_selected: no bats binary found"
      return 1
    fi

    "$__bats_run_selected__bin" "$@"
  }

  :<<'DOC'
Runs the whole bats suite under $PROJ/test, skipping vendored libs and hidden
paths. The suite config it is handed is unused.
DOC
  @run_all() {
    if [ ! -d "$PROJ/test" ]; then
      error "bats_run_all: no test directory at $PROJ/test"
      return 1
    fi

    __bats_run_all__bin="$(__bats__binary)"
    if [ -z "$__bats_run_all__bin" ]; then
      error "bats_run_all: no bats binary found"
      return 1
    fi

    find "$PROJ/test" -type f -name '*.bats' \
      -not -path '*/.*' -not -path '*/lib/bats-*/*' \
      -exec "$__bats_run_all__bin" {} +
  }

  :<<'DOC'
The manifest-facing JSON Schema fragment for a bats suite.
DOC
  @suite_schema() {
    cat "$SHELLOPS_DIR/lib/testing/frameworks/bats/suite.schema.json"
  }

  :<<'DOC'
The resolver-owned discovery strategies bats opts into.
DOC
  @strategies() {
    @arr sibling filename
  }

  :<<'DOC'
bats's default suite config, used when a manifest sets no overrides.
DOC
  @suite_defaults() {
    @obj \
      '.runner' "bats" \
      '.root' "test" \
      '.glob' "*.bats" \
      '.discovery' "$(@arr sibling filename)"
  }
}

# Desugar @runner.bats into the flat bats_<role> functions, then register under
# "bats". Guarded so a re-import sources the interpreter, desugars, and registers
# at most once.
command -v interpreter_load_runner >/dev/null 2>&1 \
  || import "$SHELLOPS_DIR/interpreter/api.sh"
command -v bats_run_selected >/dev/null 2>&1 \
  || interpreter_load_runner bats @runner.bats
testing_adapter_registered bats || testing_register_adapter bats
