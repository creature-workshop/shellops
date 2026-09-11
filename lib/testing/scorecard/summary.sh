#!/bin/sh

import "$SHELLOPS_DIR/lib/testing/scorecard/api.sh"

:<<'DOC'
The scorecard as the short markdown a comment carries.

The terminal report is a wall of rows for whoever asked for it; a comment is
read by someone who did not ask, so the summary says only what would change a
decision: whether the mapping is complete, how narrow selection is running, and
what it is buying. Everything else stays in the report the summary points at.

  testing_scorecard_summary  the scorecard as markdown

Usage:
  import "$SHELLOPS_DIR/lib/testing/scorecard/summary.sh"

  testing_scorecard_summary "$(testing_scorecard)"
DOC

:<<'DOC'
Renders a scorecard struct as markdown on stdout.

args:
  $1  The scorecard (from testing_scorecard)

Usage: testing_scorecard_summary "$scorecard"

Example, this repo over a month of recorded runs:

  ## Test selection

  **Mapping:** 67 areas, complete

  - unmapped files: 0
  - missing area paths: 0
  - dead test entries: 0
  - orphan tests: 0
  - untested areas: 0
  - unlisted importer tests: 12

  **Rollout:** 24 runs (19 selected, 5 full suite)

  - selection ratio: 7.3%
  - time saved: 105m
  - most common selection reason: impacted_areas (19 runs)

The reason line says which branch of the dispatch decision dominated:
"impacted_areas (19 runs)" reads as selection mostly narrowing, while
"no_labels (19 runs)" would read as most MRs never getting labeled -- wide
runs whose fix is labeling, not the resolver.
DOC
testing_scorecard_summary() {
  if ! @is_true "$(@get "$1" '.configured' 'false')"; then
    printf '%s\n' "## Test selection"
    printf '\n%s\n' "No testing config in this repo, so there is nothing to score."
    return 0
  fi

  printf '%s\n' "## Test selection"
  printf '\n'
  __scorecard_summary__mapping "$(@get "$1" '.summary')"
  printf '\n'
  __scorecard_summary__rollout "$(@get "$1" '.rollout' "$(@obj)")"
}

:<<'DOC'
The mapping-health section: the verdict, then the gap counts behind it.

args:
  $1  The summary block
DOC
__scorecard_summary__mapping() {
  printf '**Mapping:** %s areas, %s\n\n' \
    "$(@get "$1" '.areas')" \
    "$(__scorecard_summary__verdict "$(@get "$1" '.ready' 'false')")"
  printf -- '- unmapped files: %s\n' "$(@get "$1" '.unmapped_files')"
  printf -- '- missing area paths: %s\n' "$(@get "$1" '.missing_paths')"
  printf -- '- dead test entries: %s\n' "$(@get "$1" '.dead_tests')"
  printf -- '- orphan tests: %s\n' "$(@get "$1" '.orphan_tests')"
  printf -- '- untested areas: %s\n' "$(@get "$1" '.untested_areas' 0)"
  printf -- '- unlisted importer tests: %s\n' "$(@get "$1" '.unlisted_importer_tests')"
}

:<<'DOC'
The mapping verdict in words.

args:
  $1  The ready flag
DOC
__scorecard_summary__verdict() {
  if @is_true "$1"; then
    printf 'complete\n'
    return 0
  fi
  printf 'incomplete\n'
}

:<<'DOC'
The rollout section: what the recorded runs say selection is doing, or that
nothing has recorded a run yet.

args:
  $1  The rollout block ({} when absent)
DOC
__scorecard_summary__rollout() {
  if [ "$(@len "$1")" -eq 0 ]; then
    printf '**Rollout:** no runs recorded yet.\n'
    return 0
  fi

  printf '**Rollout:** %s runs (%s selected, %s full suite)\n\n' \
    "$(@get "$1" '.runs')" \
    "$(@get "$1" '.selected_runs')" \
    "$(@get "$1" '.full_suite_runs')"
  printf -- '- selection ratio: %s\n' "$(testing_metrics_ratio_display \
    "$(@get "$1" '.selected_tests')" \
    "$(@get "$1" '.selectable_tests')"
  )"
  printf -- '- time saved: %s\n' "$(testing_metrics_minutes_display \
    "$(@get "$1" '.seconds_saved')"
  )"
  printf -- '- flaky tests (passed on retry): %s\n' "$(@get "$1" '.flaky_tests' 0)"
  printf -- '- most common selection reason: %s (%s runs)\n' \
    "$(@get "$1" '.top_reason.reason')" \
    "$(@get "$1" '.top_reason.runs')"
}
