#!/usr/bin/env bash

# llvm-cov runner plugin for Test Impact Analysis (TIA): cargo tests run under
# cargo-llvm-cov, yielding region coverage.

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/log/api.sh" \
  "$SHELLOPS_DIR/lib/rust/tools.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh" \
  "$SHELLOPS_DIR/lib/testing/frameworks/nextest/nextest.runner.op.sh"

:<<'DOC'
The absolute path cargo-llvm-cov writes its JSON export to: llvm-cov.json inside
the suite's report_dir, joined under $PROJ. A top-level helper shared by the run
roles and coverage_summary, so the writer and the reader agree on the location.

args:
  $1  The effective suite config
DOC
__llvm_cov__report_path() {
  printf '%s/%s/llvm-cov.json' "$PROJ" "$(@get "$1" '.report_dir' 'target/coverage/llvm-cov')"
}

:<<'DOC'
The harness that drives the tests under coverage, from the suite config's
`harness`: "cargo" (cargo test, the default) or "nextest". A top-level helper
shared by the run roles and the escape join roles.

args:
  $1  The effective suite config
DOC
__llvm_cov__harness() {
  @get "$1" '.harness' 'cargo'
}

:<<'DOC'
Prints true when the suite drives its tests through nextest, false when
through cargo test.

args:
  $1  The effective suite config
DOC
__llvm_cov__under_nextest() {
  if [ "$(__llvm_cov__harness "$1")" = nextest ]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}

:<<'DOC'
Asserts the tools a run of the suite needs: cargo-llvm-cov and the llvm-tools
component always, cargo-nextest when it is the harness.

args:
  $1  The effective suite config
DOC
__llvm_cov__assert_tools() {
  rust_assert_cargo_tool cargo-llvm-cov || return 1
  rust_assert_rustup_component llvm-tools || return 1
  if [ "$(__llvm_cov__under_nextest "$1")" = true ]; then
    rust_assert_cargo_tool cargo-nextest || return 1
  fi
}

:<<'DOC'
Prints the cargo-llvm-cov subcommand the harness calls for, one line: "nextest"
under nextest, nothing under cargo test, whose run is llvm-cov's own.

args:
  $1  The effective suite config
DOC
__llvm_cov__subcommand() {
  if [ "$(__llvm_cov__under_nextest "$1")" = true ]; then
    printf 'nextest\n'
  fi
}

:<<'DOC'
Runs cargo-llvm-cov over the selection given as trailing arguments, after
asserting the tooling is provisioned. Under cargo test the selection is -p
pairs or --workspace; under nextest it is the nextest run arguments and a
filterset. The test run reports on stderr as the job log; the JSON export
lands at the suite's report path for coverage_summary to read. The ignore
patterns are joined with | into one --ignore-filename-regex. Passes the exit
code through. A top-level helper shared by the run roles.

args:
  $1  The effective suite config
  $@  Selection arguments
DOC
__llvm_cov__run() {
  __llvm_cov__run__cfg="$1"
  shift
  __llvm_cov__assert_tools "$__llvm_cov__run__cfg" || return 1

  __llvm_cov__run__report="$(__llvm_cov__report_path "$__llvm_cov__run__cfg")"
  mkdir -p "$(dirname "$__llvm_cov__run__report")"

  mapfile -t __llvm_cov__run__subcommand < <(__llvm_cov__subcommand "$__llvm_cov__run__cfg")
  mapfile -t __llvm_cov__run__cargo_args < <(__cargo__lines "$(__cargo__extra_args "$__llvm_cov__run__cfg")")
  __llvm_cov__run__ignore="$(@join "$(__cargo__ignore_patterns "$__llvm_cov__run__cfg")" '|')"

  __llvm_cov__run__args=(
    llvm-cov
    "${__llvm_cov__run__subcommand[@]}"
    "${__llvm_cov__run__cargo_args[@]}"
    --json
    --output-path "$__llvm_cov__run__report"
  )
  if @defined "$__llvm_cov__run__ignore"; then
    __llvm_cov__run__args+=(--ignore-filename-regex "$__llvm_cov__run__ignore")
  fi

  cargo "${__llvm_cov__run__args[@]}" "$@"
}

:<<'DOC'
Prints the selection arguments for the packages a narrowed run measures, one
per line, in the harness's own spelling. Under cargo test: the manifest, then
-p per package, or --workspace when no package is left. Under nextest: the
run arguments (whole workspace, profile, manifest) and the filterset narrowing
the run, or no filterset when no package is left.

args:
  $1  The effective suite config
  $2  Package names (struct array)
DOC
__llvm_cov__selection_args() {
  if [ "$(__llvm_cov__under_nextest "$1")" = true ]; then
    __nextest__run_args "$1"
    __nextest__selection_args "$2"
    return 0
  fi

  __cargo__manifest_args "$1"
  if @empty "$2"; then
    printf '%s\n' --workspace
    return 0
  fi
  __cargo__package_args "$2"
}

:<<'DOC'
Prints the arguments measuring the whole workspace, one per line, in the
harness's own spelling.

args:
  $1  The effective suite config
DOC
__llvm_cov__whole_workspace_args() {
  if [ "$(__llvm_cov__under_nextest "$1")" = true ]; then
    __nextest__run_args "$1"
    return 0
  fi

  printf '%s\n' --workspace
  __cargo__manifest_args "$1"
}

:<<'DOC'
The llvm-cov runner; inner @-roles re-home to llvm_cov_<role> on load. Package
selection and crate discovery are cargo's, so an llvm-cov suite selects and
discovers exactly as a cargo suite does and differs only in how the run is
instrumented and what it leaves behind. The suite's harness says which test
runner cargo-llvm-cov drives: cargo test, or nextest, which also leaves the
JUnit report the escape join reads from the same run.
DOC
@runner.llvm_cov() {
  :<<'DOC'
Runs the packages owning the selected files (each a $PROJ-relative path) under
cargo-llvm-cov, in the workspace named by the suite config. With no member left
to select, measures the whole workspace. Passes the exit code through.
DOC
  @run_selected() {
    __llvm_cov_run_selected__cfg="$1"
    shift
    __llvm_cov_run_selected__packages="$(__cargo__selected_packages "$__llvm_cov_run_selected__cfg" "$@")" || return 1

    mapfile -t __llvm_cov_run_selected__args < <(__llvm_cov__selection_args \
      "$__llvm_cov_run_selected__cfg" \
      "$__llvm_cov_run_selected__packages"
    )
    __llvm_cov__run "$__llvm_cov_run_selected__cfg" "${__llvm_cov_run_selected__args[@]}"
  }

  :<<'DOC'
Measures the whole workspace named by the suite config under cargo-llvm-cov,
passing the exit code through.
DOC
  @run_all() {
    mapfile -t __llvm_cov_run_all__args < <(__llvm_cov__whole_workspace_args "$1")
    __llvm_cov__run "$1" "${__llvm_cov_run_all__args[@]}"
  }

  :<<'DOC'
The manifest-facing JSON Schema fragment for an llvm-cov suite.
DOC
  @suite_schema() {
    cat "$SHELLOPS_DIR/lib/testing/frameworks/llvm_cov/suite.schema.json"
  }

  :<<'DOC'
The discovery strategies cargo opts into; an llvm-cov suite is a cargo suite for
discovery purposes.
DOC
  @strategies() {
    cargo_strategies
  }

  :<<'DOC'
cargo's default suite config under this runner's id, with the tests driven by
cargo test, the export written to target/coverage/llvm-cov and the
instrumented run made with --no-default-features --locked.
DOC
  @suite_defaults() {
    @set "$(cargo_suite_defaults)" \
      '.runner' "llvm_cov" \
      '.harness' "cargo" \
      '.report_dir' "target/coverage/llvm-cov" \
      '.cargo_args' "$(@arr --no-default-features --locked)"
  }

  :<<'DOC'
cargo's "native" discovery for every area at once.
DOC
  @discover_all() {
    cargo_discover_all "$@"
  }

  :<<'DOC'
cargo's "native" discovery for a single area.
DOC
  @discover() {
    cargo_discover "$@"
  }

  :<<'DOC'
How the escape join reads the JUnit the suite's run wrote: under nextest a
classname is a package, as it is for the nextest runner; under cargo test no
JUnit is written, and the join's default reading stands.

args:
  $1  The effective suite config
DOC
  @escape_key() {
    if [ "$(__llvm_cov__under_nextest "$1")" = true ]; then
      printf 'package\n'
    else
      printf 'file-path\n'
    fi
  }

  :<<'DOC'
The packages a selection of files (each a $PROJ-relative path) narrows the run
to under nextest, exactly as run_selected picks them; [] when it would measure
the whole workspace, and [] under cargo test, whose run leaves nothing for a
package key to join.

args:
  $1  The effective suite config
  $@  Test file paths, relative to $PROJ
DOC
  @selected_packages() {
    if [ "$(__llvm_cov__under_nextest "$1")" != true ]; then
      @arr
      return 0
    fi
    __cargo__selected_packages "$@"
  }

  :<<'DOC'
Prints the last run's coverage report, normalized to the shape lib/coverage/api.sh
works on (metric "regions"), with every file attributed to the suite the config
names (defaulting to this runner's id). Fails when no export exists yet.

args:
  $1  The effective suite config
DOC
  @coverage_summary() {
    __llvm_cov_coverage_summary__report="$(__llvm_cov__report_path "$1")"
    if [ ! -f "$__llvm_cov_coverage_summary__report" ]; then
      error "llvm_cov: no export at $__llvm_cov_coverage_summary__report; run the suite first"
      return 1
    fi

    @jq "$SHELLOPS_DIR/lib/testing/frameworks/llvm_cov/report.jq" \
      "$(cat "$__llvm_cov_coverage_summary__report")" \
      -L "$SHELLOPS_DIR/lib/coverage/jq" \
      --arg root "$PROJ" \
      --arg suite "$(@get "$1" '.suite' 'llvm_cov')"
  }
}

# Desugar @runner.llvm_cov into the flat llvm_cov_<role> functions, then register
# under "llvm_cov". Guarded so a re-import sources the interpreter, desugars, and
# registers at most once.
command -v interpreter_load_runner >/dev/null 2>&1 \
  || import "$SHELLOPS_DIR/interpreter/api.sh"
command -v llvm_cov_run_selected >/dev/null 2>&1 \
  || interpreter_load_runner llvm_cov @runner.llvm_cov
testing_adapter_registered llvm_cov || testing_register_adapter llvm_cov
