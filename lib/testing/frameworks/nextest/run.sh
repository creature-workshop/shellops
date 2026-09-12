#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/rust/tools.sh" \
  "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh" \
  "$SHELLOPS_DIR/lib/testing/frameworks/nextest/report.sh"

:<<'DOC'
Making a nextest run for a suite: the tool assertion, the arguments every run
takes, and the cargo invocation itself.
DOC

:<<'DOC'
Runs cargo-nextest over the whole workspace named by the suite config, with the
trailing arguments narrowing the run, after asserting the tool is provisioned.
The run reports on stderr as the job log and writes the JUnit report at the
suite's report path. A selection that reaches no test is a warning, never a
failure, as it is under cargo test. Passes the exit code through. A top-level
helper shared by the run roles.

args:
  $1  The effective suite config
  $@  Narrowing arguments
DOC
__nextest__run() {
  __nextest__run__cfg="$1"
  shift
  rust_assert_cargo_tool cargo-nextest || return 1

  mapfile -t __nextest__run__manifest_args < <(__cargo__manifest_args "$__nextest__run__cfg")
  mapfile -t __nextest__run__cargo_args < <(__cargo__lines "$(__cargo__extra_args "$__nextest__run__cfg")")

  cargo nextest run \
    --workspace \
    --profile "$(__nextest__profile "$__nextest__run__cfg")" \
    --tool-config-file "shellops:$__nextest__TOOL_CONFIG" \
    --no-tests=warn \
    "${__nextest__run__manifest_args[@]}" \
    "${__nextest__run__cargo_args[@]}" \
    "$@"
}
