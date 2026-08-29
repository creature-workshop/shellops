#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/testing/api.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/api.sh" \
  "$SHELLOPS_DIR/lib/areas/api.sh" \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh"

:<<'DOC'
Label-driven impacted-test dispatch for Test Impact Analysis (TIA).

Reads area/* labels from a code review, resolves the per-suite test files for
those areas through the resolver, and dispatches each suite to its framework
runner.

The selection logic is pure and framework-agnostic -- it reuses the resolver
(testing_attach_tests, testing_tests_for_areas) and the filesystem area model
(areas/api.sh). Only the label read touches the network, behind a single seam
(__testing_dispatch__fetch_labels) so the routing logic is unit-testable without
a live forge or a real test run.

Suite -> runner mapping: a resolved test set is suite-keyed ({"<suite>": [files]}).
Each suite in the areas `suites` config carries a "runner" field naming the
runner that executes it (e.g. {"bats": {"runner": "bats", ...}}); the runner
defaults to the suite key when absent. Dispatch looks the runner up per suite and
forwards the suite's files as positional arguments to testing_run, which the
registered <runner>_run_selected consumes.

Every dispatched run leaves a metrics record behind (lib/testing/metrics/api.sh):
the decision it reached, the suites it ran, and how long they took.

Usage:
  import "$SHELLOPS_DIR/lib/testing/dispatch.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"   # register runners
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"

  testing_run_impacted "$area_names"           # resolve + dispatch for explicit areas
  names="$(testing_area_names_from_review)"    # read area/* labels off the review
DOC

# The read token, as the chain testing_review_labels falls back through.
fingerprint_secret FORGE_TOKEN GITLAB_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN

# Co-located filter that unions two suite-keyed selection maps, resolved under
# $SHELLOPS_DIR.
__testing_dispatch__MERGE_SELECTED="$SHELLOPS_DIR/lib/testing/merge_selected.jq"

# The review label that forces a full run, bypassing impacted-test selection.
__testing_dispatch__FULL_SUITE_LABEL="testing/full-suite"

:<<'DOC'
Logs the decision announcement and prints the plan the caller will execute.

Naming the decision in one place is what lets the metrics record say *why* a run
was wide, rather than only that it was: every widening path is a distinct reason
in schema/testing-metrics.schema.json.

  $1 mode  $2 reason  $3 dispatch  $4 log line  $5 run
  $6 suites (optional)  $7 selected (optional)
  run is one of: none | all_frameworks | full_suites | selected
DOC
__testing_dispatch__decide() {
  log "testing/dispatch: $4"
  @obj '.mode' "$1" '.reason' "$2" '.dispatch' "$3" '.run' "$5" \
    '.suites' "${6:-$(@obj)}" '.selected' "${7:-$(@obj)}"
}

:<<'DOC'
Maps a list of code-review label names to the sorted, unique area names they
encode: keeps only the area/* labels and strips the prefix.

  labels  [<label>, ...]  the review's full label set

Usage: testing_areas_from_labels "$labels"
DOC
testing_areas_from_labels() {
  @unique "$(@map __testing_dispatch__strip_area_prefix "$(@filter "$1" 'startswith("area/")')")"
}

:<<'DOC'
@map callback: one area/* label (wrapped) to its bare area name.

  $1 label (wrapped)
DOC
__testing_dispatch__strip_area_prefix() {
  __testing_dispatch__strip_area_prefix__label="$(@unwrap "$1")"
  printf '%s' "${__testing_dispatch__strip_area_prefix__label#area/}"
}

:<<'DOC'
True (0) when a review's label set carries the testing/full-suite label.

  labels  [<label>, ...]  the review's full label set

Usage: testing_labels_force_full "$labels"
DOC
testing_labels_force_full() {
  [ "$(@len "$(@intersect "$1" "$(@arr "$__testing_dispatch__FULL_SUITE_LABEL")")")" -gt 0 ]
}

:<<'DOC'
True (0) when the full suite is forced for the run, bypassing selection. Set
TESTING_FULL_SUITE in the environment to force it.
DOC
__testing_dispatch__full_suite_forced() {
  [ -n "${TESTING_FULL_SUITE:-}" ]
}

:<<'DOC'
True (0) when an area in a picked area map carries full_suite: true. Such an area
is depended on more widely than its own paths, so a path-scoped selection would
under-test it.
DOC
__testing_dispatch__any_full_suite() {
  [ "$(@len "$(@filter "$(@values "$1")" '.full_suite == true')")" -gt 0 ]
}

:<<'DOC'
True (0) when the review has mapping drift: an unmapped changed file git did not
report as added -- an edit, removal, rename, or copy of code the config lost
track of, whose dependents are unknown.

  $1 unmapped files (struct array)   $2 added files (struct array)
DOC
__testing_dispatch__has_drift() {
  [ "$(@len "$(@difference "$1" "$2")")" -gt 0 ]
}

:<<'DOC'
True (0) when the review changes at least one file and every changed file is
added; false for an empty review or one with any edit, removal, rename, or copy.

  $1 changed files (struct array)   $2 added files (struct array)
DOC
__testing_dispatch__pure_net_new() {
  if [ "$1" = "$(@arr)" ]; then
    return 1
  fi
  [ "$(@difference "$1" "$2")" = "$(@arr)" ]
}

:<<'DOC'
True when a set of changed paths includes the active testing-config file -- the
file load_areas_config resolves the areas/suites from (areas_config_path: an
inline manifest, a named testmap, or the sibling testmap.json). A config in flux
cannot be trusted to map its own change, so the caller runs the full suite.
False when the repo resolves no config path or the config file is untouched.

  changed_paths  [<file>, ...]

Usage: testing_config_changed "$changed_paths"
DOC
testing_config_changed() {
  __testing_dispatch__config_changed__path="$(areas_config_path)"
  [ -n "$__testing_dispatch__config_changed__path" ] || return 1

  __testing_dispatch__config_changed__hits="$(@intersect "$1" \
    "$(@arr "$__testing_dispatch__config_changed__path")")"
  [ "$(@len "$__testing_dispatch__config_changed__hits")" -gt 0 ]
}

:<<'DOC'
Resolves the impacted tests for a set of areas and dispatches each suite to its
runner. The overall exit code is non-zero if any suite failed.

  area_names    [<area>, ...]  bare area names (e.g. from testing_areas_from_labels)
  changed_paths [<file>, ...]  the review's changed files (optional, empty default)
  added_paths   [<file>, ...]  the subset git reports as added (optional, empty)

Reads the testing config from the manifest and dispatches by what it finds. With
no testing config it runs the full suite (every registered framework) -- a repo
opts into selection by adding a testing block, never out of it. With a config:
the full suite runs when it is forced, when the config itself changed, or when no
area/* label is present. Otherwise selection narrows to the labelled areas.

A changed file under no area is handled by its git status: an edit, removal,
rename, or copy is mapping drift and runs the full suite; an added file in a
purely net-new review runs only those files' own derived tests (the full suite
when no runner claims them, or when the review also edits code).

Usage: testing_run_impacted "$area_names" ["$changed_paths" ["$added_paths"]]
DOC
testing_run_impacted() {
  __testing_dispatch__run_impacted__run="$(testing_metrics_begin)"
  __testing_dispatch__run_impacted__plan="$(__testing_dispatch__plan "$@")" || return $?

  # __testing_dispatch__execute prints the suite rows on stdout and streams the
  # live test output on fd 3, so the capture takes only the rows. The group
  # points fd 3 at the caller's stdout for exactly the capture's duration.
  __testing_dispatch__run_impacted__status=0
  if __testing_dispatch__defers "$__testing_dispatch__run_impacted__plan"; then
    log "testing/dispatch: full suite deferred to the pipeline's dedicated jobs (TESTING_SHADOW_DEFER)."
    __testing_dispatch__run_impacted__rows="$(@arr)"
  else
    {
      __testing_dispatch__run_impacted__rows="$(__testing_dispatch__execute \
        "$__testing_dispatch__run_impacted__plan"
      )"
    } \
      3>&1 \
      || __testing_dispatch__run_impacted__status=$?
  fi

  __testing_dispatch__record_run \
    "$__testing_dispatch__run_impacted__run" \
    "$__testing_dispatch__run_impacted__plan" \
    "${1:-$(@arr)}" \
    "$__testing_dispatch__run_impacted__status" \
    "$__testing_dispatch__run_impacted__rows"
  return "$__testing_dispatch__run_impacted__status"
}

:<<'DOC'
Leaves the run's metrics record behind: the run context, the decision the plan
reached for the areas asked about, whether the run passed, and its suite rows.
Never affects the run's result -- emit swallows its own failures, and the
record's path stays out of this function's output.

  $1 run context   $2 plan   $3 areas   $4 exit status   $5 suite rows
DOC
__testing_dispatch__record_run() {
  testing_metrics_emit \
    "$1" \
    "$(__testing_dispatch__decision "$2" "$3" "$4")" \
    "$5" \
    > /dev/null
}

:<<'DOC'
True (0) when a widened run's execution is deferred to the pipeline's dedicated
full-suite jobs: the plan went full_suite while dispatch is off -- the shadow
phase, where those jobs still gate every review -- and the caller set
TESTING_SHADOW_DEFER to say they exist. A narrowed run always executes, and so
does every run once dispatch is on, whatever the variable says.

  $1 plan
DOC
__testing_dispatch__defers() {
  [ -n "${TESTING_SHADOW_DEFER:-}" ] || return 1
  [ "$(@get "$1" '.mode')" = "full_suite" ] || return 1
  @is_false "$(@get "$1" '.dispatch')"
}

:<<'DOC'
The decision testing_metrics_emit records: the plan's mode, reason, and
dispatch flag, the areas the caller asked for, whether the run passed, and --
only when execution was deferred -- the deferred marker, so the rollup can
keep a run that cost nothing out of the full-suite duration baseline.

  $1 plan   $2 areas   $3 exit status
DOC
__testing_dispatch__decision() {
  __testing_dispatch__decision__deferred=""
  if __testing_dispatch__defers "$1"; then
    __testing_dispatch__decision__deferred="$(@true)"
  fi

  @patch \
    "$(@obj \
      '.mode' "$(@get "$1" '.mode')" \
      '.reason' "$(@get "$1" '.reason')" \
      '.dispatch' "$(@get "$1" '.dispatch')" \
      '.areas' "$2" \
      '.status' "$(__testing_dispatch__status_word "$3")"
    )" \
    '.deferred' "$__testing_dispatch__decision__deferred"
}

:<<'DOC'
A run's exit status as the word the metrics record spells it with.

  $1 exit status
DOC
__testing_dispatch__status_word() {
  case "$1" in
    0) printf 'passed\n' ;;
    *) printf 'failed\n' ;;
  esac
}

:<<'DOC'
Resolves the selection and prints the plan; it does not run tests. Same
arguments as testing_run_impacted. Returns 1 without a plan when the suites
config is invalid.
DOC
__testing_dispatch__plan() {
  __testing_dispatch__run_impacted__changed="${2:-$(@arr)}"
  __testing_dispatch__run_impacted__added="${3:-$(@arr)}"
  __testing_dispatch__run_impacted__config="$(load_areas_config)"

  # No testing config: the repo has not opted into selection, so run the full
  # suite rather than nothing.
  if ! @defined "$__testing_dispatch__run_impacted__config"; then
    __testing_dispatch__decide full_suite no_config "$(@false)" \
      "no testing config -- running the full suite for every framework." \
      all_frameworks
    return 0
  fi

  __testing_dispatch__run_impacted__dispatch="$(@get "$__testing_dispatch__run_impacted__config" '.dispatch' "$(@false)")"
  __testing_dispatch__run_impacted__suites="$(@get "$__testing_dispatch__run_impacted__config" '.suites' "$(@obj)")"

  if ! testing_validate_suites "$__testing_dispatch__run_impacted__suites"; then
    error "testing/dispatch: invalid testing.suites config (see schema errors above)."
    return 1
  fi

  # Overlay each suite's manifest overrides on its runner defaults, so resolution
  # and dispatch see a complete suite even when the manifest only names a runner.
  __testing_dispatch__run_impacted__suites="$(testing_effective_suites \
    "$__testing_dispatch__run_impacted__suites")"

  if __testing_dispatch__full_suite_forced; then
    __testing_dispatch__decide full_suite forced \
      "$__testing_dispatch__run_impacted__dispatch" \
      "full suite forced -- running every runner in full." \
      full_suites \
      "$__testing_dispatch__run_impacted__suites"
    return 0
  fi

  if testing_config_changed "$__testing_dispatch__run_impacted__changed"; then
    __testing_dispatch__decide full_suite config_changed \
      "$__testing_dispatch__run_impacted__dispatch" \
      "the testing config ($(areas_config_path)) changed -- running the full suite for every runner." \
      full_suites \
      "$__testing_dispatch__run_impacted__suites"
    return 0
  fi

  # No area/* labels on the review: run the full suite, never zero tests.
  if [ "$(@len "$1")" -eq 0 ]; then
    __testing_dispatch__decide full_suite no_labels \
      "$__testing_dispatch__run_impacted__dispatch" \
      "no area/* labels on the review -- running the full suite for every runner." \
      full_suites \
      "$__testing_dispatch__run_impacted__suites"
    return 0
  fi

  __testing_dispatch__run_impacted__areas="$(compute_areas "$__testing_dispatch__run_impacted__config")" || return 1
  __testing_dispatch__run_impacted__unmapped="$(testing_unmapped_for_paths \
    "$__testing_dispatch__run_impacted__areas" \
    "$__testing_dispatch__run_impacted__changed")"

  # Scope discovery to the impacted areas (per-area, can be expensive). "new" is
  # the reserved unmapped label, not a real area, so it is dropped.
  __testing_dispatch__run_impacted__names="$(@difference "$1" "$(@arr new)")"
  __testing_dispatch__run_impacted__picked="$(testing_pick_areas \
    "$__testing_dispatch__run_impacted__areas" "$__testing_dispatch__run_impacted__names")"

  if __testing_dispatch__has_drift \
    "$__testing_dispatch__run_impacted__unmapped" \
    "$__testing_dispatch__run_impacted__added"; then
    __testing_dispatch__decide full_suite mapping_drift \
      "$__testing_dispatch__run_impacted__dispatch" \
      "mapping drift -- running the full suite for every runner." \
      full_suites \
      "$__testing_dispatch__run_impacted__suites"
    return 0
  fi

  if __testing_dispatch__any_full_suite "$__testing_dispatch__run_impacted__picked"; then
    __testing_dispatch__decide full_suite full_suite_area \
      "$__testing_dispatch__run_impacted__dispatch" \
      "an impacted area is tagged full_suite -- running the full suite for every runner." \
      full_suites \
      "$__testing_dispatch__run_impacted__suites"
    return 0
  fi

  if [ "$(@len "$__testing_dispatch__run_impacted__unmapped")" -gt 0 ]; then
    __testing_dispatch__run_impacted_net_new \
      "$__testing_dispatch__run_impacted__changed" \
      "$__testing_dispatch__run_impacted__added" \
      "$__testing_dispatch__run_impacted__unmapped" \
      "$__testing_dispatch__run_impacted__picked" \
      "$__testing_dispatch__run_impacted__names" \
      "$__testing_dispatch__run_impacted__suites" \
      "$__testing_dispatch__run_impacted__dispatch"
    return 0
  fi

  if [ "$(@len "$(@intersect "$1" "$(@arr new)")")" -gt 0 ]; then
    __testing_dispatch__decide full_suite area_new_without_new_files \
      "$__testing_dispatch__run_impacted__dispatch" \
      "area/new with no net-new files -- running the full suite for every runner." \
      full_suites \
      "$__testing_dispatch__run_impacted__suites"
    return 0
  fi

  __testing_dispatch__run_impacted_scoped \
    "$__testing_dispatch__run_impacted__picked" \
    "$__testing_dispatch__run_impacted__suites" \
    "$__testing_dispatch__run_impacted__names" \
    "$__testing_dispatch__run_impacted__dispatch"
}

:<<'DOC'
Prints the plan for a review with net-new (added-and-unmapped) files. A purely
net-new review plans only the added files' own derived tests, alongside any
impacted mapped area's tests; a review that also edits code, or whose added
files no runner claims, plans the full suite (zero tests is never safe).

  $1 changed   $2 added   $3 unmapped (all added here)   $4 picked mapped areas
  $5 mapped area names   $6 effective suites   $7 dispatch
DOC
__testing_dispatch__run_impacted_net_new() {
  if ! __testing_dispatch__pure_net_new "$1" "$2"; then
    __testing_dispatch__decide full_suite net_new_with_edits "$7" \
      "net-new files alongside edited code -- running the full suite for every runner." \
      full_suites \
      "$6"
    return 0
  fi

  __testing_dispatch__net_new__derived="$(testing_derive_for_files "$3" "$6")"
  if [ "$(@len "$(@keys "$__testing_dispatch__net_new__derived")")" -eq 0 ]; then
    __testing_dispatch__decide full_suite net_new_unclaimed "$7" \
      "net-new files no runner claims -- running the full suite for every runner." \
      full_suites \
      "$6"
    return 0
  fi

  __testing_dispatch__net_new__mapped="$(__testing_dispatch__resolve_selected "$4" "$6" "$5")"
  __testing_dispatch__net_new__selected="$(__testing_dispatch__merge_selected \
    "$__testing_dispatch__net_new__mapped" \
    "$__testing_dispatch__net_new__derived")"

  __testing_dispatch__decide selected net_new "$7" \
    "purely net-new review -- running the added files' own derived tests." \
    selected \
    "$6" \
    "$__testing_dispatch__net_new__selected"
}

:<<'DOC'
Prints the plan for the impacted areas' tests; a clean no-op plan when no test
files resolve.

  $1 picked areas   $2 effective suites   $3 area names   $4 dispatch
DOC
__testing_dispatch__run_impacted_scoped() {
  log "testing/dispatch: deriving test files for the impacted areas..."
  __testing_dispatch__scoped__selected="$(__testing_dispatch__resolve_selected "$1" "$2" "$3")"
  if [ "$(@len "$(@keys "$__testing_dispatch__scoped__selected")")" -eq 0 ]; then
    __testing_dispatch__decide none no_impacted_tests "$4" \
      "no impacted tests for areas $3; nothing to run." \
      none
    return 0
  fi
  __testing_dispatch__decide selected impacted_areas "$4" \
    "running the tests the impacted areas select." \
    selected \
    "$2" \
    "$__testing_dispatch__scoped__selected"
}

:<<'DOC'
Runs the tests the plan names and prints the suite rows they produced.

Test output goes to fd 3 (the caller's stdout); this function's stdout is the
rows array. testing_run_impacted opens fd 3 before capturing the rows.

  $1 plan
DOC
__testing_dispatch__execute() {
  case "$(@get "$1" '.run')" in
    none|'') __testing_dispatch__observe_none ;;
    all_frameworks) __testing_dispatch__observe_all_frameworks ;;
    full_suites) __testing_dispatch__observe_full_suites "$(@get "$1" '.suites')" ;;
    selected) __testing_dispatch__observe_selected \
      "$(@get "$1" '.selected')" \
      "$(@get "$1" '.suites')" ;;
    *) error "testing/dispatch: unknown run $(@get "$1" '.run')"; return 1 ;;
  esac
}

:<<'DOC'
No suites ran; prints an empty rows array.
DOC
__testing_dispatch__observe_none() {
  @arr
}

:<<'DOC'
Appends a suite row to the accumulator when the helper printed one.

  $1 rows   $2 row or ""
DOC
__testing_dispatch__absorb_row() {
  if ! @defined "$2"; then
    printf '%s\n' "$1"
    return 0
  fi
  @push "$1" "$2"
}

:<<'DOC'
Runs a suite through its runner. When $1 is "collect", test output goes to
fd 3 so the caller can capture the suite row on stdout.

  $1 collect or ""   $2 runner   $3 suite config   remaining files
DOC
__testing_dispatch__invoke_runner() {
  __testing_dispatch__invoke_runner__collect="$1"
  __testing_dispatch__invoke_runner__runner="$2"
  __testing_dispatch__invoke_runner__cfg="$3"
  shift 3
  case "$__testing_dispatch__invoke_runner__collect" in
    collect)
      testing_run \
        "$__testing_dispatch__invoke_runner__runner" \
        "$__testing_dispatch__invoke_runner__cfg" \
        "$@" \
        >&3
      ;;
    *)
      testing_run \
        "$__testing_dispatch__invoke_runner__runner" \
        "$__testing_dispatch__invoke_runner__cfg" \
        "$@"
      ;;
  esac
}

:<<'DOC'
Prints the suite row when collecting; prints nothing otherwise.

  $1 collect or ""   remaining args are testing_metrics_suite_row's
DOC
__testing_dispatch__note_row() {
  if [ "$1" != collect ]; then
    return 0
  fi
  shift
  testing_metrics_suite_row "$@"
}

:<<'DOC'
Runs every registered framework in full and prints the suite rows.

Usage: __testing_dispatch__observe_all_frameworks
DOC
__testing_dispatch__observe_all_frameworks() {
  __testing_dispatch__observe_all_frameworks__ids="$(testing_adapter_ids)"
  __testing_dispatch__observe_all_frameworks__count="$(@len \
    "$__testing_dispatch__observe_all_frameworks__ids")"
  __testing_dispatch__observe_all_frameworks__i=0
  __testing_dispatch__observe_all_frameworks__failed=0
  __testing_dispatch__observe_all_frameworks__rows="$(@arr)"

  while [ "$__testing_dispatch__observe_all_frameworks__i" -lt \
    "$__testing_dispatch__observe_all_frameworks__count" ]; do
    __testing_dispatch__observe_all_frameworks__id="$(@get \
      "$__testing_dispatch__observe_all_frameworks__ids" \
      ".[$__testing_dispatch__observe_all_frameworks__i]")"
    __testing_dispatch__observe_all_frameworks__i=$((__testing_dispatch__observe_all_frameworks__i + 1))

    __testing_dispatch__observe_all_frameworks__row="$(__testing_dispatch__run_framework_in_full \
      "$__testing_dispatch__observe_all_frameworks__id" \
      collect
    )" || __testing_dispatch__observe_all_frameworks__failed=1

    __testing_dispatch__observe_all_frameworks__rows="$(__testing_dispatch__absorb_row \
      "$__testing_dispatch__observe_all_frameworks__rows" \
      "$__testing_dispatch__observe_all_frameworks__row"
    )"
  done

  printf '%s\n' "$__testing_dispatch__observe_all_frameworks__rows"
  return "$__testing_dispatch__observe_all_frameworks__failed"
}

:<<'DOC'
Runs every configured suite in full and prints the suite rows.

  $1 suites
DOC
__testing_dispatch__observe_full_suites() {
  __testing_dispatch__observe_full_suites__names="$(@keys "$1")"
  __testing_dispatch__observe_full_suites__count="$(@len \
    "$__testing_dispatch__observe_full_suites__names")"
  __testing_dispatch__observe_full_suites__i=0
  __testing_dispatch__observe_full_suites__failed=0
  __testing_dispatch__observe_full_suites__rows="$(@arr)"

  while [ "$__testing_dispatch__observe_full_suites__i" -lt \
    "$__testing_dispatch__observe_full_suites__count" ]; do
    __testing_dispatch__observe_full_suites__suite="$(@get \
      "$__testing_dispatch__observe_full_suites__names" \
      ".[$__testing_dispatch__observe_full_suites__i]")"
    __testing_dispatch__observe_full_suites__i=$((__testing_dispatch__observe_full_suites__i + 1))

    __testing_dispatch__observe_full_suites__row="$(__testing_dispatch__run_suite_in_full \
      "$__testing_dispatch__observe_full_suites__suite" \
      "$(@get "$1" ".\"$__testing_dispatch__observe_full_suites__suite\"")" \
      collect
    )" || __testing_dispatch__observe_full_suites__failed=1

    __testing_dispatch__observe_full_suites__rows="$(__testing_dispatch__absorb_row \
      "$__testing_dispatch__observe_full_suites__rows" \
      "$__testing_dispatch__observe_full_suites__row"
    )"
  done

  printf '%s\n' "$__testing_dispatch__observe_full_suites__rows"
  return "$__testing_dispatch__observe_full_suites__failed"
}

:<<'DOC'
Runs a suite-keyed selection and prints the suite rows.

  $1 selected   $2 suites
DOC
__testing_dispatch__observe_selected() {
  __testing_dispatch__observe_selected__names="$(@keys "$1")"
  __testing_dispatch__observe_selected__count="$(@len \
    "$__testing_dispatch__observe_selected__names")"
  __testing_dispatch__observe_selected__i=0
  __testing_dispatch__observe_selected__failed=0
  __testing_dispatch__observe_selected__rows="$(@arr)"

  while [ "$__testing_dispatch__observe_selected__i" -lt \
    "$__testing_dispatch__observe_selected__count" ]; do
    __testing_dispatch__observe_selected__suite="$(@get \
      "$__testing_dispatch__observe_selected__names" \
      ".[$__testing_dispatch__observe_selected__i]")"
    __testing_dispatch__observe_selected__i=$((__testing_dispatch__observe_selected__i + 1))

    __testing_dispatch__observe_selected__row="$(__testing_dispatch__run_suite \
      "$__testing_dispatch__observe_selected__suite" \
      "$(@get "$1" ".\"$__testing_dispatch__observe_selected__suite\"" "$(@arr)")" \
      "$2" \
      collect
    )" || __testing_dispatch__observe_selected__failed=1

    __testing_dispatch__observe_selected__rows="$(__testing_dispatch__absorb_row \
      "$__testing_dispatch__observe_selected__rows" \
      "$__testing_dispatch__observe_selected__row"
    )"
  done

  printf '%s\n' "$__testing_dispatch__observe_selected__rows"
  return "$__testing_dispatch__observe_selected__failed"
}

:<<'DOC'
Resolves the per-suite test files for a set of impacted areas: derives each
area's tests from the filesystem, then unions the named areas' per-suite lists.

  $1 picked areas (scoped to the impacted names)   $2 effective suites
  $3 area names
DOC
__testing_dispatch__resolve_selected() {
  __testing_dispatch__resolve_selected__attached="$(testing_attach_tests "$1" "$2")"
  testing_tests_for_areas "$__testing_dispatch__resolve_selected__attached" "$3"
}

:<<'DOC'
Unions two suite-keyed selection maps into one, per suite and de-duplicated.

  $1 selection map   $2 other selection map
DOC
__testing_dispatch__merge_selected() {
  @jq "$__testing_dispatch__MERGE_SELECTED" "$1" --argjson other "$2"
}

:<<'DOC'
Runs every configured suite in full via its runner's run_all role -- the
fail-safe path for area/new. testing_run with no files invokes <runner>_run_all
(bats runs all of test/; cargo runs the whole workspace), so this never depends
on the per-area mapping being complete.

  suites  {"<suite>": {"runner": <id>, ...}, ...}  the areas `suites` config

Every suite is attempted; returns 1 if any runner is unregistered or its run
fails, 0 only when all succeed.

Usage: testing_run_full_suites "$suites"
DOC
testing_run_full_suites() {
  __testing_dispatch__full__names="$(@keys "$1")"
  __testing_dispatch__full__count="$(@len "$__testing_dispatch__full__names")"
  __testing_dispatch__full__i=0
  __testing_dispatch__full__failed=0

  while [ "$__testing_dispatch__full__i" -lt "$__testing_dispatch__full__count" ]; do
    __testing_dispatch__full__suite="$(@get "$__testing_dispatch__full__names" ".[$__testing_dispatch__full__i]")"
    __testing_dispatch__full__i=$((__testing_dispatch__full__i + 1))

    if ! __testing_dispatch__run_suite_in_full \
      "$__testing_dispatch__full__suite" \
      "$(@get "$1" ".\"$__testing_dispatch__full__suite\"")"; then
      __testing_dispatch__full__failed=1
    fi
  done

  return "$__testing_dispatch__full__failed"
}

:<<'DOC'
Runs one suite in full through its runner. Returns 0 on success, 1 on a missing
runner or a failing run.

A full-suite run selected every test the suite has, so its selected count is its
total and there is no file list worth recording.

When $3 is "collect", test output goes to fd 3 and the suite row is printed.

  $1 suite   $2 suite config   $3 collect (optional)
DOC
__testing_dispatch__run_suite_in_full() {
  __testing_dispatch__in_full__suite="$1"
  __testing_dispatch__in_full__cfg="$2"
  __testing_dispatch__in_full__collect="${3:-}"
  __testing_dispatch__in_full__runner="$(@get "$2" '.runner' "$1")"

  if ! testing_adapter_registered "$__testing_dispatch__in_full__runner"; then
    error "testing/dispatch: suite '$1' needs runner '$__testing_dispatch__in_full__runner', which is not registered."
    return 1
  fi

  log "testing/dispatch: running full suite '$1' via runner '$__testing_dispatch__in_full__runner'."
  __testing_dispatch__in_full__total="$(testing_metrics_suite_total "$2")"
  __testing_dispatch__in_full__started="$(time_epoch_seconds)"
  __testing_dispatch__in_full__failed=0
  __testing_dispatch__invoke_runner \
    "$__testing_dispatch__in_full__collect" \
    "$__testing_dispatch__in_full__runner" \
    "$__testing_dispatch__in_full__cfg" \
    || __testing_dispatch__in_full__failed=1
  __testing_dispatch__note_row \
    "$__testing_dispatch__in_full__collect" \
    "$__testing_dispatch__in_full__suite" \
    "$__testing_dispatch__in_full__runner" \
    "$__testing_dispatch__in_full__total" \
    "$__testing_dispatch__in_full__total" \
    "$__testing_dispatch__in_full__started" \
    "$(__testing_dispatch__status_word "$__testing_dispatch__in_full__failed")" \
    ""

  return "$__testing_dispatch__in_full__failed"
}

:<<'DOC'
Runs every registered framework's full suite -- the full-suite path for a repo
with no testing config, where there are no configured suites to scope to. Only
the adapters the repo imported are registered, so it runs exactly the repo's
frameworks, never another project's.

Every framework is attempted; returns 1 if any run fails, 0 when all succeed or
none is registered.

Usage: testing_run_all_frameworks
DOC
testing_run_all_frameworks() {
  __testing_dispatch__all_frameworks__ids="$(testing_adapter_ids)"
  __testing_dispatch__all_frameworks__count="$(@len "$__testing_dispatch__all_frameworks__ids")"
  __testing_dispatch__all_frameworks__i=0
  __testing_dispatch__all_frameworks__failed=0

  while [ "$__testing_dispatch__all_frameworks__i" -lt "$__testing_dispatch__all_frameworks__count" ]; do
    __testing_dispatch__all_frameworks__id="$(@get "$__testing_dispatch__all_frameworks__ids" ".[$__testing_dispatch__all_frameworks__i]")"
    __testing_dispatch__all_frameworks__i=$((__testing_dispatch__all_frameworks__i + 1))

    if ! __testing_dispatch__run_framework_in_full "$__testing_dispatch__all_frameworks__id"; then
      __testing_dispatch__all_frameworks__failed=1
    fi
  done

  return "$__testing_dispatch__all_frameworks__failed"
}

:<<'DOC'
Runs one registered framework's full suite on its own defaults. The framework
stands in for the suite name here: with no testing config there are no suite
names to use.

When $2 is "collect", test output goes to fd 3 and the suite row is printed.

  $1 runner id   $2 collect (optional)
DOC
__testing_dispatch__run_framework_in_full() {
  __testing_dispatch__in_framework__cfg="$(testing_suite_defaults "$1")"
  __testing_dispatch__run_suite_in_full \
    "$1" \
    "$__testing_dispatch__in_framework__cfg" \
    "${2:-}"
}

:<<'DOC'
Dispatches a suite-keyed selection of test files to the runners that execute them.

  selected  {"<suite>": [<file>, ...], ...}  e.g. from testing_tests_for_areas
  suites    {"<suite>": {"runner": <id>, ...}, ...}  the areas `suites` config

Each suite is routed to its runner (suites.<suite>.runner, defaulting to the
suite key) and run via testing_run with the suite's files as positional
arguments. Every suite is attempted; the function returns 1 if any suite failed
(an unregistered runner counts as a failure) and 0 only when all succeeded.

Usage: testing_dispatch_selected "$selected" "$suites"
DOC
testing_dispatch_selected() {
  __testing_dispatch__selected__suites="$2"
  __testing_dispatch__selected__names="$(@keys "$1")"
  __testing_dispatch__selected__count="$(@len "$__testing_dispatch__selected__names")"
  __testing_dispatch__selected__i=0
  __testing_dispatch__selected__failed=0

  while [ "$__testing_dispatch__selected__i" -lt "$__testing_dispatch__selected__count" ]; do
    __testing_dispatch__selected__suite="$(@get "$__testing_dispatch__selected__names" ".[$__testing_dispatch__selected__i]")"
    __testing_dispatch__selected__i=$((__testing_dispatch__selected__i + 1))

    if ! __testing_dispatch__run_suite \
      "$__testing_dispatch__selected__suite" \
      "$(@get "$1" ".\"$__testing_dispatch__selected__suite\"" "$(@arr)")" \
      "$__testing_dispatch__selected__suites"; then
      __testing_dispatch__selected__failed=1
    fi
  done

  return "$__testing_dispatch__selected__failed"
}

:<<'DOC'
Runs one suite's files through its runner. Returns 0 on success (or when the
suite has no files), 1 on a missing runner or a failing run.

When $4 is "collect", test output goes to fd 3 and the suite row is printed.

  $1 suite   $2 files (struct array)   $3 suites config   $4 collect (optional)
DOC
__testing_dispatch__run_suite() {
  __testing_dispatch__run_suite__suite="$1"
  __testing_dispatch__run_suite__files="$2"
  __testing_dispatch__run_suite__collect="${4:-}"
  __testing_dispatch__run_suite__count="$(@len "$__testing_dispatch__run_suite__files")"

  if [ "$__testing_dispatch__run_suite__count" -eq 0 ]; then
    log "testing/dispatch: suite '$__testing_dispatch__run_suite__suite' has no selected tests; skipping."
    return 0
  fi

  __testing_dispatch__run_suite__runner="$(@get "$3" \
    ".\"$__testing_dispatch__run_suite__suite\".runner" "$__testing_dispatch__run_suite__suite")"
  __testing_dispatch__run_suite__cfg="$(@get "$3" \
    ".\"$__testing_dispatch__run_suite__suite\"" "$(@obj)")"

  if ! testing_adapter_registered "$__testing_dispatch__run_suite__runner"; then
    error "testing/dispatch: suite '$__testing_dispatch__run_suite__suite' needs runner '$__testing_dispatch__run_suite__runner', which is not registered."
    return 1
  fi

  __testing_dispatch__run_suite__i=0
  set --
  while [ "$__testing_dispatch__run_suite__i" -lt "$__testing_dispatch__run_suite__count" ]; do
    set -- "$@" "$(@get "$__testing_dispatch__run_suite__files" ".[$__testing_dispatch__run_suite__i]")"
    __testing_dispatch__run_suite__i=$((__testing_dispatch__run_suite__i + 1))
  done

  log "testing/dispatch: running suite '$__testing_dispatch__run_suite__suite' via runner '$__testing_dispatch__run_suite__runner' ($__testing_dispatch__run_suite__count file(s))."
  __testing_dispatch__run_suite__total="$(testing_metrics_suite_total "$__testing_dispatch__run_suite__cfg")"
  __testing_dispatch__run_suite__started="$(time_epoch_seconds)"
  __testing_dispatch__run_suite__failed=0
  __testing_dispatch__invoke_runner \
    "$__testing_dispatch__run_suite__collect" \
    "$__testing_dispatch__run_suite__runner" \
    "$__testing_dispatch__run_suite__cfg" \
    "$@" \
    || __testing_dispatch__run_suite__failed=1
  __testing_dispatch__note_row \
    "$__testing_dispatch__run_suite__collect" \
    "$__testing_dispatch__run_suite__suite" \
    "$__testing_dispatch__run_suite__runner" \
    "$__testing_dispatch__run_suite__count" \
    "$__testing_dispatch__run_suite__total" \
    "$__testing_dispatch__run_suite__started" \
    "$(__testing_dispatch__status_word "$__testing_dispatch__run_suite__failed")" \
    "$__testing_dispatch__run_suite__files"

  return "$__testing_dispatch__run_suite__failed"
}

:<<'DOC'
Reads the current code review's full label set as a struct array.

Reads its forge context from environment variables:
  FORGE_REVIEW_IID       code review identifier (falls back to CI_MERGE_REQUEST_IID)
  FORGE_API_URL          forge REST API base URL (falls back to CI_API_V4_URL)
  FORGE_PROJECT_ID       forge project id (falls back to CI_PROJECT_ID)
  FORGE_TOKEN            read-scoped auth token (falls back to GITLAB_TOKEN,
                         FORGE_PR_TOKEN, CI_JOB_TOKEN)

Outside a code-review pipeline it logs and returns an empty array (so the caller
stays non-blocking); it returns 1 only on a genuine misconfiguration (missing API
URL/project/token) or an API failure. This reads the live label set from the
API, so a label added mid-review counts.

Usage: testing_review_labels
DOC
testing_review_labels() {
  __testing_dispatch__from_review__iid="${FORGE_REVIEW_IID:-${CI_MERGE_REQUEST_IID:-}}"
  if [ -z "$__testing_dispatch__from_review__iid" ]; then
    log "testing/dispatch: no code review in context (FORGE_REVIEW_IID unset); no labels to read."
    @arr
    return 0
  fi

  __testing_dispatch__from_review__base="${FORGE_API_URL:-${CI_API_V4_URL:-}}"
  __testing_dispatch__from_review__project="${FORGE_PROJECT_ID:-${CI_PROJECT_ID:-}}"
  __testing_dispatch__from_review__token="${FORGE_TOKEN:-${GITLAB_TOKEN:-${FORGE_PR_TOKEN:-${CI_JOB_TOKEN:-}}}}"

  if [ -z "$__testing_dispatch__from_review__base" ] || [ -z "$__testing_dispatch__from_review__project" ] || [ -z "$__testing_dispatch__from_review__token" ]; then
    error "testing/dispatch: cannot read review labels -- need FORGE_API_URL, FORGE_PROJECT_ID, and a token (FORGE_TOKEN)."
    return 1
  fi

  __testing_dispatch__fetch_labels \
    "$__testing_dispatch__from_review__base" \
    "$__testing_dispatch__from_review__project" \
    "$__testing_dispatch__from_review__iid" \
    "$__testing_dispatch__from_review__token"
}

:<<'DOC'
Reads the current code review's area/* labels and returns the bare area names.
Thin wrapper over testing_review_labels + testing_areas_from_labels.

Usage: testing_area_names_from_review
DOC
testing_area_names_from_review() {
  __testing_dispatch__area_names_from_review__labels="$(testing_review_labels)" || return 1
  testing_areas_from_labels "$__testing_dispatch__area_names_from_review__labels"
}

:<<'DOC'
Network seam: fetches the code review and echoes its labels as a struct array.
Isolated as its own function so tests can stub it without a live API.

Expects the forge's review endpoint to return an object with a .labels array of
label-name strings -- exactly the input testing_areas_from_labels expects.

  $1 api_base   $2 project_id   $3 iid   $4 token
DOC
__testing_dispatch__fetch_labels() {
  __testing_dispatch__fetch_labels__url="${1}/projects/${2}/merge_requests/${3}"
  __testing_dispatch__fetch_labels__opts="$(@obj '.auth' "Bearer $4")"

  __testing_dispatch__fetch_labels__resp="$(http_get \
    "$__testing_dispatch__fetch_labels__url" "$__testing_dispatch__fetch_labels__opts")" || return 1

  @get "$__testing_dispatch__fetch_labels__resp" '.labels' "$(@arr)"
}
