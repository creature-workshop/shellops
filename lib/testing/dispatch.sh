#!/bin/sh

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

Usage:
  import "$SHELLOPS_DIR/lib/testing/dispatch.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"   # register runners
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"

  testing_run_impacted "$area_names"           # resolve + dispatch for explicit areas
  names="$(testing_area_names_from_review)"    # read area/* labels off the review
DOC

import \
  "$SHELLOPS_DIR/lib/testing/api.sh" \
  "$SHELLOPS_DIR/lib/areas/api.sh" \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh"

# The read token, as the chain testing_review_labels falls back through.
fingerprint_secret FORGE_TOKEN GITLAB_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN

# Co-located filter that unions two suite-keyed selection maps, resolved under
# $SHELLOPS_DIR.
__testing_dispatch__MERGE_SELECTED="$SHELLOPS_DIR/lib/testing/merge_selected.jq"

# The review label that forces a full run, bypassing impacted-test selection.
__testing_dispatch__FULL_SUITE_LABEL="testing/full-suite"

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
  __testing_dispatch__run_impacted__changed="${2:-$(@arr)}"
  __testing_dispatch__run_impacted__added="${3:-$(@arr)}"
  __testing_dispatch__run_impacted__config="$(load_areas_config)"

  # No testing config: the repo has not opted into selection, so run the full
  # suite rather than nothing.
  if ! @defined "$__testing_dispatch__run_impacted__config"; then
    log "testing/dispatch: no testing config -- running the full suite for every framework."
    testing_run_all_frameworks
    return
  fi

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
    log "testing/dispatch: full suite forced -- running every runner in full."
    testing_run_full_suites "$__testing_dispatch__run_impacted__suites"
    return
  fi

  if testing_config_changed "$__testing_dispatch__run_impacted__changed"; then
    log "testing/dispatch: the testing config ($(areas_config_path)) changed -- running the full suite for every runner."
    testing_run_full_suites "$__testing_dispatch__run_impacted__suites"
    return
  fi

  # No area/* labels on the review: run the full suite, never zero tests.
  if [ "$(@len "$1")" -eq 0 ]; then
    log "testing/dispatch: no area/* labels on the review -- running the full suite for every runner."
    testing_run_full_suites "$__testing_dispatch__run_impacted__suites"
    return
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
    log "testing/dispatch: mapping drift -- running the full suite for every runner."
    testing_run_full_suites "$__testing_dispatch__run_impacted__suites"
    return
  fi

  if __testing_dispatch__any_full_suite "$__testing_dispatch__run_impacted__picked"; then
    log "testing/dispatch: an impacted area is tagged full_suite -- running the full suite for every runner."
    testing_run_full_suites "$__testing_dispatch__run_impacted__suites"
    return
  fi

  if [ "$(@len "$__testing_dispatch__run_impacted__unmapped")" -gt 0 ]; then
    __testing_dispatch__run_impacted_net_new \
      "$__testing_dispatch__run_impacted__changed" \
      "$__testing_dispatch__run_impacted__added" \
      "$__testing_dispatch__run_impacted__unmapped" \
      "$__testing_dispatch__run_impacted__picked" \
      "$__testing_dispatch__run_impacted__names" \
      "$__testing_dispatch__run_impacted__suites"
    return
  fi

  if [ "$(@len "$(@intersect "$1" "$(@arr new)")")" -gt 0 ]; then
    log "testing/dispatch: area/new with no net-new files -- running the full suite for every runner."
    testing_run_full_suites "$__testing_dispatch__run_impacted__suites"
    return
  fi

  __testing_dispatch__run_impacted_scoped \
    "$__testing_dispatch__run_impacted__picked" \
    "$__testing_dispatch__run_impacted__suites" \
    "$__testing_dispatch__run_impacted__names"
}

:<<'DOC'
Handles a review with net-new (added-and-unmapped) files. A purely net-new
review runs only the added files' own derived tests, alongside any impacted
mapped area's tests; a review that also edits code, or whose added files no
runner claims, runs the full suite (zero tests is never safe).

  $1 changed   $2 added   $3 unmapped (all added here)   $4 picked mapped areas
  $5 mapped area names   $6 effective suites
DOC
__testing_dispatch__run_impacted_net_new() {
  if ! __testing_dispatch__pure_net_new "$1" "$2"; then
    log "testing/dispatch: net-new files alongside edited code -- running the full suite for every runner."
    testing_run_full_suites "$6"
    return
  fi

  __testing_dispatch__net_new__derived="$(testing_derive_for_files "$3" "$6")"
  if [ "$(@len "$(@keys "$__testing_dispatch__net_new__derived")")" -eq 0 ]; then
    log "testing/dispatch: net-new files no runner claims -- running the full suite for every runner."
    testing_run_full_suites "$6"
    return
  fi

  __testing_dispatch__net_new__mapped="$(__testing_dispatch__resolve_selected "$4" "$6" "$5")"
  __testing_dispatch__net_new__selected="$(__testing_dispatch__merge_selected \
    "$__testing_dispatch__net_new__mapped" \
    "$__testing_dispatch__net_new__derived")"

  log "testing/dispatch: purely net-new review -- running the added files' own derived tests."
  testing_dispatch_selected "$__testing_dispatch__net_new__selected" "$6"
}

:<<'DOC'
Resolves the impacted areas' tests and dispatches them; a clean no-op (returns 0)
when no test files resolve.

  $1 picked areas   $2 effective suites   $3 area names
DOC
__testing_dispatch__run_impacted_scoped() {
  log "testing/dispatch: deriving test files for the impacted areas..."
  __testing_dispatch__scoped__selected="$(__testing_dispatch__resolve_selected "$1" "$2" "$3")"
  if [ "$(@len "$(@keys "$__testing_dispatch__scoped__selected")")" -eq 0 ]; then
    log "testing/dispatch: no impacted tests for areas $3; nothing to run."
    return 0
  fi
  testing_dispatch_selected "$__testing_dispatch__scoped__selected" "$2"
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

    __testing_dispatch__full__runner="$(@get "$1" \
      ".\"$__testing_dispatch__full__suite\".runner" "$__testing_dispatch__full__suite")"

    if ! testing_adapter_registered "$__testing_dispatch__full__runner"; then
      error "testing/dispatch: suite '$__testing_dispatch__full__suite' needs runner '$__testing_dispatch__full__runner', which is not registered."
      __testing_dispatch__full__failed=1
      continue
    fi

    log "testing/dispatch: running full suite '$__testing_dispatch__full__suite' via runner '$__testing_dispatch__full__runner'."
    if ! testing_run "$__testing_dispatch__full__runner" \
      "$(@get "$1" ".\"$__testing_dispatch__full__suite\"")"; then
      __testing_dispatch__full__failed=1
    fi
  done

  return "$__testing_dispatch__full__failed"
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

    log "testing/dispatch: $__testing_dispatch__all_frameworks__id: running full suite."
    if ! testing_run "$__testing_dispatch__all_frameworks__id" \
      "$(testing_suite_defaults "$__testing_dispatch__all_frameworks__id")"; then
      __testing_dispatch__all_frameworks__failed=1
    fi
  done

  return "$__testing_dispatch__all_frameworks__failed"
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

  $1 suite   $2 files (struct array)   $3 suites config
DOC
__testing_dispatch__run_suite() {
  __testing_dispatch__run_suite__suite="$1"
  __testing_dispatch__run_suite__files="$2"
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
  testing_run "$__testing_dispatch__run_suite__runner" "$__testing_dispatch__run_suite__cfg" "$@"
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
