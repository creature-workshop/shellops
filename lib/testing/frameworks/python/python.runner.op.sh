#!/usr/bin/env bash

: <<'MODULE'
Python runner plugin for Test Impact Analysis (TIA): unittest by file, under
coverage.py when the suite names the packages to measure.
MODULE

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/binary.sh"

:<<'FUN'
Reads the suite config's project_dir: the $PROJ-relative directory the tests
import from and run in, for a repository whose Python lives below the root.
Defaults to the project root.

usage: __testing__frameworks__python__project_dir "$suite_cfg"
FUN
__testing__frameworks__python__project_dir() {
  @get "${1:-$(@obj)}" '.project_dir' "."
}

:<<'FUN'
Echoes the interpreter the suite runs under, from the suite config's
`interpreter`, or python3 when it names none. The value may be several words,
such as "uv run python", so callers expand it unquoted.

usage: __testing__frameworks__python__interpreter "$suite_cfg"
FUN
__testing__frameworks__python__interpreter() {
  @get "${1:-$(@obj)}" '.interpreter' "python3"
}

:<<'FUN'
Echoes the packages the suite measures coverage over, comma-joined for
coverage.py's --source, or nothing when the suite names none, in which case
the tests run without coverage.

  __testing__frameworks__python__sources '{"source": ["workshop", "dashboard"]}'  ->  workshop,dashboard
FUN
__testing__frameworks__python__sources() {
  @join "$(@get "${1:-$(@obj)}" '.source' "$(@arr)")" ","
}

:<<'FUN'
The absolute path coverage.py writes the suite's JSON report to: coverage.json
inside the suite's report_dir, joined under $PROJ. Shared by the run roles and
coverage_summary, so the writer and the reader agree on the location.

args:
  $1  The effective suite config
FUN
__testing__frameworks__python__report_path() {
  printf '%s/%s/coverage.json' "$PROJ" "$(@get "$1" '.report_dir' '.ops/cache/coverage/python')"
}

:<<'FUN'
Runs unittest in the suite's project dir with the arguments given, under
coverage.py when the suite names sources, and then writes the JSON report
coverage_summary reads. Passes unittest's exit code through; the report is
written whether or not the tests passed, since a failing run is one a reader
wants the numbers of.

args:
  $1  The effective suite config
  $@  The arguments to `python -m unittest`
FUN
__testing__frameworks__python__run() {
  __testing__frameworks__python__run__cfg="$1"
  shift
  __testing__frameworks__python__run__dir="$(__testing__frameworks__python__project_dir "$__testing__frameworks__python__run__cfg")"
  __testing__frameworks__python__run__interpreter="$(__testing__frameworks__python__interpreter "$__testing__frameworks__python__run__cfg")"
  __testing__frameworks__python__run__sources="$(__testing__frameworks__python__sources "$__testing__frameworks__python__run__cfg")"
  if ! @defined "$__testing__frameworks__python__run__sources"; then
    (
      cd "$PROJ/$__testing__frameworks__python__run__dir" || exit
      # shellcheck disable=SC2086  # the interpreter is one or several words on purpose
      $__testing__frameworks__python__run__interpreter -m unittest "$@"
    )
    return
  fi

  __testing__frameworks__python__run__report="$(__testing__frameworks__python__report_path "$__testing__frameworks__python__run__cfg")"
  mkdir -p "$(dirname "$__testing__frameworks__python__run__report")"
  (
    cd "$PROJ/$__testing__frameworks__python__run__dir" || exit
    # shellcheck disable=SC2086  # the interpreter is one or several words on purpose
    $__testing__frameworks__python__run__interpreter -m coverage run \
      --source="$__testing__frameworks__python__run__sources" \
      -m unittest "$@"
    __testing__frameworks__python__run__status=$?
    # shellcheck disable=SC2086
    $__testing__frameworks__python__run__interpreter -m coverage json -q -o "$__testing__frameworks__python__run__report" || exit
    exit "$__testing__frameworks__python__run__status"
  )
}

:<<'DOC'
The python framework runner; inner @-roles re-home to python_<role> on load.
DOC
@runner.python() {
  :<<'FUN'
Runs the given $PROJ-relative test files through unittest, which takes a file
path as the module to load. Zero files fail loudly, so a stale selection never
passes silently.
FUN
  @run_selected() {
    __python_run_selected__cfg="$1"
    shift
    if [ "$#" -eq 0 ]; then
      error "python_run_selected: no test files specified"
      return 1
    fi

    __testing__frameworks__python__run "$__python_run_selected__cfg" "$@"
  }

  :<<'FUN'
Runs the whole suite: unittest's discovery from the suite's root, with the
project dir as the top level the test modules import from.
FUN
  @run_all() {
    __testing__frameworks__python__run "$1" discover \
      -s "$(@get "$1" '.root' 'tests')" \
      -t . \
      -p "$(@get "$1" '.glob' 'test_*.py')"
  }

  :<<'FUN'
The manifest-facing JSON Schema fragment for a python suite.
FUN
  @suite_schema() {
    cat "$SHELLOPS_DIR/lib/testing/frameworks/python/suite.schema.json"
  }

  :<<'FUN'
The resolver-owned discovery strategies python opts into.
FUN
  @strategies() {
    @arr sibling filename
  }

  :<<'FUN'
python's default suite config: tests under tests/ named test_<stem>.py, run by
python3, measuring nothing until the suite names its sources.
FUN
  @suite_defaults() {
    @obj \
      '.runner' "python" \
      '.project_dir' "." \
      '.root' "tests" \
      '.glob' "test_*.py" \
      '.interpreter' "python3" \
      '.source' "$(@arr)" \
      '.report_dir' ".ops/cache/coverage/python" \
      '.discovery' "$(@arr sibling filename)"
  }

  :<<'FUN'
Prints the last run's coverage report, normalized to the shape lib/coverage/api.sh
works on (metric "lines"), with every file attributed to the suite the config
names (defaulting to this runner's id). Fails when no report exists yet, or
when the suite names no sources and so measured nothing.

args:
  $1  The effective suite config
FUN
  @coverage_summary() {
    __python_coverage_summary__report="$(__testing__frameworks__python__report_path "$1")"
    if [ ! -f "$__python_coverage_summary__report" ]; then
      error "python: no coverage report at $__python_coverage_summary__report; run a suite that names its source first"
      return 1
    fi

    @jq "$SHELLOPS_DIR/lib/testing/frameworks/python/report.jq" \
      "$(cat "$__python_coverage_summary__report")" \
      -L "$SHELLOPS_DIR/lib/coverage/jq" \
      --arg prefix "$(__testing__frameworks__python__project_dir "$1")" \
      --arg suite "$(@get "$1" '.suite' 'python')"
  }
}

: <<'DOC'
Desugars @runner.python into the flat python_<role> functions, then registers
it under "python". Guarded so a re-import sources the interpreter, desugars,
and registers at most once.
DOC
command -v interpreter__load_runner >/dev/null 2>&1 \
  || import "$SHELLOPS_DIR/interpreter/api.sh"
command -v python_run_selected >/dev/null 2>&1 \
  || interpreter__load_runner python @runner.python
@is_true "$(testing__adapter_registered python)" || testing__register_adapter python
