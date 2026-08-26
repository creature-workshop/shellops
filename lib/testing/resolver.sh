#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/path/api.sh"

:<<'DOC'
Pure, framework-agnostic core of Test Impact Analysis (TIA).

This layer knows about files, paths, and areas -- never a test framework. It
answers three questions:

  - Which areas does a set of changed files touch?
  - Which test files run for a set of areas, grouped by suite?
  - How are an area's per-suite test files derived from the filesystem?

A "suite" is the framework-shaped bucket a test belongs to (e.g. "bats", "go").
Its "runner" field is opaque here -- only the adapter layer interprets it.
Discovery draws on the git index for $PROJ, so a test is a file the repo tracks;
the matching itself lives in co-located .jq filters run through @jq.
DOC

# This module's directory, resolved under $SHELLOPS_DIR rather than a captured
# BASH_SOURCE dir (POSIX sh has none), so a relocated tree resolves the same way.
__testing_resolver__DIR="$SHELLOPS_DIR/lib/testing"

:<<'DOC'
The path of a co-located jq filter, by name.

  $1  the filter's basename, without the .jq extension

Usage: @jq "$(__testing_resolver__filter areas_for_paths)" "$areas"
DOC
__testing_resolver__filter() {
  printf '%s\n' "$__testing_resolver__DIR/$1.jq"
}

: <<'DOC'
The ceiling on a struct handed to jq as a --argjson value. Linux caps a single
argv entry at MAX_ARG_STRLEN, which include/uapi/linux/binfmts.h defines as
PAGE_SIZE * 32 and which counts the terminating NUL, so the largest value that
execs is one byte under that. A payload that could grow with the size of the
repo is checked against it first and reported, rather than left to a failure
the caller cannot see.

Reproducing that arithmetic beats writing 131071: a 16 KiB-page kernel raises
the real cap to 524287, and the hardcoded figure would reject payloads that
exec fine. MAX_ARG_STRLEN itself has no getconf name or /proc entry, and
ARG_MAX is the different, much larger total-argv-plus-environ budget.

Fallback: a getconf that fails or answers with anything but a positive integer
yields the 4 KiB-page figure.
DOC
__testing_resolver__max_argv_bytes() {
  __testing_resolver__max_argv_bytes__page="$(getconf PAGE_SIZE 2>/dev/null)"
  case "$__testing_resolver__max_argv_bytes__page" in
    '' | *[!0-9]*) __testing_resolver__max_argv_bytes__page=4096 ;;
    0) __testing_resolver__max_argv_bytes__page=4096 ;;
  esac
  printf '%s\n' "$(( __testing_resolver__max_argv_bytes__page * 32 - 1 ))"
}
__testing_resolver__MAX_ARGV_BYTES="$(__testing_resolver__max_argv_bytes)"

: <<'DOC'
The testing jq module library, handed to jq with -L so a co-located filter can
`include "testmap"` -- the shared area-coverage predicate the resolver and the
scorecard both match on. Those modules `include "path"` in turn, so lib/path's
dir goes on the search path alongside: jq resolves each file's own includes
against -L rather than inheriting them from the file that included it.
DOC
__testing_resolver__JQLIB="$__testing_resolver__DIR/jq"

# The key the ad-hoc derivation (testing_derive_for_files) files its synthetic
# area under. "new" is the reserved area name, never a real area, so it cannot
# collide with a manifest area.
__testing_resolver__ADHOC_AREA="new"

:<<'DOC'
Returns 0 when a struct fits in a jq argv value, and 1 with an error naming it
when it does not. Test selection is a safety system: an oversized payload that
merely killed the jq exec would drop a whole discovery strategy while the run
still reported a complete map, so the size is checked before the exec rather
than after.

The count is bytes, which is the unit the kernel enforces the limit in. A path
outside ASCII costs more bytes than it does characters, so the two counts are
the same number only for a repo that has none.

  label  what the payload is, for the error
  struct the payload

Usage: __testing_resolver__fits_argv "changed files" "$files" || return 1
DOC
__testing_resolver__fits_argv() {
  __testing_resolver__fits_argv__bytes=$(( $(printf '%s' "$2" | wc -c) ))
  if [ "$__testing_resolver__fits_argv__bytes" -le "$__testing_resolver__MAX_ARGV_BYTES" ]; then
    return 0
  fi
  error "testing/resolver: $1 is $__testing_resolver__fits_argv__bytes bytes, over the ${__testing_resolver__MAX_ARGV_BYTES}-byte limit for a jq argument."
  return 1
}

:<<'DOC'
The files discovery may draw on: everything the git index holds for $PROJ, as a
struct array of $PROJ-relative paths. Outside a work tree the tree itself
stands in, so a fixture project still resolves.
DOC
__testing_resolver__tracked_files() {
  @split "$(git_tracked_files "$PROJ")"
}

:<<'DOC'
Returns the sorted, unique set of area names touched by a list of changed files.

  areas         the manifest `areas` object
  changed_files [<file>, ...]

A file belongs to an area when an area path equals the file or is a directory
prefix of it. The most specific (longest) matching path wins, so a catch-all
area never shadows a nested one. Files matching no area contribute nothing.

Usage: testing_areas_for_paths "$areas" "$changed_files"
DOC
testing_areas_for_paths() {
  __testing_resolver__fits_argv "the changed-file list" "$2" || return 1
  @jq "$(__testing_resolver__filter areas_for_paths)" \
    "$1" \
    -L "$__testing_resolver__JQLIB" \
    -L "$__path__JQLIB" \
    --argjson changed "$2"
}

:<<'DOC'
Returns the changed files that belong to no area -- the inverse of
testing_areas_for_paths. A diff with unmapped files is touching code the testmap
does not cover, which the area/* reconcile flags with area/new.

  areas         the manifest `areas` object
  changed_files [<file>, ...]

Usage: testing_unmapped_for_paths "$areas" "$changed_files"
DOC
testing_unmapped_for_paths() {
  __testing_resolver__fits_argv "the changed-file list" "$2" || return 1
  @jq "$(__testing_resolver__filter unmapped_for_paths)" \
    "$1" \
    -L "$__testing_resolver__JQLIB" \
    -L "$__path__JQLIB" \
    --argjson changed "$2"
}

:<<'DOC'
Returns the test files for a set of areas, grouped by suite.

  areas      the manifest `areas` object with per-suite tests attached
  area_names [<area>, ...]

Per suite, the result is the de-duplicated union of the named areas'
.tests.<suite> lists. Suites with no files are absent.

Usage: testing_tests_for_areas "$areas" "$area_names"
DOC
testing_tests_for_areas() {
  @jq "$(__testing_resolver__filter tests_for_areas)" "$1" --argjson names "$2"
}

:<<'DOC'
The per-suite test files derived for an ad-hoc set of source files, as if they
formed one area -- "for these files, what tests does a suite's discovery claim?".

Each suite's discovery strategies run against the files (the resolver-owned
sibling/filename, plus any the runner contributes). The result is the suite-keyed
union of what they derive, "{}" when no strategy matches any of the files.

  files   [<file>, ...]  source files, $PROJ-relative
  suites  the effective `suites` config (as testing_attach_tests takes)

Usage: testing_derive_for_files "$files" "$suites"
DOC
testing_derive_for_files() {
  __testing_resolver__derive_for_files__area="$(@obj \
    ".\"$__testing_resolver__ADHOC_AREA\".paths" "$1")"
  __testing_resolver__derive_for_files__attached="$(testing_attach_tests \
    "$__testing_resolver__derive_for_files__area" "$2")"
  testing_tests_for_areas \
    "$__testing_resolver__derive_for_files__attached" \
    "$(@arr "$__testing_resolver__ADHOC_AREA")"
}

:<<'DOC'
Restricts a flat area map to a set of area names, dropping the rest. Lets a
caller scope expensive per-area work (test discovery -- especially cargo's
per-file crate resolution) to just the areas it cares about, instead of deriving
it for all areas and selecting afterwards.

  areas      the flat area map (from compute_areas)
  area_names [<area>, ...]

Usage: testing_pick_areas "$areas" "$area_names"
DOC
testing_pick_areas() {
  @jq "$(__testing_resolver__filter pick_areas)" "$1" --argjson names "$2"
}

:<<'DOC'
Returns the areas object with every area's .tests filled in from the filesystem.

Parameters:
  areas   the manifest `areas` object
  suites  {"<suite>": {"runner": .., "root": .., "glob": .., "exclude": ..,
                       "discovery": [..]}}

For each area x suite, test files come from the strategies named in the suite's
"discovery" list, unioned with each other and with any tests already on the
area, so explicit overrides survive. `glob` and `exclude` are each a single
pattern or an array of them, and a matched file whose basename matches an
exclude pattern is dropped.

Only `default` is universal. `sibling` and `filename` are common strategies the
resolver owns, though a runner opts into them (via <id>_strategies) for them to
appear in its suite schema, and `embedded` is a common name a runner implements
itself. Anything else is runner-specific and dispatched to <runner>_discover
(e.g. cargo's "crate"), which yields [] when the runner defines no such callback.

Options:
  default   Expands to the runner's own default discovery (its suite_defaults
            .discovery), so a manifest can say "use this runner's conventions"
            explicitly.
  sibling   Files under the area's own paths matching the suite glob, emitted
            relative to $PROJ. Resolver-owned.
  filename  Tests under the suite root matching the glob whose stem matches a
            source file's stem in the area. A test stem is its basename with the
            matching glob's literal suffix removed (*.bats -> ".bats"); a source
            stem is its basename with the final extension removed (string.api.sh
            -> "string.api"; pr-hygiene -> "pr-hygiene"). Resolver-owned.
  embedded  In-source tests (e.g. Rust #[cfg(test)]). Runner-implemented via
            <id>_discover; a reserved common name no runner ships.

Only tracked files are candidates, hidden paths and vendored test-framework libs
are skipped, and an empty or unpopulated root yields no matches.

Usage: testing_attach_tests "$areas" "$suites"
DOC
testing_attach_tests() {
  __testing_resolver__attach_tests__derived="$(__testing_resolver__derive_all "$1" "$2")" || return 1
  __testing_resolver__fits_argv "the derived test map" \
    "$__testing_resolver__attach_tests__derived" || return 1
  @jq "$(__testing_resolver__filter attach_merge)" "$1" \
    --argjson derived "$__testing_resolver__attach_tests__derived"
}

:<<'DOC'
The derived test files for every area x suite, as a map
{<area>: {<suite>: [files]}}. One pass over the tracked file list answers every
area and every resolver-owned strategy at once; only the strategies a runner
owns are resolved before it, area by area.

  $1 areas   $2 suites
DOC
__testing_resolver__derive_all() {
  __testing_resolver__derive_all__resolved="$(__testing_resolver__resolve_suites "$2")"
  __testing_resolver__derive_all__runner="$(__testing_resolver__runner_derived \
    "$1" "$__testing_resolver__derive_all__resolved")" || return 1
  __testing_resolver__fits_argv "the areas map" "$1" || return 1
  __testing_resolver__fits_argv "the runner-derived test map" \
    "$__testing_resolver__derive_all__runner" || return 1

  @jq "$(__testing_resolver__filter derive_all)" \
    "$(__testing_resolver__tracked_files)" \
    -L "$__testing_resolver__JQLIB" \
    -L "$__path__JQLIB" \
    --argjson areas "$1" \
    --argjson suites "$__testing_resolver__derive_all__resolved" \
    --argjson runner "$__testing_resolver__derive_all__runner"
}

:<<'DOC'
The discovery strategies this module derives itself, in the one batched pass
over the tracked files -- and so the ones no runner is ever asked for.
DOC
__testing_resolver__resolver_owned() {
  @arr sibling filename
}

:<<'DOC'
The files the runner-specific discovery strategies derive, as a map
{<area>: {<suite>: [files]}} -- empty when every suite's discovery is
resolver-owned, which is the only case that costs nothing per area.

This is the one part of attachment that still scales with the area count, and
the floor on what the batched jq passes can do: only a runner can answer its
own strategy, so a suite declaring one is asked once per area. The cost to
watch is therefore areas x runner-owned suites. Measured here under strace (67
areas, two suites, both resolver-owned) testing_attach_tests forks 1,839
processes; a cargo-style suite would add a manifest read per area on top. At a
few hundred areas that stops being cheap, and the fix is a batch entry point on
the runner -- all areas' paths in, a map out -- not more work here.

  $1 areas   $2 resolved suites
DOC
__testing_resolver__runner_derived() {
  @reduce __testing_resolver__runner_derived_suite \
    "$(@entries "$2")" "$(@obj)" \
    "$(@entries "$1")" \
    "$(__testing_resolver__resolver_owned)"
}

:<<'DOC'
@reduce callback: one suite's runner-derived files for every area. Suites are
the outer loop so that everything a suite fixes -- its runner, strategies and
patterns -- is read once here, leaving an area to pay only for its own paths. A
suite the resolver answers outright is skipped before any per-area work.

  $1 acc   $2 suite entry   $3 area entries   $4 resolver-owned strategies
DOC
__testing_resolver__runner_derived_suite() {
  __testing_resolver__runner_derived_suite__def="$(@get "$2" '.value')"
  __testing_resolver__runner_derived_suite__strategies="$(@difference \
    "$(@get "$__testing_resolver__runner_derived_suite__def" '.discovery' "$(@arr)")" \
    "$4")"
  if [ "$__testing_resolver__runner_derived_suite__strategies" = "$(@arr)" ]; then
    printf '%s\n' "$1"
    return 0
  fi
  @reduce __testing_resolver__runner_derived_area "$3" "$1" \
    "$(@get "$2" '.key')" \
    "$(@get "$__testing_resolver__runner_derived_suite__def" '.runner' '')" \
    "$__testing_resolver__runner_derived_suite__strategies" \
    "$(@get "$__testing_resolver__runner_derived_suite__def" '.globs' "$(@arr)")" \
    "$(@get "$__testing_resolver__runner_derived_suite__def" '.excludes' "$(@arr)")"
}

:<<'DOC'
@reduce callback: one area's files for one suite, keyed under both names.

  $1 acc   $2 area entry   $3 suite   $4 runner   $5 strategies   $6 globs
  $7 excludes
DOC
__testing_resolver__runner_derived_area() {
  __testing_resolver__runner_derived_area__files="$(__testing_resolver__derive_suite_tests \
    "$4" "$5" "$(@get "$2" '.value.paths' "$(@arr)")" "$6" "$7")"
  @set "$1" ".\"$(@get "$2" '.key')\".\"$3\"" \
    "$__testing_resolver__runner_derived_area__files"
}

:<<'DOC'
Resolves each suite's per-area-independent context once -- its glob/exclude
patterns and its discovery list ("default" expanded to the runner's own) --
keyed by suite name, so the per-area derivation reuses it.

  $1 suites
DOC
__testing_resolver__resolve_suites() {
  @reduce __testing_resolver__resolve_suite "$(@entries "$1")" "$(@obj)"
}

:<<'DOC'
@reduce callback: one suite's resolved context ({root, globs, excludes, runner,
discovery}), keyed under the suite name.

  $1 acc   $2 suite entry
DOC
__testing_resolver__resolve_suite() {
  __testing_resolver__resolve_suite__def="$(@get "$2" '.value')"
  __testing_resolver__resolve_suite__runner="$(@get "$__testing_resolver__resolve_suite__def" '.runner' '')"
  __testing_resolver__resolve_suite__raw_discovery="$(@get "$__testing_resolver__resolve_suite__def" '.discovery' "$(@arr)")"
  __testing_resolver__resolve_suite__discovery="$(__testing_resolver__expand_discovery "$__testing_resolver__resolve_suite__raw_discovery" "$__testing_resolver__resolve_suite__runner")"
  __testing_resolver__resolve_suite__resolved="$(@obj \
    '.root' "$(@get "$__testing_resolver__resolve_suite__def" '.root' '')" \
    '.globs' "$(testing_suite_patterns "$__testing_resolver__resolve_suite__def" '.glob')" \
    '.excludes' "$(testing_suite_patterns "$__testing_resolver__resolve_suite__def" '.exclude')" \
    '.runner' "$__testing_resolver__resolve_suite__runner" \
    '.discovery' "$__testing_resolver__resolve_suite__discovery")"
  @set "$1" ".\"$(@get "$2" '.key')\"" "$__testing_resolver__resolve_suite__resolved"
}

:<<'DOC'
Derives one suite's runner-owned test files for an area as a sorted, unique
struct array, unioning every strategy the runner answers.

  $1 runner   $2 strategies   $3 paths   $4 globs   $5 excludes
DOC
__testing_resolver__derive_suite_tests() {
  @reduce __testing_resolver__union_strategy "$2" "$(@arr)" "$1" "$3" "$4" "$5"
}

:<<'DOC'
Expands a discovery list, replacing each "default" entry with the runner's own
default discovery (its suite_defaults .discovery). Other entries pass through.
Deduplicated so a list naming both "default" and an explicit default strategy
does not run it twice.

  $1 discovery (struct array)   $2 runner
DOC
__testing_resolver__expand_discovery() {
  @unique "$(@reduce __testing_resolver__expand_strategy "$1" "$(@arr)" "$2")"
}

:<<'DOC'
@reduce callback: appends one discovery entry, expanding "default" to the
runner's default discovery list.

  $1 acc   $2 strategy (wrapped)   $3 runner
DOC
__testing_resolver__expand_strategy() {
  if [ "$(@unwrap "$2")" = "default" ]; then
    @concat "$1" "$(@get "$(testing_suite_defaults "$3")" '.discovery' "$(@arr)")"
  else
    @push "$1" "$2"
  fi
}

:<<'DOC'
@reduce callback: unions one strategy's files into the accumulating array.

  $1 acc   $2 strategy (wrapped)   $3 runner   $4 paths   $5 globs   $6 excludes
DOC
__testing_resolver__union_strategy() {
  __testing_resolver__union_strategy__files="$(__testing_resolver__runner_discover \
    "$3" "$(@unwrap "$2")" "$4" "$5" "$6")"
  @unique "$(@concat "$1" "$__testing_resolver__union_strategy__files")"
}

:<<'DOC'
Dispatches a runner-specific discovery strategy to <runner>_discover, or yields
[] when the runner defines no such callback.

  $1 runner   $2 strategy   $3 paths   $4 globs   $5 excludes
DOC
__testing_resolver__runner_discover() {
  if command -v "${1}_discover" >/dev/null 2>&1; then
    "${1}_discover" "$2" "$3" "$4" "$5"
  else
    @arr
  fi
}

:<<'DOC'
Files at or under the given paths whose basename matches any of the globs, minus
any matching an exclude pattern, as a sorted, unique struct array of
$PROJ-relative paths. Shared by runner-specific strategies (e.g. cargo's
"crate") so multi-glob/exclude semantics live in one place.

  $1 paths (struct array)   $2 globs (struct array)   $3 excludes (struct array)
DOC
testing_glob_files() {
  __testing_resolver__fits_argv "the path list" "$1" || return 1
  @jq "$(__testing_resolver__filter glob_files)" \
    "$(__testing_resolver__tracked_files)" \
    -L "$__testing_resolver__JQLIB" \
    -L "$__path__JQLIB" \
    --argjson paths "$1" \
    --argjson globs "$2" \
    --argjson excludes "$3"
}
