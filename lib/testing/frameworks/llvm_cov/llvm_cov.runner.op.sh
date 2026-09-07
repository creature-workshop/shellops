#!/usr/bin/env bash

# llvm-cov runner plugin for Test Impact Analysis (TIA): cargo tests run under
# cargo-llvm-cov, yielding region coverage.

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/log/api.sh" \
  "$SHELLOPS_DIR/lib/rust/tools.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"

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
Runs cargo-llvm-cov over the selection given as trailing arguments (-p pairs, or
--workspace), after asserting the tool and the llvm-tools component are
provisioned. The test run reports on stderr as the job log; the JSON export lands
at the suite's report path for coverage_summary to read. The ignore patterns are
joined with | into one --ignore-filename-regex. Passes the exit code through. A
top-level helper shared by the run roles.

args:
  $1  The effective suite config
  $@  Selection arguments
DOC
__llvm_cov__run() {
  __llvm_cov__run__cfg="$1"
  shift
  rust_assert_cargo_tool cargo-llvm-cov || return 1
  rust_assert_rustup_component llvm-tools || return 1

  __llvm_cov__run__report="$(__llvm_cov__report_path "$__llvm_cov__run__cfg")"
  mkdir -p "$(dirname "$__llvm_cov__run__report")"

  mapfile -t __llvm_cov__run__cargo_args < <(__cargo__lines "$(__cargo__extra_args "$__llvm_cov__run__cfg")")
  __llvm_cov__run__ignore="$(@join "$(__cargo__ignore_patterns "$__llvm_cov__run__cfg")" '|')"

  __llvm_cov__run__args=(
    llvm-cov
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
The llvm-cov runner; inner @-roles re-home to llvm_cov_<role> on load. Package
selection and crate discovery are cargo's, so an llvm-cov suite selects and
discovers exactly as a cargo suite does and differs only in how the run is
instrumented and what it leaves behind.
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

    mapfile -t __llvm_cov_run_selected__args < <(
      __cargo__manifest_args "$__llvm_cov_run_selected__cfg"
      __cargo__package_args "$__llvm_cov_run_selected__packages"
    )
    if [ "$(@len "$__llvm_cov_run_selected__packages")" -eq 0 ]; then
      __llvm_cov_run_selected__args+=(--workspace)
    fi

    __llvm_cov__run "$__llvm_cov_run_selected__cfg" "${__llvm_cov_run_selected__args[@]}"
  }

  :<<'DOC'
Measures the whole workspace named by the suite config under cargo-llvm-cov,
passing the exit code through.
DOC
  @run_all() {
    mapfile -t __llvm_cov_run_all__args < <(__cargo__manifest_args "$1")
    __llvm_cov__run "$1" --workspace "${__llvm_cov_run_all__args[@]}"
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
cargo's default suite config under this runner's id, with the export written to
target/coverage/llvm-cov and the instrumented run made with
--no-default-features --locked.
DOC
  @suite_defaults() {
    @set "$(cargo_suite_defaults)" \
      '.runner' "llvm_cov" \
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
