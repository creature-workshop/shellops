# lib/testing/scorecard/api.sh (module)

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
reach_gaps are advisory too, and present only once a traced full run has
left a map (lib/testing/trace).

Mapping health answers "is selection safe to switch on?". The rollout block
answers "was it worth switching on?", summed from the per-run metrics records
(lib/testing/metrics/api.sh). No records, no block: leaving it out entirely
keeps "never measured" from reading as "measured zero".

Consumers (testing__scorecard__scorecard is the struct, testing__scorecard__render the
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

## Public functions

### `testing__scorecard__scorecard`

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

Usage: testing__scorecard__scorecard
       testing__scorecard__scorecard "$(@obj '.clean_streak_goal' 10)"

| Argument | Meaning |
| --- | --- |
| `$1` | Options ({clean_streak_goal}), each optional; absent, the report is judged against the module's defaults |

### `testing__scorecard__is_well_formed`

Prints true when a report carries what a gate reads: an unconfigured report, or
a configured one whose areas, gaps and summary each hold their own type.

args:
  $1  The scorecard report

Usage: [ "$(testing__scorecard__is_well_formed "$report")" = true ] || exit 1

| Argument | Meaning |
| --- | --- |
| `$1` | The scorecard report |

### `testing__scorecard__render`

Renders a scorecard struct as a human report on stdout. The report text is
one jq pass (render.jq); only the rollout's display figures are rendered
here first, through the same metrics display helpers every other consumer
shows them through.

args:
  $1  The scorecard (from testing__scorecard__scorecard)

Usage: testing__scorecard__render "$scorecard"

| Argument | Meaning |
| --- | --- |
| `$1` | The scorecard (from testing__scorecard__scorecard) |

## Private functions

- `__testing__scorecard__report`
- `__testing__scorecard__unconfigured_report`
- `__testing__scorecard__gaps`
- `__testing__scorecard__missing_path_finding`
- `__testing__scorecard__summary_block`
- `__testing__scorecard__with_trace_gaps`
- `__testing__scorecard__gap_checks`
- `__testing__scorecard__untested_areas`
- `__testing__scorecard__undeclared_dirs`
- `__testing__scorecard__blocks_typed`
- `__testing__scorecard__with_rollout`
- `__testing__scorecard__tracked_files`
- `__testing__scorecard__unmapped`
- `__testing__scorecard__missing_paths`
- `__testing__scorecard__dead_tests`
- `__testing__scorecard__orphans`
- `__testing__scorecard__area_rows`
- `__testing__scorecard__add_len`
- `__testing__scorecard__gap_count`
- `__testing__scorecard__orphan_count`
- `__testing__scorecard__gap_counts`
- `__testing__scorecard__ready`
- `__testing__scorecard__summary`

## Constants and variables

### `__testing__scorecard__CLEAN_STREAK_GOAL` (private constant)

The gate into phase 2 (planning/docs/test-selection.md, Rollout phases): how
many narrowed and inert runs in a row without missed failures since the last
would-be escape the phase-1 shadow must show before selection gates merge
requests. The count a report is judged against when its entrypoint names
none.

### `__testing__scorecard__TAB` (private constant)

The field separator area_paths.jq emits, for the missing-path read loop.

### `__testing__scorecard__JQLIB` (private constant)

The testing jq module library, handed to jq with -L so each gap filter can
`include "testing"` -- the area-coverage and glob rules the resolver selects by
too.

