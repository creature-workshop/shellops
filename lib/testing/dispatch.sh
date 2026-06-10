#!/bin/sh

:<<'DOC'
Label-driven impacted-test dispatch for Test Impact Analysis (TIA).

Reads area/* labels from a code review, resolves the per-suite test files for
those areas through the resolver, and dispatches each suite to its framework
runner.

The selection logic is pure and framework-agnostic -- it reuses the resolver
(testing_attach_tests, testing_tests_for_areas) and the filesystem area model
(areas.api.sh). Only the label read touches the network, behind a single seam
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
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/api.sh"   # register runners
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/api.sh"

  testing_run_impacted "$area_names"           # resolve + dispatch for explicit areas
  names="$(testing_area_names_from_review)"    # read area/* labels off the review
DOC

import \
  "$SHELLOPS_DIR/lib/testing/api.sh" \
  "$SHELLOPS_DIR/lib/areas/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh"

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
Resolves the impacted tests for a set of areas and dispatches each suite to its
runner. The overall exit code is non-zero if any suite failed.

  area_names  [<area>, ...]  bare area names (e.g. from testing_areas_from_labels)

Reads the areas config from the manifest. With no areas config, or no impacted
tests for the named areas, this is a clean no-op (logs and returns 0) so a repo
without a TIA `areas` block never fails the job. Areas, suites, and the resolver
derive .tests from the filesystem before selection, so explicit test overrides
and filesystem-derived tests both count.

Usage: testing_run_impacted "$area_names"
DOC
testing_run_impacted() {
  __testing_dispatch__run_impacted__config="$(load_areas_config)"
  if ! @defined "$__testing_dispatch__run_impacted__config"; then
    log "testing/dispatch: no areas config in manifest; nothing to run."
    return 0
  fi

  __testing_dispatch__run_impacted__suites="$(@get "$__testing_dispatch__run_impacted__config" '.suites' "$(@obj)")"

  if ! testing_validate_suites "$__testing_dispatch__run_impacted__suites"; then
    error "testing/dispatch: invalid areas.suites config (see schema errors above)."
    return 1
  fi

  # Expand each suite to its effective config -- the runner's defaults overlaid
  # with the manifest's overrides -- so the resolver and dispatch both see a
  # complete suite even when the manifest only names a runner.
  __testing_dispatch__run_impacted__suites="$(__testing_dispatch__effective_suites \
    "$__testing_dispatch__run_impacted__suites")"

  __testing_dispatch__run_impacted__areas="$(compute_areas "$__testing_dispatch__run_impacted__config")" || return 1
  __testing_dispatch__run_impacted__attached="$(testing_attach_tests \
    "$__testing_dispatch__run_impacted__areas" "$__testing_dispatch__run_impacted__suites")"
  __testing_dispatch__run_impacted__selected="$(testing_tests_for_areas \
    "$__testing_dispatch__run_impacted__attached" "$1")"

  if [ "$(@len "$(@keys "$__testing_dispatch__run_impacted__selected")")" -eq 0 ]; then
    log "testing/dispatch: no impacted tests for areas $1; nothing to run."
    return 0
  fi

  testing_dispatch_selected \
    "$__testing_dispatch__run_impacted__selected" \
    "$__testing_dispatch__run_impacted__suites"
}

:<<'DOC'
Expands a manifest `suites` object into effective suite configs: each suite is
its runner's defaults (testing_suite_defaults) overlaid with the manifest's
overrides, so a runner-only suite like { "runner": "cargo" } gains the layout the
resolver needs. The `runner` defaults to the suite key when the manifest omits it.

  suites  {"<suite>": {"runner": <id>, <overrides>}, ...}

Usage: __testing_dispatch__effective_suites "$suites"
DOC
__testing_dispatch__effective_suites() {
  @reduce __testing_dispatch__merge_suite_defaults "$(@entries "$1")" "$(@obj)"
}

:<<'DOC'
@reduce callback: writes one suite's effective config (runner defaults overlaid
with the manifest overrides) into the accumulating object.

  $1 acc (object)   $2 suite entry ({key, value})
DOC
__testing_dispatch__merge_suite_defaults() {
  __testing_dispatch__merge__suite="$(@get "$2" '.key')"
  __testing_dispatch__merge__cfg="$(@get "$2" '.value')"
  __testing_dispatch__merge__runner="$(@get "$__testing_dispatch__merge__cfg" \
    '.runner' "$__testing_dispatch__merge__suite")"
  __testing_dispatch__merge__cfg="$(@set "$__testing_dispatch__merge__cfg" \
    '.runner' "$__testing_dispatch__merge__runner")"
  __testing_dispatch__merge__defaults="$(testing_suite_defaults "$__testing_dispatch__merge__runner")"

  @set "$1" ".\"$__testing_dispatch__merge__suite\"" \
    "$(@merge "$__testing_dispatch__merge__defaults" "$__testing_dispatch__merge__cfg")"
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
  testing_run "$__testing_dispatch__run_suite__runner" "$@"
}

:<<'DOC'
Reads the current code review's area/* labels and returns the bare area names.

Reads its forge context from environment variables:
  FORGE_REVIEW_IID       code review identifier (falls back to CI_MERGE_REQUEST_IID)
  FORGE_API_URL          forge REST API base URL (falls back to CI_API_V4_URL)
  FORGE_PROJECT_ID       forge project id (falls back to CI_PROJECT_ID)
  FORGE_TOKEN            read-scoped auth token (falls back to GITLAB_TOKEN,
                         FORGE_PR_TOKEN, CI_JOB_TOKEN)

Returns the sorted, unique area-name array on stdout. Outside a code-review
pipeline it logs and returns "[]" (so the caller stays non-blocking); it returns
1 only on a genuine misconfiguration (missing API URL/project/token) or an API
failure. Unlike snapshotted CI label variables, this reads the live label set
from the API.

Usage: testing_area_names_from_review
DOC
testing_area_names_from_review() {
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

  __testing_dispatch__from_review__labels="$(__testing_dispatch__fetch_labels \
    "$__testing_dispatch__from_review__base" \
    "$__testing_dispatch__from_review__project" \
    "$__testing_dispatch__from_review__iid" \
    "$__testing_dispatch__from_review__token")" || return 1

  testing_areas_from_labels "$__testing_dispatch__from_review__labels"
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
