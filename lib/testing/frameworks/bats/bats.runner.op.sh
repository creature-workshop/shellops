#!/usr/bin/env bash

# Bats runner plugin for Test Impact Analysis (TIA).

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/binary.sh"

:<<'FUN'
Echoes the bats binary to run: the project's vendored copy, then shellops'
own, then any bats on PATH, per lib/testing/binary.sh. A top-level helper
shared by the run_* roles, not a contract role.
FUN
__testing__frameworks__bats__binary() {
  testing__resolve_binary bats \
    "$PROJ/test/lib/bats-core/bin/bats" \
    "$SHELLOPS_DIR/test/lib/bats-core/bin/bats"
}

:<<'FUN'
Echoes how many tests the suite runs at once, from the suite config's `jobs`,
or 1 when it names none. A top-level helper shared by the run_* roles, not a
contract role.

  __testing__frameworks__bats__jobs '{"jobs":24}'  ->  24
  __testing__frameworks__bats__jobs '{}'           ->  1

One is bats's own serial path and needs no GNU parallel, so a suite that names
no count runs exactly as it did before anyone chose one.
FUN
__testing__frameworks__bats__jobs() {
  @get __testing__frameworks__bats__jobs__out "$1" '.jobs' 1
  println "$__testing__frameworks__bats__jobs__out"
}

:<<'DOC'
The bats framework runner; inner @-roles re-home to bats_<role> on load.
DOC
@runner.bats() {
  :<<'FUN'
Runs bats against the given $PROJ-relative test files, passing its exit code.
bats runs exactly the files it is handed, as many at a time as the suite
config's `jobs` names.
FUN
  @run_selected() {
    __bats_run_selected__jobs="$(__testing__frameworks__bats__jobs "$1")"
    shift
    if [ "$#" -eq 0 ]; then
      error "bats_run_selected: no test files specified"
      return 1
    fi

    __bats_run_selected__bin="$(__testing__frameworks__bats__binary)"
    if ! @defined "$__bats_run_selected__bin"; then
      error "bats_run_selected: no bats binary found"
      return 1
    fi

    "$__bats_run_selected__bin" --jobs "$__bats_run_selected__jobs" "$@"
  }

  :<<'FUN'
Runs the whole bats suite under $PROJ/test, skipping vendored libs and hidden
paths, as many tests at a time as the suite config's `jobs` names. A hidden
path is one whose own name begins with a dot, so a project checked out below
a dotted directory is not mistaken for one and left with nothing to run.
FUN
  @run_all() {
    __bats_run_all__jobs="$(__testing__frameworks__bats__jobs "$1")"

    if [ ! -d "$PROJ/test" ]; then
      error "bats_run_all: no test directory at $PROJ/test"
      return 1
    fi

    __bats_run_all__bin="$(__testing__frameworks__bats__binary)"
    if ! @defined "$__bats_run_all__bin"; then
      error "bats_run_all: no bats binary found"
      return 1
    fi

    find "$PROJ/test" \
      \( -name '.*' -o -path '*/lib/bats-*' \) -prune \
      -o -type f -name '*.bats' \
      -exec "$__bats_run_all__bin" --jobs "$__bats_run_all__jobs" {} +
  }

  :<<'FUN'
The manifest-facing JSON Schema fragment for a bats suite.
FUN
  @suite_schema() {
    cat "$SHELLOPS_DIR/lib/testing/frameworks/bats/suite.schema.json"
  }

  :<<'FUN'
The resolver-owned discovery strategies bats opts into.
FUN
  @strategies() {
    @arr __at_out sibling filename
    println "$__at_out"
  }

  :<<'FUN'
bats's default suite config, used when a manifest sets no overrides.
FUN
  @suite_defaults() {
    @arr __at1 sibling filename
    @obj __at_out \
      '.runner' "bats" \
      '.root' "test" \
      '.glob' "*.bats" \
      '.discovery' "$__at1"
    println "$__at_out"
  }
}

# Desugar @runner.bats into the flat bats_<role> functions, then register under
# "bats". Guarded so a re-import sources the interpreter, desugars, and registers
# at most once.
command -v interpreter__load_runner >/dev/null 2>&1 \
  || import "$SHELLOPS_DIR/interpreter/api.sh"
command -v bats_run_selected >/dev/null 2>&1 \
  || interpreter__load_runner bats @runner.bats
@is_true "$(testing__adapter_registered bats)" || testing__register_adapter bats
