#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/testing/resolver.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/api.sh" \
  "$SHELLOPS_DIR/lib/testing/trace/location.sh" \
  "$SHELLOPS_DIR/lib/testing/trace/audit.sh" \
  "$SHELLOPS_DIR/lib/areas/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh"

:<<'DOC'
Readiness reporting for impact-based test selection.

Selection is only as safe as the area mapping is complete, and nothing else
measures that completeness. This module computes the report the rollout's
promotion gates read (planning/docs/test-selection.md), entirely read-only
from the manifest and tree:

  unmapped       tracked source files (outside the test trees) no area covers
  missing_paths  area paths that no longer exist on disk
  dead_tests     explicit test entries matching nothing on disk
  orphans        test files under a suite root that no area would ever select
  untested_areas code areas with no test attached and no inert declaration
  undeclared_dirs directories under a grouping area that no child area claims
  trace_gaps     files a test was traced reading that a change to would not
                 select it, when a trace map has been recorded
  reach_gaps     suites a test was traced reaching outside its process tree
                 from, an address or a program the trace cannot follow, that
                 the config does not mark out_of_tree

plus per-area rows (paths, per-suite test counts, how many of those the
importers of the area brought, flags) and a summary whose .ready flag is the
phase-1 entry criterion: every tracked path mapped, no dead references, no
orphans, no untested area. undeclared_dirs is advisory and stays out of
that verdict: an undeclared directory's files fall to the grouping area and
run whatever it runs, so the gap costs time, never safety. trace_gaps and
reach_gaps are advisory too, for now: the one names a dependency no scanner
saw, the other a suite whose map is incomplete by nature, and both are
present only when a traced full run has left a map (lib/testing/trace).

Mapping health answers "is selection safe to switch on?". The rollout block
answers "was it worth switching on?", summed from the per-run metrics records
(lib/testing/metrics/api.sh). No records, no block: leaving it out entirely
keeps "never measured" from reading as "measured zero".

Consumers (testing_scorecard is the struct, testing_scorecard_render the
human view):

  CI gate         a job runs `ops test scorecard --json`, then gates on
                  `.summary.ready` (or specific gap counts) to block a merge
                  while the mapping is incomplete.
  Drift watch     a scheduled job diffs `.gaps` and opens an issue when a
                  previously-clean repo grows unmapped paths or orphan tests.
  Local pre-flight a maintainer runs `ops test scorecard` before opening an
                  MR that adds an area, to confirm no orphans or dead entries.
  README render   `--json` feeds the badge / SVG card renderer (OPS-266); the
                  coverage rows below are what make that worth rendering.
DOC

__scorecard__UNMAPPED="$SHELLOPS_DIR/lib/testing/scorecard/unmapped_files.jq"
__scorecard__AREA_PATHS="$SHELLOPS_DIR/lib/testing/scorecard/area_paths.jq"
__scorecard__DEAD_TESTS="$SHELLOPS_DIR/lib/testing/scorecard/dead_tests.jq"
__scorecard__ORPHANS="$SHELLOPS_DIR/lib/testing/scorecard/orphans.jq"
__scorecard__AREA_ROWS="$SHELLOPS_DIR/lib/testing/scorecard/area_rows.jq"
__scorecard__UNTESTED_AREAS="$SHELLOPS_DIR/lib/testing/scorecard/untested_areas.jq"
__scorecard__UNDECLARED_DIRS="$SHELLOPS_DIR/lib/testing/scorecard/undeclared_dirs.jq"
__scorecard__RENDER="$SHELLOPS_DIR/lib/testing/scorecard/render.jq"

:<<'DOC'
The gate into phase 2 (planning/docs/test-selection.md, Rollout phases): how
many narrowed and inert runs in a row without missed failures since the last
would-be escape the phase-1 shadow must show before selection gates merge
requests. The count a report is judged against when its entrypoint names
none.
DOC
__scorecard__CLEAN_STREAK_GOAL=20

# The field separator area_paths.jq emits, for the missing-path read loop.
__scorecard__TAB="$(printf '\t')"

: <<'DOC'
The testing jq module library, handed to jq with -L so each gap filter can
`include "testing"` -- the area-coverage and glob rules the resolver selects by
too.
DOC
__scorecard__JQLIB="$SHELLOPS_DIR/lib/testing/jq"

:<<'DOC'
A full scorecard report.

args:
  $1  The per-area rows (array of rows)
  $2  The gaps block
  $3  The summary block
DOC
__scorecard__report() {
  @obj \
    '.configured' "$(@true)" \
    '.areas' "$1" \
    '.gaps' "$2" \
    '.summary' "$3"
}

:<<'DOC'
The report for a repo with no testing config -- nothing to score.
DOC
__scorecard__unconfigured_report() {
  @obj '.configured' "$(@false)"
}

:<<'DOC'
The gaps block of a report.

args:
  $1  The unmapped block ({files, top_level})
  $2  The missing-path findings (array)
  $3  The dead-test findings (array)
  $4  The orphans block ({"<suite>": [<file>, ...]})
  $5  The untested areas (array of names)
  $6  The undeclared directories (array of {area, path})
DOC
__scorecard__gaps() {
  @obj \
    '.unmapped' "$1" \
    '.missing_paths' "$2" \
    '.dead_tests' "$3" \
    '.orphans' "$4" \
    '.untested_areas' "$5" \
    '.undeclared_dirs' "$6"
}

:<<'DOC'
One missing-area-path finding.

args:
  $1  The area name
  $2  The path that no longer exists on disk
DOC
__scorecard__missing_path_finding() {
  @obj \
    '.area' "$1" \
    '.path' "$2"
}

:<<'DOC'
The summary block of a report: the area count, the gap counts, and the
ready verdict.

args:
  $1  The area count
  $2  The gap counts ({unmapped_files, missing_paths, dead_tests,
      orphan_tests, untested_areas, undeclared_dirs})
  $3  The ready verdict (true/false)
DOC
__scorecard__summary_block() {
  __scorecard__summary_block__with_areas="$(@set "$2" '.areas' "$1")" || return 1
  @set "$__scorecard__summary_block__with_areas" '.ready' "$3"
}

:<<'DOC'
Builds the full scorecard for $PROJ as a JSON struct (see the constructors
above for the shape). A repo with no `testing` block yields
{"configured": false}. Returns 1 when the manifest's testing.suites config
fails schema validation, and when any check could not answer.

Every step is bound to a name and its status checked before the next reads it.
A check that fell over answered nothing, and an absent answer counted as zero
gaps would report a perfect mapping nobody measured.

args:
  $1  Options ({clean_streak_goal}), each optional; absent, the report is
      judged against the module's defaults

Usage: testing_scorecard
       testing_scorecard "$(@obj '.clean_streak_goal' 10)"
DOC
testing_scorecard() {
  __scorecard__options="${1:-}"
  @defined "$__scorecard__options" || __scorecard__options="$(@obj)"
  __scorecard__goal="$(@get "$__scorecard__options" '.clean_streak_goal' "$__scorecard__CLEAN_STREAK_GOAL")"

  __scorecard__config="$(load_areas_config)"
  if ! @defined "$__scorecard__config"; then
    __scorecard__unconfigured_report
    return 0
  fi

  __scorecard__suites_cfg="$(@get "$__scorecard__config" '.suites' "$(@obj)")" || return 1
  if ! testing_validate_suites "$__scorecard__suites_cfg"; then
    error "testing/scorecard: invalid testing.suites config (see schema errors above)."
    return 1
  fi
  __scorecard__suites="$(testing_effective_suites "$__scorecard__suites_cfg")" || return 1

  __scorecard__areas="$(compute_areas "$__scorecard__config")" || return 1
  __scorecard__attached="$(testing_attach_tests \
    "$__scorecard__areas" \
    "$__scorecard__suites"
  )" || return 1

  # One snapshot of the tracked tree, so every gap check reads the same set.
  __scorecard__files="$(__scorecard__tracked_files)" || return 1
  __scorecard__gaps_block="$(__scorecard__gap_checks \
    "$__scorecard__areas" \
    "$__scorecard__attached" \
    "$__scorecard__suites" \
    "$__scorecard__files"
  )" || return 1
  __scorecard__rows="$(__scorecard__area_rows "$__scorecard__attached")" || return 1
  __scorecard__summary_value="$(__scorecard__summary \
    "$__scorecard__rows" \
    "$__scorecard__gaps_block"
  )" || return 1
  __scorecard__built="$(__scorecard__report \
    "$__scorecard__rows" \
    "$__scorecard__gaps_block" \
    "$__scorecard__summary_value"
  )" || return 1

  __scorecard__with_trace_gaps "$__scorecard__built" "$__scorecard__attached" "$__scorecard__suites" || return 1
  __scorecard__with_rollout "$__scorecard__built" "$__scorecard__goal"
}

:<<'DOC'
Sets __scorecard__built to the report with the trace map's findings on it:
the audit's, as .gaps.trace_gaps and their count in .summary.trace_gaps,
and the suites seen reaching outside their tree unmarked, as
.gaps.reach_gaps and their count in .summary.reach_gaps, when a trace map
has been recorded; leaves it unchanged when none has, so a report that
never audited does not read as one that found nothing.

args:
  $1  The report
  $2  The attached areas
  $3  The effective suites
DOC
__scorecard__with_trace_gaps() {
  __scorecard__with_trace_gaps__map="$(testing__trace__latest_map)" || return 1
  if ! @defined "$__scorecard__with_trace_gaps__map"; then
    __scorecard__built="$1"
    return 0
  fi

  __scorecard__with_trace_gaps__findings="$(testing__trace__audit \
    "$__scorecard__with_trace_gaps__map" \
    "$2"
  )" || return 1
  __scorecard__with_trace_gaps__reach="$(testing__trace__reach \
    "$__scorecard__with_trace_gaps__map" \
    "$3"
  )" || return 1
  __scorecard__built="$(@set "$1" \
    '.gaps.trace_gaps' "$__scorecard__with_trace_gaps__findings" \
    '.summary.trace_gaps' "$(@len "$__scorecard__with_trace_gaps__findings")" \
    '.gaps.reach_gaps' "$__scorecard__with_trace_gaps__reach" \
    '.summary.reach_gaps' "$(@len "$__scorecard__with_trace_gaps__reach")"
  )"
}

:<<'DOC'
Runs every gap check over one snapshot of the tree and returns the gaps block,
failing when any of them could not answer.

args:
  $1  The areas object (pre-attach)
  $2  The attached areas
  $3  The effective suites
  $4  The tracked files (struct array)
DOC
__scorecard__gap_checks() {
  __scorecard__gap_checks__unmapped="$(__scorecard__unmapped "$1" "$3" "$4")" || return 1
  __scorecard__gap_checks__missing="$(__scorecard__missing_paths "$1")" || return 1
  __scorecard__gap_checks__dead="$(__scorecard__dead_tests "$1" "$4")" || return 1
  __scorecard__gap_checks__orphans="$(__scorecard__orphans "$2" "$3" "$4")" || return 1
  __scorecard__gap_checks__untested="$(__scorecard__untested_areas "$2")" || return 1
  __scorecard__gap_checks__undeclared="$(__scorecard__undeclared_dirs "$1" "$4")" || return 1

  __scorecard__gaps \
    "$__scorecard__gap_checks__unmapped" \
    "$__scorecard__gap_checks__missing" \
    "$__scorecard__gap_checks__dead" \
    "$__scorecard__gap_checks__orphans" \
    "$__scorecard__gap_checks__untested" \
    "$__scorecard__gap_checks__undeclared"
}

:<<'DOC'
The areas that are code no test speaks for: no test attached, not declared
inert, not a full-suite area, not a virtual grouping. A gap like any other:
selection has nothing to run for such an area, and nothing to run proves
nothing.

args:
  $1  The attached areas
DOC
__scorecard__untested_areas() {
  @jq "$__scorecard__UNTESTED_AREAS" "$(__scorecard__area_rows "$1")"
}

:<<'DOC'
Directories directly under a grouping area's source that no area's source
claims, as an array of {area, path} findings. A grouping area is one with
declared children; a leaf's internal directories are not reported. Advisory:
the files fall to the grouper and run whatever it runs, so the summary counts
these and the ready verdict does not.

  undeclared_dirs  ->  [{"area": "lib", "path": "lib/log"}]

args:
  $1  The areas object
  $2  The tracked files (struct array)
DOC
__scorecard__undeclared_dirs() {
  @jq "$__scorecard__UNDECLARED_DIRS" \
    "$1" \
    -L "$__scorecard__JQLIB" \
    --argjson files "$2"
}

:<<'DOC'
Prints true when a report carries what a gate reads: an unconfigured report, or
a configured one whose areas, gaps and summary each hold their own type.

args:
  $1  The scorecard report

Usage: [ "$(testing_scorecard_is_well_formed "$report")" = true ] || exit 1
DOC
testing_scorecard_is_well_formed() {
  if ! @is_valid "$1"; then
    @false
    return 0
  fi

  if ! @is_true "$(@get "$1" '.configured' "$(@false)")"; then
    @true
    return 0
  fi

  __scorecard__blocks_typed "$1"
}

:<<'DOC'
Prints true when a configured report's areas, gaps, summary and ready verdict
each hold the type the constructors above give them.

args:
  $1  The scorecard report
DOC
__scorecard__blocks_typed() {
  if [ "$(@typeof "$1" '.areas')" = array ] \
    && [ "$(@typeof "$1" '.gaps')" = object ] \
    && [ "$(@typeof "$1" '.summary')" = object ] \
    && [ "$(@typeof "$1" '.summary.ready')" = boolean ]; then
    @true
  else
    @false
  fi
}

:<<'DOC'
The report with its rollout block, when any run has been recorded; the report
unchanged when none has. The block carries the clean streak goal it is read
against, so a consumer of the JSON sees the count beside the gate.

args:
  $1  The report
  $2  The clean streak goal
DOC
__scorecard__with_rollout() {
  __scorecard__with_rollout__records="$(testing_metrics_records)" || return 1
  if [ "$(@len "$__scorecard__with_rollout__records")" -eq 0 ]; then
    printf '%s\n' "$1"
    return 0
  fi

  __scorecard__with_rollout__rollup="$(testing_metrics_rollup \
    "$__scorecard__with_rollout__records"
  )" || return 1
  __scorecard__with_rollout__judged="$(@set \
    "$__scorecard__with_rollout__rollup" \
    '.clean_streak_goal' \
    "$2"
  )" || return 1

  @set "$1" '.rollout' "$__scorecard__with_rollout__judged"
}

:<<'DOC'
Renders a scorecard struct as a human report on stdout. The report text is
one jq pass (render.jq); only the rollout's display figures are rendered
here first, through the same metrics display helpers every other consumer
shows them through.

args:
  $1  The scorecard (from testing_scorecard)

Usage: testing_scorecard_render "$scorecard"
DOC
testing_scorecard_render() {
  @let "$1" __testing_scorecard_render__ configured rollout
  @defined "$__testing_scorecard_render__configured" \
    || __testing_scorecard_render__configured="$(@false)"
  @defined "$__testing_scorecard_render__rollout" \
    || __testing_scorecard_render__rollout="$(@obj)"

  if ! @is_true "$__testing_scorecard_render__configured"; then
    log "testing scorecard: no testing config in manifest.json -- nothing to score."
    return 0
  fi

  __scorecard__render__ratio=""
  __scorecard__render__saved=""
  __scorecard__render__streak=""
  if [ "$(@len "$__testing_scorecard_render__rollout")" -gt 0 ]; then
    @let "$__testing_scorecard_render__rollout" __testing_scorecard_render__ selected_tests selectable_tests seconds_saved clean_streak last_escape_at clean_streak_goal
    __scorecard__render__ratio="$(testing_metrics_ratio_display \
      "$__testing_scorecard_render__selected_tests" \
      "$__testing_scorecard_render__selectable_tests"
    )" || return 1
    __scorecard__render__saved="$(testing_metrics_minutes_display \
      "$__testing_scorecard_render__seconds_saved"
    )" || return 1
    __scorecard__render__streak="$(testing_metrics_streak_display \
      "$__testing_scorecard_render__clean_streak" \
      "$__testing_scorecard_render__last_escape_at" \
      "$__testing_scorecard_render__clean_streak_goal"
    )" || return 1
  fi

  __scorecard__render__text="$(@jq "$__scorecard__RENDER" "$1" \
    -r \
    --arg ratio "$__scorecard__render__ratio" \
    --arg saved "$__scorecard__render__saved" \
    --arg streak "$__scorecard__render__streak"
  )" || return 1

  log "$__scorecard__render__text"
  @unlet __testing_scorecard_render__ configured rollout
  @unlet __testing_scorecard_render__ selected_tests selectable_tests seconds_saved clean_streak last_escape_at clean_streak_goal
}

:<<'DOC'
The repo's tracked files as a struct array of $PROJ-relative paths. Delegates
to git_tracked_files (git index in a work tree, hidden-pruned find otherwise).
DOC
__scorecard__tracked_files() {
  __scorecard__tracked_files__names="$(git_tracked_files "$PROJ")" || return 1
  @split "$__scorecard__tracked_files__names"
}

:<<'DOC'
Unmapped tracked source files for an areas object: {files: [...], top_level:
{...}}. Files under a suite root are excluded -- the orphan check owns the test
trees -- so the effective suites are passed through to read those roots from.

args:
  $1  The areas object
  $2  The effective suites
  $3  The tracked files (struct array)
DOC
__scorecard__unmapped() {
  @jq "$__scorecard__UNMAPPED" \
    "$1" \
    -L "$__scorecard__JQLIB" \
    --argjson files "$3" \
    --argjson suites "$2"
}

:<<'DOC'
Area paths that do not exist on disk, as an array of missing-path findings.
One jq pass emits every area x path pair; the existence test itself is the
shell builtin [ -e ], so a clean mapping pays no per-path process.

args:
  $1  The areas object
DOC
__scorecard__missing_paths() {
  __scorecard__missing_paths__pairs="$(@jq "$__scorecard__AREA_PATHS" "$1" -r)" || return 1
  __scorecard__missing_paths__acc="$(@arr)" || return 1
  while IFS="$__scorecard__TAB" read -r \
    __scorecard__missing_paths__area \
    __scorecard__missing_paths__path
  do
    [ -n "$__scorecard__missing_paths__path" ] || continue
    [ -e "$PROJ/$__scorecard__missing_paths__path" ] && continue
    __scorecard__missing_paths__finding="$(__scorecard__missing_path_finding \
      "$__scorecard__missing_paths__area" \
      "$__scorecard__missing_paths__path"
    )" || return 1
    __scorecard__missing_paths__acc="$(@push \
      "$__scorecard__missing_paths__acc" \
      "$__scorecard__missing_paths__finding"
    )" || return 1
  done <<EOF
$__scorecard__missing_paths__pairs
EOF
  printf '%s\n' "$__scorecard__missing_paths__acc"
}

:<<'DOC'
Explicit test entries (the manifest's per-area .tests overrides) that name
nothing in the tracked tree, as an array of dead-test findings. Every area x
suite x entry is judged in the one dead_tests.jq pass.

args:
  $1  The areas object (pre-attach, so .tests is exactly what the manifest
      declared)
  $2  The tracked files (struct array)
DOC
__scorecard__dead_tests() {
  @jq "$__scorecard__DEAD_TESTS" \
    "$1" \
    -L "$__scorecard__JQLIB" \
    --argjson files "$2"
}

:<<'DOC'
Orphan tests per suite: files under the suite root matching the suite globs
that no area's attached tests include, as {"<suite>": [<file>, ...]}. Suites
with no root (an unregistered or layout-less runner) and suites with no
orphans are absent. Every suite's universe and diff is the one orphans.jq
pass.

args:
  $1  The attached areas (every .tests filled in)
  $2  The effective suites
  $3  The tracked files (struct array)
DOC
__scorecard__orphans() {
  @jq "$__scorecard__ORPHANS" \
    "$1" \
    -L "$__scorecard__JQLIB" \
    --argjson suites "$2" \
    --argjson files "$3"
}

:<<'DOC'
Per-area summary rows from the attached areas, as an array of rows.

args:
  $1  The attached areas
DOC
__scorecard__area_rows() {
  @jq "$__scorecard__AREA_ROWS" \
    "$1" \
    -L "$__scorecard__JQLIB"
}

:<<'DOC'
@reduce callback: adds one array's length to a running count.

args:
  $1  The accumulator (running total)
  $2  The array
DOC
__scorecard__add_len() {
  __scorecard__add_len__total="$1"
  __scorecard__add_len__len="$(@len "$2")" || return 1
  echo "$(( __scorecard__add_len__total + __scorecard__add_len__len ))"
}

:<<'DOC'
The number of findings an array-valued gap field holds.

args:
  $1  The gaps block
  $2  The field path
DOC
__scorecard__gap_count() {
  __scorecard__gap_count__findings="$(@get "$1" "$2" "$(@arr)")" || return 1
  @len "$__scorecard__gap_count__findings"
}

:<<'DOC'
The number of orphan tests across every suite.

args:
  $1  The gaps block
DOC
__scorecard__orphan_count() {
  __scorecard__orphan_count__by_suite="$(@get "$1" '.orphans' "$(@obj)")" || return 1
  __scorecard__orphan_count__lists="$(@values "$__scorecard__orphan_count__by_suite")" || return 1
  @reduce __scorecard__add_len "$__scorecard__orphan_count__lists" 0
}

:<<'DOC'
The gap counts of a report, one per category, as a struct object.

args:
  $1  The gaps block
DOC
__scorecard__gap_counts() {
  __scorecard__gap_counts__unmapped="$(__scorecard__gap_count "$1" '.unmapped.files')" || return 1
  __scorecard__gap_counts__missing="$(__scorecard__gap_count "$1" '.missing_paths')" || return 1
  __scorecard__gap_counts__dead="$(__scorecard__gap_count "$1" '.dead_tests')" || return 1
  __scorecard__gap_counts__orphans="$(__scorecard__orphan_count "$1")" || return 1
  __scorecard__gap_counts__untested="$(__scorecard__gap_count "$1" '.untested_areas')" || return 1
  __scorecard__gap_counts__undeclared="$(__scorecard__gap_count "$1" '.undeclared_dirs')" || return 1

  @obj \
    '.unmapped_files' "$__scorecard__gap_counts__unmapped" \
    '.missing_paths' "$__scorecard__gap_counts__missing" \
    '.dead_tests' "$__scorecard__gap_counts__dead" \
    '.orphan_tests' "$__scorecard__gap_counts__orphans" \
    '.untested_areas' "$__scorecard__gap_counts__untested" \
    '.undeclared_dirs' "$__scorecard__gap_counts__undeclared"
}

:<<'DOC'
The ready verdict for a set of gap counts: true when every gating count is
zero, including untested areas. Undeclared directories are advisory and are
not read.

args:
  $1  The gap counts
DOC
__scorecard__ready() {
  __scorecard__ready__gaps="$(( \
    $(@get "$1" '.unmapped_files') \
    + $(@get "$1" '.missing_paths') \
    + $(@get "$1" '.dead_tests') \
    + $(@get "$1" '.orphan_tests') \
    + $(@get "$1" '.untested_areas') \
  ))"

  if [ "$__scorecard__ready__gaps" -eq 0 ]; then
    @true
  else
    @false
  fi
}

:<<'DOC'
The summary block: the area count, the per-category gap counts and the ready
verdict. The verdict reads the mapping gaps -- unmapped files, missing paths,
dead entries, orphans, untested areas -- and is true when each is zero; the
undeclared-directory count is carried beside them and never gates.

args:
  $1  The area rows
  $2  The gaps block
DOC
__scorecard__summary() {
  __scorecard__summary__counts="$(__scorecard__gap_counts "$2")" || return 1
  __scorecard__summary__areas="$(@len "$1")" || return 1
  __scorecard__summary__ready="$(__scorecard__ready "$__scorecard__summary__counts")" || return 1

  __scorecard__summary_block \
    "$__scorecard__summary__areas" \
    "$__scorecard__summary__counts" \
    "$__scorecard__summary__ready"
}
