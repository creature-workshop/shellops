#!/usr/bin/env bash

: <<'MODULE'
node:test runner plugin for Test Impact Analysis (TIA): Node's own test
runner, `node --test`, over the files named.
MODULE

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/binary.sh"

:<<'FUN'
Reads the suite config's project_dir: the $PROJ-relative directory the tests
resolve their imports from. Defaults to the project root.

usage: __testing__frameworks__node_test__project_dir "$suite_cfg"
FUN
__testing__frameworks__node_test__project_dir() {
  @get "${1:-$(@obj)}" '.project_dir' "."
}

:<<'FUN'
Echoes the node binary to run: any node on PATH, per lib/testing/binary.sh.
Node is never vendored under node_modules, so PATH is the only candidate.

usage: __testing__frameworks__node_test__binary
FUN
__testing__frameworks__node_test__binary() {
  testing__resolve_binary node
}

:<<'FUN'
Runs `node --test` in the suite's project dir over the files given, passing
node's exit code through. Fails, saying so, when no node resolves.

args:
  $1  The effective suite config
  $@  The $PROJ-relative test files
FUN
__testing__frameworks__node_test__run() {
  __testing__frameworks__node_test__run__cfg="$1"
  shift
  __testing__frameworks__node_test__run__bin="$(__testing__frameworks__node_test__binary)"
  if ! @defined "$__testing__frameworks__node_test__run__bin"; then
    error "node_test: no node binary found"
    return 1
  fi

  (
    cd "$PROJ/$(__testing__frameworks__node_test__project_dir "$__testing__frameworks__node_test__run__cfg")" || exit
    "$__testing__frameworks__node_test__run__bin" --test "$@"
  )
}

:<<'FUN'
Echoes the suite's test files for a whole run, one per line: the files under
the suite's root whose name matches its glob, skipping node_modules and hidden
paths, in sorted order.

args:
  $1  The effective suite config
FUN
__testing__frameworks__node_test__all_files() {
  __testing__frameworks__node_test__all_files__root="$(@get "$1" '.root' '.')"
  (
    cd "$PROJ" || exit
    find "$__testing__frameworks__node_test__all_files__root" -mindepth 1 \
      \( -name '.*' -o -name node_modules \) -prune \
      -o -type f -name "$(@get "$1" '.glob' '*.test.js')" -print \
      | sed 's|^\./||' \
      | LC_ALL=C sort
  )
}

:<<'FUN'
Runs the whole suite: every file under the suite's root that matches its
glob. Fails when there is none, since a suite with no tests is a
misconfiguration and not a pass. A top-level helper the run_all role calls.

args:
  $1  The effective suite config
FUN
__testing__frameworks__node_test__run_whole() {
  mapfile -t __testing__frameworks__node_test__run_whole__files < <(__testing__frameworks__node_test__all_files "$1")
  if [ "${#__testing__frameworks__node_test__run_whole__files[@]}" -eq 0 ]; then
    error "node_test_run_all: no test files under $(@get "$1" '.root' '.') match $(@get "$1" '.glob' '*.test.js')"
    return 1
  fi

  __testing__frameworks__node_test__run "$1" "${__testing__frameworks__node_test__run_whole__files[@]}"
}

:<<'DOC'
The node_test framework runner; inner @-roles re-home to node_test_<role> on load.
DOC
@runner.node_test() {
  :<<'FUN'
Runs the given $PROJ-relative test files through `node --test`. Zero files
fail loudly, so a stale selection never passes silently.
FUN
  @run_selected() {
    __node_test_run_selected__cfg="$1"
    shift
    if [ "$#" -eq 0 ]; then
      error "node_test_run_selected: no test files specified"
      return 1
    fi

    __testing__frameworks__node_test__run "$__node_test_run_selected__cfg" "$@"
  }

  :<<'FUN'
Runs the whole suite: every file under the suite's root that matches its
glob, and fails when there is none.
FUN
  @run_all() {
    __testing__frameworks__node_test__run_whole "$1"
  }

  :<<'FUN'
The manifest-facing JSON Schema fragment for a node_test suite.
FUN
  @suite_schema() {
    cat "$SHELLOPS_DIR/lib/testing/frameworks/node_test/suite.schema.json"
  }

  :<<'FUN'
The resolver-owned discovery strategies node_test opts into.
FUN
  @strategies() {
    @arr sibling filename
  }

  :<<'FUN'
node_test's default suite config: *.test.js files anywhere under the root,
beside the code they test.
FUN
  @suite_defaults() {
    @obj \
      '.runner' "node_test" \
      '.project_dir' "." \
      '.root' "." \
      '.glob' "*.test.js" \
      '.discovery' "$(@arr sibling filename)"
  }
}

: <<'DOC'
Desugars @runner.node_test into the flat node_test_<role> functions, then
registers it under "node_test". Guarded so a re-import sources the
interpreter, desugars, and registers at most once.
DOC
command -v interpreter__load_runner >/dev/null 2>&1 \
  || import "$SHELLOPS_DIR/interpreter/api.sh"
command -v node_test_run_selected >/dev/null 2>&1 \
  || interpreter__load_runner node_test @runner.node_test
@is_true "$(testing__adapter_registered node_test)" || testing__register_adapter node_test
