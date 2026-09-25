#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/resolver.sh" \
  "$SHELLOPS_DIR/lib/testing/trace/_tracer.sh" \
  "$SHELLOPS_DIR/lib/testing/trace/_observation.sh" \
  "$SHELLOPS_DIR/lib/testing/trace/location.sh" \
  "$SHELLOPS_DIR/lib/time/api.sh"

: <<'FRAGMENT'
The trace map: every test of every file-keyed suite run one file at a time
under the tracer, and what each one touched, as one struct keyed by the
commit it ran at. Each test file runs in a fresh process the caller names
(ops test suite <name> <file>, for the CLI), and only that process's
descendants count, so what it loads to start is not the test's dependency.

The map is kept after every file, so a run cut short leaves the map it
had.

  testing__trace__map   the map for a set of suites, every test run traced
FRAGMENT

: <<'CONST'
How one test file's run under the tracer ended: the words an entry's status
carries, the schema's status set.
CONST
@enum __testing__trace__map__STATUS PASSED FAILED

: <<'CONST'
The program that plans a run: the map's suites as the run starts, and the
files to trace in sorted order.
CONST
__testing__trace__map__PLAN="$SHELLOPS_DIR/lib/testing/trace/plan.jq"

: <<'PUB_FUN'
Records the map for the effective <suites>: every test file of every
traceable suite (one whose runner joins escapes by file path, with a root
to enumerate under) run on its own under the tracer by the given command,
in sorted order. Each entry names the commit it was traced at, the map's
own. The map is kept, as file and note, after every file traced, so a run
cut short leaves the map it had. Fails when the host cannot trace; stops,
keeping what it has, when a test's run ends by a signal, since what that
test read is incomplete. A failing test still records what it read, with
its status.

  testing__trace__map "$suites" "$SHELLOPS_DIR/cli/test" suite
  ->  {"commit": "9fa43442...", "recorded_at": "2026-09-18T20:00:00Z",
       "tracer": "strace", "suites": {"unit": {"runner": "bats", "tests": {
         "test/string.api.bats": {"commit": "9fa43442...", "status": "passed",
                                  "reads": [...], ...}}}}}

args:
  $1  The effective suites (from testing__effective_suites)
  $@  The command that runs one file of a suite, given the suite name and
      the file as its last two arguments
PUB_FUN
testing__trace__map() {
  __testing__trace__map__all="$1"
  shift
  if @is_zero "$#"; then
    error "testing/trace: no command to run a test file with."
    return 1
  fi
  if @is_false "$(__testing__trace__permitted)"; then
    error "testing/trace: this host cannot trace: strace is missing, or ptrace is not permitted here."
    return 1
  fi

  __testing__trace__map__at="$(__testing__trace__map__commit)"
  __testing__trace__map__traceable="$(@reduce __testing__trace__map__suite \
    "$(@entries "$__testing__trace__map__all")" \
    "$(@obj)"
  )" || return 1
  __testing__trace__map__plan="$(__testing__trace__map__plan \
    "$__testing__trace__map__traceable"
  )" || return 1
  log "testing/trace: $(@len "$(@get "$__testing__trace__map__plan" '.work')") file(s) to trace."

  __testing__trace__map__start="$(@obj \
    '.commit' "$__testing__trace__map__at" \
    '.recorded_at' "$(@wrap "$(time__utc_timestamp)")" \
    '.tracer' "$(@wrap strace)" \
    '.suites' "$(@get "$__testing__trace__map__plan" '.suites')"
  )"
  __testing__trace__map__trace_each \
    "$__testing__trace__map__start" \
    "$(@get "$__testing__trace__map__plan" '.work')" \
    "$(@arr "$@")"
}

: <<'FUN'
The commit the map is recorded at, as a struct string, or null outside CI.
FUN
__testing__trace__map__commit() {
  if @defined "${CI_COMMIT_SHA:-}"; then
    @wrap "$CI_COMMIT_SHA"
  else
    @null
  fi
}

: <<'FUN'
@reduce callback: one suite's runner and test files added to the traceable
suites under its name, or the suites unchanged for a suite the trace
cannot key.

args:
  $1  The traceable suites so far ({<name>: {runner, files}})
  $2  The suite entry ({key, value})
FUN
__testing__trace__map__suite() {
  @let "$2" __testing__trace__map__suite__ key value
  __testing__trace__map__suite__name="$__testing__trace__map__suite__key"
  __testing__trace__map__suite__cfg="$__testing__trace__map__suite__value"
  @unlet __testing__trace__map__suite__ key value
  __testing__trace__map__suite__runner="$(@get \
    "$__testing__trace__map__suite__cfg" \
    '.runner' \
    "$__testing__trace__map__suite__name"
  )"

  __testing__trace__map__suite__traceable="$(__testing__trace__map__traceable \
    "$__testing__trace__map__suite__runner" \
    "$__testing__trace__map__suite__cfg"
  )"
  if @is_false "$__testing__trace__map__suite__traceable"; then
    log "testing/trace: suite '$__testing__trace__map__suite__name' is not keyed by file path; not traced."
    printf '%s\n' "$1"
    return 0
  fi

  __testing__trace__map__suite__files="$(__testing__trace__map__files \
    "$__testing__trace__map__suite__cfg"
  )" || return 1
  log "testing/trace: suite '$__testing__trace__map__suite__name' via runner '$__testing__trace__map__suite__runner' has $(@len "$__testing__trace__map__suite__files") file(s)."
  @set "$1" ".\"$__testing__trace__map__suite__name\"" "$(@obj \
    '.runner' "$(@wrap "$__testing__trace__map__suite__runner")" \
    '.files' "$__testing__trace__map__suite__files"
  )"
}

: <<'FUN'
Prints true when a suite can be traced one file at a time: its runner is
registered and joins escapes by file path, and the suite has a root to
enumerate its files under.

args:
  $1  The runner
  $2  The effective suite config
FUN
__testing__trace__map__traceable() {
  if @is_false "$(testing__adapter_registered "$1")"; then
    @false
    return 0
  fi
  if [ "$(testing__runner_escape_key "$1" "$2")" != file-path ]; then
    @false
    return 0
  fi
  @succeeds @defined "$(@get "$2" '.root' '')"
}

: <<'FUN'
The test files a suite has in full, as a struct array of $PROJ-relative
paths: the tracked files under its root that its patterns keep.

args:
  $1  The effective suite config
FUN
__testing__trace__map__files() {
  testing__glob_files \
    "$(@arr "$(@get "$1" '.root')")" \
    "$(testing__suite_patterns "$1" '.glob')" \
    "$(testing__suite_patterns "$1" '.exclude')"
}

: <<'FUN'
Prints the plan a run starts from, {suites, work}: the map's suites, each
traceable suite's runner with no entries yet, and the {suite, file} pairs
to trace in sorted order.

args:
  $1  The traceable suites ({<name>: {runner, files}})
FUN
__testing__trace__map__plan() {
  @jq "$__testing__trace__map__PLAN" "$1"
}

: <<'FUN'
Traces the work items in order, each added to the map and kept, and prints
the map. Stops at the first file whose trace fails, so what was kept
stands and nothing is recorded past the failure: the loop a fold cannot
be, since a fold carries no failure out.

args:
  $1  The map to start from
  $2  The work ([{suite, file}])
  $3  The command that runs one file of a suite (struct array)
FUN
__testing__trace__map__trace_each() {
  __testing__trace__map__trace_each__map="$1"
  __testing__trace__map__trace_each__count="$(@len "$2")"
  __testing__trace__map__trace_each__i=0
  while [ "$__testing__trace__map__trace_each__i" -lt "$__testing__trace__map__trace_each__count" ]; do
    __testing__trace__map__trace_each__item="$(@get "$2" ".[$__testing__trace__map__trace_each__i]")"
    __testing__trace__map__trace_each__map="$(__testing__trace__map__test \
      "$__testing__trace__map__trace_each__map" \
      "$__testing__trace__map__trace_each__item" \
      "$3"
    )" || return 1
    __testing__trace__map__trace_each__i=$((__testing__trace__map__trace_each__i + 1))
  done
  printf '%s\n' "$__testing__trace__map__trace_each__map"
}

: <<'FUN'
One work item traced, its entry added to the map under its suite and
file, the map kept, and printed. The trace log lives only as long as the
entry takes to read.

args:
  $1  The map so far
  $2  The work item ({suite, file})
  $3  The command that runs one file of a suite (struct array)
FUN
__testing__trace__map__test() {
  @let "$2" __testing__trace__map__test__ suite file
  __testing__trace__map__test__log="$(mktemp)" || return 1

  log "testing/trace: tracing $__testing__trace__map__test__file"
  __testing__trace__map__test__entry="$(__testing__trace__map__entry \
    "$__testing__trace__map__test__log" \
    "$__testing__trace__map__test__suite" \
    "$__testing__trace__map__test__file" \
    "$3" \
    "$(@get "$1" '.commit')"
  )"
  __testing__trace__map__test__code=$?
  rm -f "$__testing__trace__map__test__log"
  @is_zero "$__testing__trace__map__test__code" || return 1

  __testing__trace__map__test__map="$(@set "$1" \
    ".suites.\"$__testing__trace__map__test__suite\".tests.\"$__testing__trace__map__test__file\"" \
    "$__testing__trace__map__test__entry"
  )"
  @unlet __testing__trace__map__test__ suite file
  testing__trace__keep "$__testing__trace__map__test__map" || return 1
  printf '%s\n' "$__testing__trace__map__test__map"
}

: <<'FUN'
One test file's entry in the map: its observation, with the status its run
under the tracer ended in and the commit it was traced at.

args:
  $1  The trace log
  $2  The suite name
  $3  The test file
  $4  The command that runs one file of a suite (struct array)
  $5  The commit this run records (a struct string, or null)
FUN
__testing__trace__map__entry() {
  __testing__trace__map__entry__status="$(__testing__trace__map__status \
    "$1" \
    "$2" \
    "$3" \
    "$4"
  )" || return 1
  __testing__trace__map__entry__seen="$(__testing__trace__observation \
    "$1" \
    children
  )" || return 1
  @set "$__testing__trace__map__entry__seen" \
    '.status' "$(@wrap "$__testing__trace__map__entry__status")" \
    '.commit' "$5"
}

: <<'FUN'
Prints passed or failed: how one test file's run under the tracer ended.
Fails, saying so, when the run ended by a signal: a test cut short read
only part of what it reads, so no entry may stand on it. The command's
output goes to stderr, so the map alone comes out on stdout.

args:
  $1  The trace log
  $2  The suite name
  $3  The test file
  $4  The command that runs one file of a suite (struct array)
FUN
__testing__trace__map__status() {
  __testing__trace__map__status__code=0
  @apply __testing__trace__map__run "$1" "$2" "$3" "$4" >&2 \
    || __testing__trace__map__status__code=$?
  if [ "$__testing__trace__map__status__code" -gt 128 ]; then
    error "testing/trace: the run of $3 ended by signal $((__testing__trace__map__status__code - 128)); not recorded."
    return 1
  fi
  if @is_zero "$__testing__trace__map__status__code"; then
    printf '%s\n' "$__testing__trace__map__STATUS_PASSED"
  else
    printf '%s\n' "$__testing__trace__map__STATUS_FAILED"
  fi
}

: <<'FUN'
Runs one test file under the tracer: the command words follow the log, the
suite and the file, and run with the suite and the file appended.

args:
  $1  The trace log
  $2  The suite name
  $3  The test file
  $@  The command words
FUN
__testing__trace__map__run() {
  __testing__trace__map__run__log="$1"
  __testing__trace__map__run__suite="$2"
  __testing__trace__map__run__file="$3"
  shift 3
  __testing__trace__record "$__testing__trace__map__run__log" \
    "$@" \
    "$__testing__trace__map__run__suite" \
    "$__testing__trace__map__run__file"
}
