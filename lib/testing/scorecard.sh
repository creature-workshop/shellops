#!/bin/sh

:<<'DOC'
Scorecard -- the readiness report behind `ops test scorecard`.

One report covering the testing state of a repo, computed read-only from the
manifest and tree. Mapping health answers "would selection silently miss
anything?":

  unmapped       tracked files no area covers
  missing_paths  area paths that no longer exist on disk
  dead_tests     explicit test entries matching nothing on disk
  orphans        test files under a suite root that no area would ever select

Per-area rows summarize each area's footprint (paths, per-suite test counts,
flags). The rollout plan (planning/docs/test-selection.md) reads the JSON form;
.summary.ready is the phase-1 entry criterion: every tracked path mapped, no
dead references, no orphans.
DOC

import \
  "$SHELLOPS_DIR/lib/testing/resolver.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/areas/api.sh"

__testing_scorecard__UNMAPPED="$SHELLOPS_DIR/lib/testing/unmapped_files.jq"

:<<'DOC'
Builds the full scorecard for $PROJ as a JSON struct:

  { "configured": bool,
    "areas": [{name, paths, tests, total, full_suite, inert}, ...],
    "gaps": {unmapped: {files, top_level}, missing_paths, dead_tests, orphans},
    "summary": {areas, unmapped_files, missing_paths, dead_tests,
                orphan_tests, ready} }

A repo with no `areas` block yields {"configured": false} -- nothing to score.
Returns 1 when the manifest's areas.suites config fails schema validation.

Usage: testing_scorecard
DOC
testing_scorecard() {
  __testing_scorecard__config="$(load_areas_config)"
  if ! @defined "$__testing_scorecard__config"; then
    @obj '.configured' false
    return 0
  fi

  __testing_scorecard__suites_cfg="$(@get "$__testing_scorecard__config" '.suites' "$(@obj)")"
  if ! testing_validate_suites "$__testing_scorecard__suites_cfg"; then
    error "testing/scorecard: invalid areas.suites config (see schema errors above)."
    return 1
  fi
  __testing_scorecard__suites="$(__testing_scorecard__effective_suites "$__testing_scorecard__suites_cfg")"

  __testing_scorecard__areas="$(compute_areas "$__testing_scorecard__config")" || return 1
  __testing_scorecard__attached="$(testing_attach_tests \
    "$__testing_scorecard__areas" "$__testing_scorecard__suites")"

  __testing_scorecard__gaps="$(@obj \
    '.unmapped' "$(__testing_scorecard__unmapped "$__testing_scorecard__areas")" \
    '.missing_paths' "$(__testing_scorecard__missing_paths "$__testing_scorecard__areas")" \
    '.dead_tests' "$(__testing_scorecard__dead_tests "$__testing_scorecard__areas")" \
    '.orphans' "$(__testing_scorecard__orphans \
      "$__testing_scorecard__attached" "$__testing_scorecard__suites")")"
  __testing_scorecard__rows="$(__testing_scorecard__area_rows "$__testing_scorecard__attached")"

  @obj \
    '.configured' true \
    '.areas' "$__testing_scorecard__rows" \
    '.gaps' "$__testing_scorecard__gaps" \
    '.summary' "$(__testing_scorecard__summary \
      "$__testing_scorecard__rows" "$__testing_scorecard__gaps")"
}

:<<'DOC'
Renders a scorecard struct as a human report on stdout.

  $1 scorecard (from testing_scorecard)

Usage: testing_scorecard_render "$scorecard"
DOC
testing_scorecard_render() {
  if [ "$(@get "$1" '.configured' 'false')" != "true" ]; then
    log "testing scorecard: no areas config in manifest.json -- nothing to score."
    return 0
  fi

  log "testing scorecard"
  log ""
  log "areas ($(@get "$1" '.summary.areas')):"
  @foreach __testing_scorecard__render_area "$(@get "$1" '.areas')"
  log ""
  log "gaps:"
  __testing_scorecard__render_unmapped "$(@get "$1" '.gaps.unmapped')"
  @foreach __testing_scorecard__render_missing "$(@get "$1" '.gaps.missing_paths')"
  @foreach __testing_scorecard__render_dead "$(@get "$1" '.gaps.dead_tests')"
  @foreach __testing_scorecard__render_orphans "$(@entries "$(@get "$1" '.gaps.orphans')")"
  log ""
  if [ "$(@get "$1" '.summary.ready' 'false')" = "true" ]; then
    log "ready: yes"
  else
    log "ready: no"
  fi
}

# -- effective suites ------------------------------------------------------

:<<'DOC'
Expands a manifest `suites` object into effective suite configs: each suite is
its runner's defaults overlaid with the manifest's overrides, the runner
defaulting to the suite key. Local sibling of the dispatch-side expansion; a
shared home is a candidate once the dispatch refinements settle.

  $1 suites  {"<suite>": {"runner": <id>, <overrides>}, ...}
DOC
__testing_scorecard__effective_suites() {
  @reduce __testing_scorecard__merge_suite "$(@entries "$1")" "$(@obj)"
}

:<<'DOC'
@reduce callback: writes one suite's effective config into the accumulator.

  $1 acc (object)   $2 suite entry ({key, value})
DOC
__testing_scorecard__merge_suite() {
  __testing_scorecard__merge_suite__key="$(@get "$2" '.key')"
  __testing_scorecard__merge_suite__cfg="$(@get "$2" '.value')"
  __testing_scorecard__merge_suite__runner="$(@get \
    "$__testing_scorecard__merge_suite__cfg" '.runner' "$__testing_scorecard__merge_suite__key")"
  __testing_scorecard__merge_suite__effective="$(@merge \
    "$(testing_suite_defaults "$__testing_scorecard__merge_suite__runner")" \
    "$__testing_scorecard__merge_suite__cfg")"
  __testing_scorecard__merge_suite__effective="$(@set \
    "$__testing_scorecard__merge_suite__effective" '.runner' "$__testing_scorecard__merge_suite__runner")"
  @set "$1" ".\"$__testing_scorecard__merge_suite__key\"" "$__testing_scorecard__merge_suite__effective"
}

# -- mapping health --------------------------------------------------------

:<<'DOC'
The repo's tracked files as a struct array of $PROJ-relative paths: git's index
when $PROJ is a work tree, otherwise a hidden-path-pruned find (fixture trees).
DOC
__testing_scorecard__tracked_files() {
  if git -C "$PROJ" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    __testing_scorecard__tracked_files__list="$(git -C "$PROJ" ls-files)"
  else
    __testing_scorecard__tracked_files__list="$(cd "$PROJ" && \
      find . -type f ! -path '*/.*' | sed 's|^\./||')"
  fi
  @split "$__testing_scorecard__tracked_files__list"
}

:<<'DOC'
Unmapped tracked files for an areas object: {files: [...], top_level: {...}}.

  $1 areas
DOC
__testing_scorecard__unmapped() {
  @jq "$__testing_scorecard__UNMAPPED" "$1" \
    --argjson files "$(__testing_scorecard__tracked_files)"
}

:<<'DOC'
Area paths that do not exist on disk, as [{area, path}, ...].

  $1 areas
DOC
__testing_scorecard__missing_paths() {
  @reduce __testing_scorecard__missing_for_area "$(@entries "$1")" "$(@arr)"
}

:<<'DOC'
@reduce callback: checks one area's paths.

  $1 acc   $2 area entry ({key, value})
DOC
__testing_scorecard__missing_for_area() {
  @reduce __testing_scorecard__missing_path \
    "$(@get "$2" '.value.paths' "$(@arr)")" "$1" "$(@get "$2" '.key')"
}

:<<'DOC'
@reduce callback: flags one path when nothing exists at it.

  $1 acc   $2 path (wrapped)   $3 area
DOC
__testing_scorecard__missing_path() {
  __testing_scorecard__missing_path__path="$(@unwrap "$2")"
  if [ -e "$PROJ/$__testing_scorecard__missing_path__path" ]; then
    echo "$1"
    return
  fi
  @push "$1" "$(@obj '.area' "$3" '.path' "$__testing_scorecard__missing_path__path")"
}

:<<'DOC'
Explicit test entries (the manifest's per-area .tests overrides) that match
nothing on disk, as [{area, suite, entry}, ...]. Only the suite-keyed object
form is inspected, mirroring the resolver's normalization; the legacy "[]"
form contributes nothing.

  $1 areas (pre-attach, so .tests is exactly what the manifest declared)
DOC
__testing_scorecard__dead_tests() {
  @reduce __testing_scorecard__dead_for_area "$(@entries "$1")" "$(@arr)"
}

:<<'DOC'
@reduce callback: descends into one area's explicit suite-keyed tests.

  $1 acc   $2 area entry ({key, value})
DOC
__testing_scorecard__dead_for_area() {
  __testing_scorecard__dead_for_area__tests="$(@get "$2" '.value.tests' "$(@obj)")"
  if [ "$(@typeof "$__testing_scorecard__dead_for_area__tests")" != "object" ]; then
    echo "$1"
    return
  fi
  @reduce __testing_scorecard__dead_for_suite \
    "$(@entries "$__testing_scorecard__dead_for_area__tests")" "$1" "$(@get "$2" '.key')"
}

:<<'DOC'
@reduce callback: descends into one suite's entry list.

  $1 acc   $2 suite entry ({key, value})   $3 area
DOC
__testing_scorecard__dead_for_suite() {
  @reduce __testing_scorecard__dead_entry \
    "$(@get "$2" '.value' "$(@arr)")" "$1" "$3" "$(@get "$2" '.key')"
}

:<<'DOC'
@reduce callback: flags one explicit entry that matches nothing on disk.

  $1 acc   $2 entry (wrapped)   $3 area   $4 suite
DOC
__testing_scorecard__dead_entry() {
  __testing_scorecard__dead_entry__path="$(@unwrap "$2")"
  if __testing_scorecard__entry_matches "$__testing_scorecard__dead_entry__path"; then
    echo "$1"
    return
  fi
  @push "$1" "$(@obj \
    '.area' "$3" '.suite' "$4" '.entry' "$__testing_scorecard__dead_entry__path")"
}

:<<'DOC'
True when an explicit test entry names something on disk under $PROJ. The
entry may be a literal path or a glob; the unquoted expansion in the subshell
is the glob check -- an unmatched pattern stays literal and fails -e.

  $1 entry
DOC
__testing_scorecard__entry_matches() {
  (
    cd "$PROJ" 2>/dev/null || exit 1
    # shellcheck disable=SC2086
    set -- $1
    [ -e "$1" ]
  )
}

:<<'DOC'
Orphan tests per suite: files under the suite root matching the suite globs
that no area's attached tests include, as {"<suite>": [<file>, ...]}. Suites
with no root (an unregistered or layout-less runner) and suites with no
orphans are absent.

  $1 attached areas (every .tests filled in)   $2 effective suites
DOC
__testing_scorecard__orphans() {
  @reduce __testing_scorecard__orphans_for_suite "$(@entries "$2")" "$(@obj)" "$1"
}

:<<'DOC'
@reduce callback: diffs one suite's file universe against the areas' union.

  $1 acc   $2 suite entry ({key, value})   $3 attached areas
DOC
__testing_scorecard__orphans_for_suite() {
  __testing_scorecard__orphans_for_suite__key="$(@get "$2" '.key')"
  __testing_scorecard__orphans_for_suite__def="$(@get "$2" '.value')"
  __testing_scorecard__orphans_for_suite__root="$(@get \
    "$__testing_scorecard__orphans_for_suite__def" '.root' '')"
  if [ -z "$__testing_scorecard__orphans_for_suite__root" ]; then
    echo "$1"
    return
  fi

  __testing_scorecard__orphans_for_suite__universe="$(testing_glob_files \
    "$(@arr "$__testing_scorecard__orphans_for_suite__root")" \
    "$(__testing_scorecard__patterns "$__testing_scorecard__orphans_for_suite__def" '.glob')" \
    "$(__testing_scorecard__patterns "$__testing_scorecard__orphans_for_suite__def" '.exclude')")"
  __testing_scorecard__orphans_for_suite__attached="$(@reduce \
    __testing_scorecard__suite_tests "$(@values "$3")" "$(@arr)" \
    "$__testing_scorecard__orphans_for_suite__key")"
  __testing_scorecard__orphans_for_suite__orphans="$(@difference \
    "$__testing_scorecard__orphans_for_suite__universe" \
    "$__testing_scorecard__orphans_for_suite__attached")"

  if [ "$__testing_scorecard__orphans_for_suite__orphans" = "$(@arr)" ]; then
    echo "$1"
    return
  fi
  @set "$1" ".\"$__testing_scorecard__orphans_for_suite__key\"" \
    "$__testing_scorecard__orphans_for_suite__orphans"
}

:<<'DOC'
@reduce callback: unions one area's attached tests for a suite.

  $1 acc   $2 area value   $3 suite
DOC
__testing_scorecard__suite_tests() {
  @concat "$1" "$(@get "$2" ".tests.\"$3\"" "$(@arr)")"
}

:<<'DOC'
Normalizes a suite-config pattern field (glob/exclude) to a struct array, like
the resolver does: string becomes a single-element array, an array passes
through, anything absent becomes [].

  $1 suite_def   $2 path (e.g. '.glob')
DOC
__testing_scorecard__patterns() {
  @get "$1" "$2 | if type == \"array\" then . elif type == \"string\" then [.] else [] end" "$(@arr)"
}

# -- rows and summary ------------------------------------------------------

:<<'DOC'
Per-area summary rows from the attached areas, as
[{name, paths, tests: {<suite>: <count>}, total, full_suite, inert}, ...].

  $1 attached areas
DOC
__testing_scorecard__area_rows() {
  @reduce __testing_scorecard__area_row "$(@entries "$1")" "$(@arr)"
}

:<<'DOC'
@reduce callback: appends one area's row.

  $1 acc   $2 area entry ({key, value})
DOC
__testing_scorecard__area_row() {
  __testing_scorecard__area_row__value="$(@get "$2" '.value')"
  __testing_scorecard__area_row__total="$(@get \
    "$__testing_scorecard__area_row__value" \
    '[.tests // {} | .[] | length] | add // 0' '0')"
  __testing_scorecard__area_row__inert=false
  [ "$__testing_scorecard__area_row__total" -eq 0 ] && __testing_scorecard__area_row__inert=true

  @push "$1" "$(@obj \
    '.name' "$(@get "$2" '.key')" \
    '.paths' "$(@get "$__testing_scorecard__area_row__value" '.paths' "$(@arr)")" \
    '.tests' "$(@get "$__testing_scorecard__area_row__value" '.tests // {} | map_values(length)' "$(@obj)")" \
    '.total' "$__testing_scorecard__area_row__total" \
    '.full_suite' "$(@get "$__testing_scorecard__area_row__value" '.full_suite' 'false')" \
    '.inert' "$__testing_scorecard__area_row__inert")"
}

:<<'DOC'
The summary block: per-category gap counts and the ready verdict (every gap
count zero).

  $1 area rows   $2 gaps
DOC
__testing_scorecard__summary() {
  __testing_scorecard__summary__unmapped="$(@len "$(@get "$2" '.unmapped.files' "$(@arr)")")"
  __testing_scorecard__summary__missing="$(@len "$(@get "$2" '.missing_paths' "$(@arr)")")"
  __testing_scorecard__summary__dead="$(@len "$(@get "$2" '.dead_tests' "$(@arr)")")"
  __testing_scorecard__summary__orphans="$(@get "$2" \
    '[.orphans // {} | .[] | length] | add // 0' '0')"

  __testing_scorecard__summary__ready=false
  if [ "$(( __testing_scorecard__summary__unmapped \
    + __testing_scorecard__summary__missing \
    + __testing_scorecard__summary__dead \
    + __testing_scorecard__summary__orphans ))" -eq 0 ]; then
    __testing_scorecard__summary__ready=true
  fi

  @obj \
    '.areas' "$(@len "$1")" \
    '.unmapped_files' "$__testing_scorecard__summary__unmapped" \
    '.missing_paths' "$__testing_scorecard__summary__missing" \
    '.dead_tests' "$__testing_scorecard__summary__dead" \
    '.orphan_tests' "$__testing_scorecard__summary__orphans" \
    '.ready' "$__testing_scorecard__summary__ready"
}

# -- rendering -------------------------------------------------------------

:<<'DOC'
@foreach callback: one area row as a line.

  $1 row
DOC
__testing_scorecard__render_area() {
  __testing_scorecard__render_area__counts="$(@get "$1" \
    '.tests | to_entries | map("\(.key)=\(.value)") | join(" ")' '')"
  __testing_scorecard__render_area__flags=""
  [ "$(@get "$1" '.full_suite' 'false')" = "true" ] && \
    __testing_scorecard__render_area__flags=" [full_suite]"
  [ "$(@get "$1" '.inert' 'false')" = "true" ] && \
    __testing_scorecard__render_area__flags="$__testing_scorecard__render_area__flags [inert]"
  log "  $(@get "$1" '.name')  tests: ${__testing_scorecard__render_area__counts:-none}$__testing_scorecard__render_area__flags"
}

:<<'DOC'
One line summarizing the unmapped files by top-level segment.

  $1 unmapped ({files, top_level})
DOC
__testing_scorecard__render_unmapped() {
  __testing_scorecard__render_unmapped__count="$(@len "$(@get "$1" '.files' "$(@arr)")")"
  if [ "$__testing_scorecard__render_unmapped__count" -eq 0 ]; then
    return 0
  fi
  __testing_scorecard__render_unmapped__tops="$(@get "$1" \
    '.top_level | to_entries | map("\(.key)=\(.value)") | join(" ")' '')"
  log "  unmapped files ($__testing_scorecard__render_unmapped__count): $__testing_scorecard__render_unmapped__tops"
}

:<<'DOC'
@foreach callback: one missing-path finding as a line.

  $1 {area, path}
DOC
__testing_scorecard__render_missing() {
  log "  missing area path: $(@get "$1" '.area'): $(@get "$1" '.path')"
}

:<<'DOC'
@foreach callback: one dead explicit test entry as a line.

  $1 {area, suite, entry}
DOC
__testing_scorecard__render_dead() {
  log "  dead test entry: $(@get "$1" '.area')/$(@get "$1" '.suite'): $(@get "$1" '.entry')"
}

:<<'DOC'
@foreach callback: one suite's orphan tests as a line.

  $1 orphan entry ({key, value})
DOC
__testing_scorecard__render_orphans() {
  log "  orphan tests ($(@get "$1" '.key'), $(@len "$(@get "$1" '.value')")): $(@get "$1" '.value | join(" ")')"
}
