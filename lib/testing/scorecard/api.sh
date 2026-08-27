#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/testing/resolver.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/api.sh" \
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

plus per-area rows (paths, per-suite test counts, flags) and a summary whose
.ready flag is the phase-1 entry criterion: every tracked path mapped, no dead
references, no orphans.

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
__scorecard__AREA_ROWS="$SHELLOPS_DIR/lib/testing/scorecard/area_rows.jq"

: <<'DOC'
The testing jq module library, handed to jq with -L so unmapped_files.jq can
`include "testmap"` -- the shared area-coverage predicate the resolver matches
on too -- and so testmap.jq's own `include "path"` resolves, since jq reads a
module's includes off the search path rather than inheriting them from the
file that included it.
DOC
__scorecard__JQLIB="$SHELLOPS_DIR/lib/testing/jq"

# -- constructors ----------------------------------------------------------
#
# TODO(OPS-269): boolean struct values here (and the '.configured'/'.ready'/
# '.full_suite' flags below) are bare true/false literals pending @true/@false
# in the structs API. Swap them when those land.

:<<'DOC'
A full scorecard report.

args:
  $1  The per-area rows (array of rows)
  $2  The gaps block
  $3  The summary block
DOC
__scorecard__report() {
  @obj \
    '.configured' true \
    '.areas' "$1" \
    '.gaps' "$2" \
    '.summary' "$3"
}

:<<'DOC'
The report for a repo with no testing config -- nothing to score.
DOC
__scorecard__unconfigured_report() {
  @obj '.configured' false
}

:<<'DOC'
The gaps block of a report.

args:
  $1  The unmapped block ({files, top_level})
  $2  The missing-path findings (array)
  $3  The dead-test findings (array)
  $4  The orphans block ({"<suite>": [<file>, ...]})
DOC
__scorecard__gaps() {
  @obj \
    '.unmapped' "$1" \
    '.missing_paths' "$2" \
    '.dead_tests' "$3" \
    '.orphans' "$4"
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
One dead explicit-test-entry finding.

args:
  $1  The area name
  $2  The suite the entry was declared under
  $3  The entry that matches nothing on disk
DOC
__scorecard__dead_test_finding() {
  @obj \
    '.area' "$1" \
    '.suite' "$2" \
    '.entry' "$3"
}

:<<'DOC'
The summary block of a report.

args:
  $1  The area count
  $2  The unmapped-file count
  $3  The missing-path count
  $4  The dead-test count
  $5  The orphan-test count
  $6  The ready verdict (true/false)
DOC
__scorecard__summary_block() {
  @obj \
    '.areas' "$1" \
    '.unmapped_files' "$2" \
    '.missing_paths' "$3" \
    '.dead_tests' "$4" \
    '.orphan_tests' "$5" \
    '.ready' "$6"
}

# -- the report ------------------------------------------------------------

:<<'DOC'
Builds the full scorecard for $PROJ as a JSON struct (see the constructors
above for the shape). A repo with no `testing` block yields
{"configured": false}. Returns 1 when the manifest's testing.suites config
fails schema validation.

Usage: testing_scorecard
DOC
testing_scorecard() {
  __scorecard__config="$(load_areas_config)"
  if ! @defined "$__scorecard__config"; then
    __scorecard__unconfigured_report
    return 0
  fi

  __scorecard__suites_cfg="$(@get "$__scorecard__config" '.suites' "$(@obj)")"
  if ! testing_validate_suites "$__scorecard__suites_cfg"; then
    error "testing/scorecard: invalid testing.suites config (see schema errors above)."
    return 1
  fi
  __scorecard__suites="$(testing_effective_suites "$__scorecard__suites_cfg")"

  __scorecard__areas="$(compute_areas "$__scorecard__config")" || return 1
  __scorecard__attached="$(testing_attach_tests \
    "$__scorecard__areas" \
    "$__scorecard__suites"
  )"

  __scorecard__gaps_block="$(__scorecard__gaps \
    "$(__scorecard__unmapped "$__scorecard__areas" "$__scorecard__suites")" \
    "$(__scorecard__missing_paths "$__scorecard__areas")" \
    "$(__scorecard__dead_tests "$__scorecard__areas")" \
    "$(__scorecard__orphans "$__scorecard__attached" "$__scorecard__suites")"
  )"
  __scorecard__rows="$(__scorecard__area_rows "$__scorecard__attached")"

  __scorecard__with_rollout "$(__scorecard__report \
    "$__scorecard__rows" \
    "$__scorecard__gaps_block" \
    "$(__scorecard__summary \
      "$__scorecard__rows" \
      "$__scorecard__gaps_block"
    )"
  )"
}

:<<'DOC'
The report with its rollout block, when any run has been recorded; the report
unchanged when none has.

args:
  $1  The report
DOC
__scorecard__with_rollout() {
  __scorecard__with_rollout__records="$(testing_metrics_records)"
  if [ "$(@len "$__scorecard__with_rollout__records")" -eq 0 ]; then
    printf '%s\n' "$1"
    return 0
  fi

  @set "$1" '.rollout' "$(testing_metrics_rollup "$__scorecard__with_rollout__records")"
}

:<<'DOC'
Renders a scorecard struct as a human report on stdout.

args:
  $1  The scorecard (from testing_scorecard)

Usage: testing_scorecard_render "$scorecard"
DOC
testing_scorecard_render() {
  if [ "$(@get "$1" '.configured' 'false')" != "true" ]; then
    log "testing scorecard: no testing config in manifest.json -- nothing to score."
    return 0
  fi

  log "testing scorecard"
  log ""
  log "areas ($(@get "$1" '.summary.areas')):"
  @foreach __scorecard__render_area "$(@get "$1" '.areas')"
  log ""
  log "gaps:"
  __scorecard__render_unmapped "$(@get "$1" '.gaps.unmapped')"
  @foreach __scorecard__render_missing "$(@get "$1" '.gaps.missing_paths')"
  @foreach __scorecard__render_dead "$(@get "$1" '.gaps.dead_tests')"
  @foreach __scorecard__render_orphans "$(@entries "$(@get "$1" '.gaps.orphans')")"
  log ""
  __scorecard__render_rollout "$(@get "$1" '.rollout' "$(@obj)")"
  if [ "$(@get "$1" '.summary.ready' 'false')" = "true" ]; then
    log "ready: yes"
  else
    log "ready: no"
  fi
}

# -- mapping health --------------------------------------------------------

:<<'DOC'
The repo's tracked files as a struct array of $PROJ-relative paths. Delegates
to git_tracked_files (git index in a work tree, hidden-pruned find otherwise).
DOC
__scorecard__tracked_files() {
  @split "$(git_tracked_files "$PROJ")"
}

:<<'DOC'
Unmapped tracked source files for an areas object: {files: [...], top_level:
{...}}. Files under a suite root are excluded -- the orphan check owns the test
trees -- so the effective suites are passed through to read those roots from.

args:
  $1  The areas object
  $2  The effective suites
DOC
__scorecard__unmapped() {
  @jq "$__scorecard__UNMAPPED" \
    "$1" \
    -L "$__scorecard__JQLIB" \
    --argjson files "$(__scorecard__tracked_files)" \
    --argjson suites "$2"
}

:<<'DOC'
Area paths that do not exist on disk, as an array of missing-path findings.

args:
  $1  The areas object
DOC
__scorecard__missing_paths() {
  @reduce __scorecard__missing_for_area "$(@entries "$1")" "$(@arr)"
}

:<<'DOC'
@reduce callback: checks one area's paths.

args:
  $1  The accumulator (findings array)
  $2  The area entry ({key, value})
DOC
__scorecard__missing_for_area() {
  __scorecard__missing_for_area__acc="$1"
  __scorecard__missing_for_area__entry="$2"

  @reduce __scorecard__missing_path \
    "$(@get "$__scorecard__missing_for_area__entry" '.value.paths' "$(@arr)")" \
    "$__scorecard__missing_for_area__acc" \
    "$(@get "$__scorecard__missing_for_area__entry" '.key')"
}

:<<'DOC'
@reduce callback: flags one path when nothing exists at it.

args:
  $1  The accumulator (findings array)
  $2  The path (wrapped)
  $3  The area name
DOC
__scorecard__missing_path() {
  __scorecard__missing_path__path="$(@unwrap "$2")"
  if [ -e "$PROJ/$__scorecard__missing_path__path" ]; then
    echo "$1"
    return
  fi
  @push "$1" "$(__scorecard__missing_path_finding \
    "$3" \
    "$__scorecard__missing_path__path"
  )"
}

:<<'DOC'
Explicit test entries (the manifest's per-area .tests overrides) that match
nothing on disk, as an array of dead-test findings.

args:
  $1  The areas object (pre-attach, so .tests is exactly what the manifest
      declared)
DOC
__scorecard__dead_tests() {
  @reduce __scorecard__dead_for_area "$(@entries "$1")" "$(@arr)"
}

:<<'DOC'
@reduce callback: descends into one area's explicit suite-keyed tests.

args:
  $1  The accumulator (findings array)
  $2  The area entry ({key, value})
DOC
__scorecard__dead_for_area() {
  __scorecard__dead_for_area__acc="$1"
  __scorecard__dead_for_area__entry="$2"
  __scorecard__dead_for_area__tests="$(testing_normalize_tests \
    "$(@get "$__scorecard__dead_for_area__entry" '.value')"
  )"

  @reduce __scorecard__dead_for_suite \
    "$(@entries "$__scorecard__dead_for_area__tests")" \
    "$__scorecard__dead_for_area__acc" \
    "$(@get "$__scorecard__dead_for_area__entry" '.key')"
}

:<<'DOC'
@reduce callback: descends into one suite's entry list.

args:
  $1  The accumulator (findings array)
  $2  The suite entry ({key, value})
  $3  The area name
DOC
__scorecard__dead_for_suite() {
  __scorecard__dead_for_suite__acc="$1"
  __scorecard__dead_for_suite__entry="$2"
  __scorecard__dead_for_suite__area="$3"

  @reduce __scorecard__dead_entry \
    "$(@get "$__scorecard__dead_for_suite__entry" '.value' "$(@arr)")" \
    "$__scorecard__dead_for_suite__acc" \
    "$__scorecard__dead_for_suite__area" \
    "$(@get "$__scorecard__dead_for_suite__entry" '.key')"
}

:<<'DOC'
@reduce callback: flags one explicit entry that matches nothing on disk.

args:
  $1  The accumulator (findings array)
  $2  The entry (wrapped)
  $3  The area name
  $4  The suite name
DOC
__scorecard__dead_entry() {
  __scorecard__dead_entry__path="$(@unwrap "$2")"
  if __scorecard__entry_matches "$__scorecard__dead_entry__path"; then
    echo "$1"
    return
  fi
  @push "$1" "$(__scorecard__dead_test_finding \
    "$3" \
    "$4" \
    "$__scorecard__dead_entry__path"
  )"
}

:<<'DOC'
The on-disk files a test entry names, one $PROJ-relative path per line. The
entry may be a literal path (matched quoted, so paths with spaces work) or a
glob (only word-split-then-expanded when it actually contains a glob
metacharacter, and with globbing forced on). No match yields no output.

args:
  $1  The entry
DOC
__scorecard__entry_files() {
  if [ -e "$PROJ/$1" ]; then
    printf '%s\n' "$1"
    return 0
  fi
  case "$1" in
    *[*?[]*) ;;       # contains a glob metacharacter -- try expansion
    *) return 0 ;;    # plain path that does not exist -- no match
  esac
  (
    cd "$PROJ" 2>/dev/null || exit 0
    set +f
    # shellcheck disable=SC2086
    for __scorecard__entry_files__f in $1; do
      [ -e "$__scorecard__entry_files__f" ] && printf '%s\n' "$__scorecard__entry_files__f"
    done
  )
  # This is a producer, not a predicate: a glob that matched nothing is a clean
  # empty result, not a failure (the trailing [ -e ] above would otherwise leak
  # rc=1 and trip a `set -e` caller).
  return 0
}

:<<'DOC'
True when an explicit test entry names something on disk under $PROJ.

args:
  $1  The entry
DOC
__scorecard__entry_matches() {
  [ -n "$(__scorecard__entry_files "$1")" ]
}

:<<'DOC'
Resolves a struct array of explicit test entries to the sorted, unique set of
$PROJ-relative files they name on disk: a glob entry expands to its matches, a
literal to itself, an entry that matches nothing contributes nothing.

args:
  $1  The entries (struct array)
DOC
__scorecard__resolve_entries() {
  @unique "$(@reduce __scorecard__resolve_entry "$1" "$(@arr)")"
}

:<<'DOC'
@reduce callback: appends one entry's on-disk matches.

args:
  $1  The accumulator (files array)
  $2  The entry (wrapped)
DOC
__scorecard__resolve_entry() {
  __scorecard__resolve_entry__files="$(__scorecard__entry_files "$(@unwrap "$2")")"
  if [ -z "$__scorecard__resolve_entry__files" ]; then
    echo "$1"
    return
  fi
  @concat "$1" "$(@split "$__scorecard__resolve_entry__files")"
}

:<<'DOC'
Orphan tests per suite: files under the suite root matching the suite globs
that no area's attached tests include, as {"<suite>": [<file>, ...]}. Suites
with no root (an unregistered or layout-less runner) and suites with no
orphans are absent.

args:
  $1  The attached areas (every .tests filled in)
  $2  The effective suites
DOC
__scorecard__orphans() {
  @reduce __scorecard__orphans_for_suite "$(@entries "$2")" "$(@obj)" "$1"
}

:<<'DOC'
@reduce callback: diffs one suite's file universe against the areas' union.

args:
  $1  The accumulator (orphans object)
  $2  The suite entry ({key, value})
  $3  The attached areas
DOC
__scorecard__orphans_for_suite() {
  __scorecard__orphans_for_suite__key="$(@get "$2" '.key')"
  __scorecard__orphans_for_suite__def="$(@get "$2" '.value')"
  __scorecard__orphans_for_suite__root="$(@get \
    "$__scorecard__orphans_for_suite__def" \
    '.root' \
    ''
  )"
  if [ -z "$__scorecard__orphans_for_suite__root" ]; then
    echo "$1"
    return
  fi

  __scorecard__orphans_for_suite__universe="$(testing_glob_files \
    "$(@arr "$__scorecard__orphans_for_suite__root")" \
    "$(testing_suite_patterns "$__scorecard__orphans_for_suite__def" '.glob')" \
    "$(testing_suite_patterns "$__scorecard__orphans_for_suite__def" '.exclude')"
  )"
  # The attached entries may be globs or literals; resolve them to the actual
  # files on disk before the diff, so a glob entry covers the files it matches
  # instead of every match reading as an orphan.
  __scorecard__orphans_for_suite__attached="$(__scorecard__resolve_entries \
    "$(@reduce \
      __scorecard__suite_tests \
      "$(@values "$3")" \
      "$(@arr)" \
      "$__scorecard__orphans_for_suite__key"
    )"
  )"
  __scorecard__orphans_for_suite__orphans="$(@difference \
    "$__scorecard__orphans_for_suite__universe" \
    "$__scorecard__orphans_for_suite__attached"
  )"

  if [ "$__scorecard__orphans_for_suite__orphans" = "$(@arr)" ]; then
    echo "$1"
    return
  fi
  @set "$1" ".\"$__scorecard__orphans_for_suite__key\"" \
    "$__scorecard__orphans_for_suite__orphans"
}

:<<'DOC'
@reduce callback: unions one area's attached tests for a suite.

args:
  $1  The accumulator (files array)
  $2  The area value
  $3  The suite name
DOC
__scorecard__suite_tests() {
  __scorecard__suite_tests__acc="$1"
  __scorecard__suite_tests__area="$2"
  __scorecard__suite_tests__suite="$3"

  @concat "$__scorecard__suite_tests__acc" \
    "$(@get "$__scorecard__suite_tests__area" ".tests.\"$__scorecard__suite_tests__suite\"" "$(@arr)")"
}

# -- rows and summary ------------------------------------------------------

:<<'DOC'
Per-area summary rows from the attached areas, as an array of rows.

args:
  $1  The attached areas
DOC
__scorecard__area_rows() {
  @jq "$__scorecard__AREA_ROWS" "$1"
}

:<<'DOC'
@reduce callback: adds one array's length to a running count.

args:
  $1  The accumulator (running total)
  $2  The array
DOC
__scorecard__add_len() {
  __scorecard__add_len__total="$1"
  __scorecard__add_len__len="$(@len "$2")"
  echo "$(( __scorecard__add_len__total + __scorecard__add_len__len ))"
}

:<<'DOC'
The summary block: per-category gap counts and the ready verdict (every gap
count zero).

args:
  $1  The area rows
  $2  The gaps block
DOC
__scorecard__summary() {
  __scorecard__summary__unmapped="$(@len "$(@get "$2" '.unmapped.files' "$(@arr)")")"
  __scorecard__summary__missing="$(@len "$(@get "$2" '.missing_paths' "$(@arr)")")"
  __scorecard__summary__dead="$(@len "$(@get "$2" '.dead_tests' "$(@arr)")")"
  __scorecard__summary__orphans="$(@reduce \
    __scorecard__add_len \
    "$(@values "$(@get "$2" '.orphans' "$(@obj)")")" \
    0
  )"

  __scorecard__summary__gaps="$(( \
    __scorecard__summary__unmapped \
    + __scorecard__summary__missing \
    + __scorecard__summary__dead \
    + __scorecard__summary__orphans \
  ))"
  __scorecard__summary__ready=false
  [ "$__scorecard__summary__gaps" -eq 0 ] && __scorecard__summary__ready=true

  __scorecard__summary_block \
    "$(@len "$1")" \
    "$__scorecard__summary__unmapped" \
    "$__scorecard__summary__missing" \
    "$__scorecard__summary__dead" \
    "$__scorecard__summary__orphans" \
    "$__scorecard__summary__ready"
}

# -- rendering -------------------------------------------------------------

:<<'DOC'
An object rendered as space-separated "key=value" pairs, for the count
rollups in the area and unmapped lines.

args:
  $1  The object ({"<key>": <count>, ...})
DOC
__scorecard__render_pairs() {
  __scorecard__render_pairs__pairs="$(@map \
    __scorecard__render_pair \
    "$(@entries "$1")"
  )"
  @join "$__scorecard__render_pairs__pairs" ' '
}

:<<'DOC'
@map callback: one entry as "key=value".

args:
  $1  The entry ({key, value})
DOC
__scorecard__render_pair() {
  printf '%s=%s' "$(@get "$1" '.key')" "$(@get "$1" '.value')"
}

:<<'DOC'
@foreach callback: one area row as a line.

args:
  $1  The row
DOC
__scorecard__render_area() {
  __scorecard__render_area__name="$(@get "$1" '.name')"
  __scorecard__render_area__counts="$(__scorecard__render_pairs \
    "$(@get "$1" '.tests' "$(@obj)")"
  )"
  __scorecard__render_area__flags=""
  if [ "$(@get "$1" '.full_suite' 'false')" = "true" ]; then
    __scorecard__render_area__flags=" [full_suite]"
  fi
  # inert == no tests; derived from total rather than stored on the row.
  if [ "$(@get "$1" '.total')" -eq 0 ]; then
    __scorecard__render_area__flags="$__scorecard__render_area__flags [inert]"
  fi

  __scorecard__render_area__line="  $__scorecard__render_area__name"
  __scorecard__render_area__line="$__scorecard__render_area__line  tests: ${__scorecard__render_area__counts:-none}"
  __scorecard__render_area__line="$__scorecard__render_area__line$__scorecard__render_area__flags"
  log "$__scorecard__render_area__line"
}

:<<'DOC'
One line summarizing the unmapped files by top-level segment.

args:
  $1  The unmapped block ({files, top_level})
DOC
__scorecard__render_unmapped() {
  __scorecard__render_unmapped__count="$(@len "$(@get "$1" '.files' "$(@arr)")")"
  if [ "$__scorecard__render_unmapped__count" -eq 0 ]; then
    return 0
  fi
  __scorecard__render_unmapped__tops="$(__scorecard__render_pairs \
    "$(@get "$1" '.top_level' "$(@obj)")"
  )"
  log "  unmapped files ($__scorecard__render_unmapped__count): $__scorecard__render_unmapped__tops"
}

:<<'DOC'
The rollout block as the lines the report shows.

args:
  $1  The rollout block ({} when absent)

Example:
  rollout: no runs recorded yet

  rollout (2 runs: 1 selected, 1 full suite):
    selection ratio: 10.0%
    time saved: 1m
DOC
__scorecard__render_rollout() {
  if [ "$(@len "$1")" -eq 0 ]; then
    log "rollout: no runs recorded yet"
    log ""
    return 0
  fi

  log "rollout ($(@get "$1" '.runs') runs: $(@get "$1" '.selected_runs') selected, $(@get "$1" '.full_suite_runs') full suite):"
  log "  selection ratio: $(testing_metrics_ratio_display \
    "$(@get "$1" '.selected_tests')" \
    "$(@get "$1" '.selectable_tests')"
  )"
  log "  time saved: $(testing_metrics_minutes_display "$(@get "$1" '.seconds_saved')")"
  log ""
}

:<<'DOC'
@foreach callback: one missing-path finding as a line.

args:
  $1  The finding ({area, path})
DOC
__scorecard__render_missing() {
  log "  missing area path: $(@get "$1" '.area'): $(@get "$1" '.path')"
}

:<<'DOC'
@foreach callback: one dead explicit test entry as a line.

args:
  $1  The finding ({area, suite, entry})
DOC
__scorecard__render_dead() {
  log "  dead test entry: $(@get "$1" '.area')/$(@get "$1" '.suite'): $(@get "$1" '.entry')"
}

:<<'DOC'
@foreach callback: one suite's orphan tests as a line.

args:
  $1  The orphan entry ({key, value})
DOC
__scorecard__render_orphans() {
  __scorecard__render_orphans__suite="$(@get "$1" '.key')"
  __scorecard__render_orphans__files="$(@get "$1" '.value')"
  __scorecard__render_orphans__count="$(@len "$__scorecard__render_orphans__files")"
  __scorecard__render_orphans__list="$(@join "$__scorecard__render_orphans__files" ' ')"
  log "  orphan tests ($__scorecard__render_orphans__suite, $__scorecard__render_orphans__count): $__scorecard__render_orphans__list"
}
