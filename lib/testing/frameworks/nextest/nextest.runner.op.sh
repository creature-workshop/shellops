#!/usr/bin/env bash

# nextest runner plugin for Test Impact Analysis (TIA): cargo tests run under
# cargo-nextest, leaving a JUnit report behind.

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/log/api.sh" \
  "$SHELLOPS_DIR/lib/rust/tools.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"

# The tool config every run loads beneath the repository's own nextest config:
# it defines the profile a suite runs under, with the JUnit report enabled.
__nextest__TOOL_CONFIG="$SHELLOPS_DIR/lib/testing/frameworks/nextest/nextest.toml"

:<<'DOC'
The nextest profile the suite config names (`profile`), defaulting to "tia", the
profile the runner's tool config defines. A top-level helper shared by the run
roles and the report path.

args:
  $1  The effective suite config
DOC
__nextest__profile() {
  @get "$1" '.profile' 'tia'
}

:<<'DOC'
The absolute root of the workspace the suite runs in: the directory of the
manifest the suite config names, or $PROJ when it names none. A top-level
helper shared by the report path.

args:
  $1  The effective suite config
DOC
__nextest__workspace_root() {
  __nextest__workspace_root__manifest="$(__cargo__manifest_path "$1")"
  if [ -n "$__nextest__workspace_root__manifest" ]; then
    dirname "$__nextest__workspace_root__manifest"
    return 0
  fi
  printf '%s' "$PROJ"
}

:<<'DOC'
The absolute path of the JUnit report a run of the suite leaves behind:
junit.xml under nextest's store directory for the profile, which sits in the
workspace's target directory (CARGO_TARGET_DIR when set). This is the path the
escape join reads, so the writer's config and the reader agree on it here.

  __nextest__junit_path '{"manifest": "engine/Cargo.toml"}'
  -> $PROJ/engine/target/nextest/tia/junit.xml

args:
  $1  The effective suite config
DOC
__nextest__junit_path() {
  __nextest__junit_path__target="${CARGO_TARGET_DIR:-$(__nextest__workspace_root "$1")/target}"
  printf '%s/nextest/%s/junit.xml' \
    "$__nextest__junit_path__target" \
    "$(__nextest__profile "$1")"
}

:<<'DOC'
@map callback: one package name as the nextest filterset term selecting it.

args:
  $1  Package name (wrapped)
DOC
__nextest__package_term() {
  printf 'package(%s)' "$(@unwrap "$1")"
}

:<<'DOC'
The nextest filterset selecting the given packages: their package() terms
joined with |. The whole workspace is still built; only the run narrows.

  __nextest__filterset '["alpha","zeta"]'  ->  package(alpha) | package(zeta)

args:
  $1  Package names (struct array)
DOC
__nextest__filterset() {
  @join "$(@map __nextest__package_term "$1")" ' | '
}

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

:<<'DOC'
The nextest runner; inner @-roles re-home to nextest_<role> on load. Package
selection and crate discovery are cargo's, so a nextest suite selects and
discovers exactly as a cargo suite does and differs in how the run is narrowed
and what it leaves behind: the whole workspace is built and the run filtered to
the selected packages, so the features each crate is built with are the same
whether one package or all of them run, and a JUnit report lands at the suite's
report path.
DOC
@runner.nextest() {
  :<<'DOC'
Runs the packages owning the selected files (each a $PROJ-relative path) under
nextest, in the workspace named by the suite config. Only that workspace's own
members are selectable; with no member left to select, runs the whole suite.
Passes the exit code through.
DOC
  @run_selected() {
    __nextest_run_selected__cfg="$1"
    shift
    __nextest_run_selected__packages="$(__cargo__selected_packages "$__nextest_run_selected__cfg" "$@")" || return 1

    if [ "$(@len "$__nextest_run_selected__packages")" -eq 0 ]; then
      __nextest__run "$__nextest_run_selected__cfg"
      return
    fi

    __nextest__run "$__nextest_run_selected__cfg" \
      -E "$(__nextest__filterset "$__nextest_run_selected__packages")"
  }

  :<<'DOC'
Runs the whole workspace named by the suite config under nextest, passing the
exit code through.
DOC
  @run_all() {
    __nextest__run "$1"
  }

  :<<'DOC'
The manifest-facing JSON Schema fragment for a nextest suite.
DOC
  @suite_schema() {
    cat "$SHELLOPS_DIR/lib/testing/frameworks/nextest/suite.schema.json"
  }

  :<<'DOC'
The discovery strategies cargo opts into; a nextest suite is a cargo suite for
discovery purposes.
DOC
  @strategies() {
    cargo_strategies
  }

  :<<'DOC'
cargo's default suite config under this runner's id, run under the "tia"
profile.
DOC
  @suite_defaults() {
    @set "$(cargo_suite_defaults)" \
      '.runner' "nextest" \
      '.profile' "tia"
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
}

# Desugar @runner.nextest into the flat nextest_<role> functions, then register
# under "nextest". Guarded so a re-import sources the interpreter, desugars, and
# registers at most once.
command -v interpreter_load_runner >/dev/null 2>&1 \
  || import "$SHELLOPS_DIR/interpreter/api.sh"
command -v nextest_run_selected >/dev/null 2>&1 \
  || interpreter_load_runner nextest @runner.nextest
testing_adapter_registered nextest || testing_register_adapter nextest
