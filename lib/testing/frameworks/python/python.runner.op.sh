#!/usr/bin/env bash

: <<'MODULE'
Python runner plugin for Test Impact Analysis (TIA): unittest by file, under
coverage.py when the suite names the packages to measure.
MODULE

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/coverage/api.sh" \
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
Echoes the test framework the suite runs its files through, unittest or
pytest, from the suite config's `framework`, or unittest when it names none.
Fails, naming the value, on anything else, since the name becomes the module
`python -m` runs.

  __testing__frameworks__python__framework '{"framework": "pytest"}'  ->  pytest
FUN
__testing__frameworks__python__framework() {
  __testing__frameworks__python__framework__name="$(@get "${1:-$(@obj)}" '.framework' "unittest")"
  case "$__testing__frameworks__python__framework__name" in
    unittest|pytest) println "$__testing__frameworks__python__framework__name" ;;
    *)
      error "python: framework must be unittest or pytest, not '$__testing__frameworks__python__framework__name'"
      return 1
      ;;
  esac
}

:<<'FUN'
Echoes the arguments that run the whole suite under the framework: unittest's
discovery from the suite's root with the project dir as the top level, or
pytest over the root, which collects by its own rules.

args:
  $1  The effective suite config
FUN
__testing__frameworks__python__whole_suite_args() {
  if [ "$(__testing__frameworks__python__framework "$1")" = pytest ]; then
    println "$(@get "$1" '.root' 'tests')"
    return 0
  fi

  printf 'discover\n-s\n%s\n-t\n.\n-p\n%s\n' "$(@get "$1" '.root' 'tests')" "$(@get "$1" '.glob' 'test_*.py')"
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
Prints a file's path relative to the workspace root: coverage.py spells it
relative to where it ran, the suite's project dir, which is put in front of
it unless that is the root.

  __testing__frameworks__python__rooted app workshop/plan.py  ->  app/workshop/plan.py
  __testing__frameworks__python__rooted . workshop/plan.py    ->  workshop/plan.py
FUN
__testing__frameworks__python__rooted() {
  case "$1" in
    .|"") println "$2" ;;
    *) println "$1/$2" ;;
  esac
}

:<<'FUN'
@reduce callback: writes one file of coverage.py's report into the report's
files object, keyed by its workspace-relative path, as a coverage__file_entry
attributed to the suite and this runner.

args:
  $1  The files object so far
  $2  One entry of coverage.py's files: {key: <path>, value: {summary: {covered_lines, num_statements}}}
  $3  The suite's project dir
  $4  The suite's name
FUN
__testing__frameworks__python__file_entry() {
  __testing__frameworks__python__file_entry__path="$(__testing__frameworks__python__rooted "$3" "$(@get "$2" '.key')")"
  __testing__frameworks__python__file_entry__entry="$(coverage__file_entry \
    "$(@get "$2" '.value.summary.covered_lines' 0)" \
    "$(@get "$2" '.value.summary.num_statements' 0)" \
    "$4" \
    python
  )"
  @set "$1" ".\"$__testing__frameworks__python__file_entry__path\"" "$__testing__frameworks__python__file_entry__entry"
}

:<<'FUN'
Prints coverage.py's JSON report as the report shape lib/coverage/api.sh
gates on: coverage.py counts statements, so the metric is lines; each file is
keyed by its workspace-relative path and attributed to the suite.

args:
  $1  coverage.py's report, as it wrote it
  $2  The suite's project dir
  $3  The suite's name
FUN
__testing__frameworks__python__normalized() {
  __testing__frameworks__python__normalized__files="$(@reduce __testing__frameworks__python__file_entry \
    "$(@entries "$(@get "$1" '.files' "$(@obj)")")" \
    "$(@obj)" \
    "$2" \
    "$3"
  )"
  coverage__report lines \
    "$__testing__frameworks__python__normalized__files" \
    "$(@get "$1" '.totals.covered_lines' 0)" \
    "$(@get "$1" '.totals.num_statements' 0)"
}

:<<'FUN'
Runs the suite's framework in the suite's project dir with the arguments
given, under coverage.py when the suite names sources, and then writes the
JSON report coverage_summary reads. Passes the framework's exit code through;
the report is written whether or not the tests passed, since a failing run is
one a reader wants the numbers of.

args:
  $1  The effective suite config
  $@  The arguments to `python -m <framework>`
FUN
__testing__frameworks__python__run() {
  __testing__frameworks__python__run__cfg="$1"
  shift
  __testing__frameworks__python__run__dir="$(__testing__frameworks__python__project_dir "$__testing__frameworks__python__run__cfg")"
  __testing__frameworks__python__run__interpreter="$(__testing__frameworks__python__interpreter "$__testing__frameworks__python__run__cfg")"
  __testing__frameworks__python__run__framework="$(__testing__frameworks__python__framework "$__testing__frameworks__python__run__cfg")" || return 1
  __testing__frameworks__python__run__sources="$(__testing__frameworks__python__sources "$__testing__frameworks__python__run__cfg")"
  if ! @defined "$__testing__frameworks__python__run__sources"; then
    (
      cd "$PROJ/$__testing__frameworks__python__run__dir" || exit
      # shellcheck disable=SC2086  # the interpreter is one or several words on purpose
      $__testing__frameworks__python__run__interpreter -m "$__testing__frameworks__python__run__framework" "$@"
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
      -m "$__testing__frameworks__python__run__framework" "$@"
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
Runs the given $PROJ-relative test files through the suite's framework; both
take a file path as a test module. Zero files fail loudly, so a stale
selection never passes silently.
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
Runs the whole suite: unittest's discovery from the suite's root with the
project dir as the top level, or pytest over the root.
FUN
  @run_all() {
    mapfile -t __python_run_all__args < <(__testing__frameworks__python__whole_suite_args "$1")
    __testing__frameworks__python__run "$1" "${__python_run_all__args[@]}"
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
python3 through unittest, measuring nothing until the suite names its sources.
FUN
  @suite_defaults() {
    @obj \
      '.runner' "python" \
      '.project_dir' "." \
      '.root' "tests" \
      '.glob' "test_*.py" \
      '.interpreter' "python3" \
      '.framework' "unittest" \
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

    __testing__frameworks__python__normalized \
      "$(cat "$__python_coverage_summary__report")" \
      "$(__testing__frameworks__python__project_dir "$1")" \
      "$(@get "$1" '.suite' 'python')"
  }
}

