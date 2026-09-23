# lib/testing/resolver.sh (module)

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

## Public functions

### `testing__resolver__fits_argv`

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

Usage: testing__resolver__fits_argv "changed files" "$files" || return 1

### `testing__areas_for_paths`

Returns the sorted, unique set of area names touched by a list of changed files.

  areas         the manifest `areas` object
  changed_files [<file>, ...]

A file belongs to an area when an area path equals the file or is a directory
prefix of it. The most specific (longest) matching path wins, so a catch-all
area never shadows a nested one. Files matching no area contribute nothing.

Usage: testing__areas_for_paths "$areas" "$changed_files"

### `testing__widened_by`

The full_suite areas among the picked ones, each with the changed files whose
most specific area it is: what a run widened by a full_suite area would have
to change to narrow. Every area is passed so a file resolves as the resolver
resolves it; a picked area no file reaches is still named, with no files.

  testing__widened_by "$areas" "$picked" '["lib/log/api.sh"]'
  -> [{"area": "lib", "files": ["lib/log/api.sh"]}]

  areas    the manifest `areas` object, every area
  picked   the impacted areas (from testing__pick_areas)
  changed  [<file>, ...]

Usage: testing__widened_by "$areas" "$picked" "$changed_files"

### `testing__unmapped_for_paths`

Returns the changed files that belong to no area -- the inverse of
testing__areas_for_paths. A diff with unmapped files is touching code the testmap
does not cover, which the area/* reconcile flags with area/new.

  areas         the manifest `areas` object
  changed_files [<file>, ...]

Usage: testing__unmapped_for_paths "$areas" "$changed_files"

### `testing__files_by_area`

Keys a flat file list by the areas whose paths cover each file -- the
area-keying half of the "native" discovery strategy. A runner asks its
framework for the test files it would run and hands them here; a file under
no area's paths is dropped.

  testing__files_by_area '["src/gl/a.test.ts"]' '{"panorama": ["src/gl"]}'
  -> {"panorama": ["src/gl/a.test.ts"]}

Usage: testing__files_by_area "$files" "$paths_by_area"

### `testing__tests_for_areas`

Returns the test files for a set of areas, grouped by suite.

  areas      the manifest `areas` object with per-suite tests attached
  area_names [<area>, ...]

Per suite, the result is the de-duplicated union of the named areas'
.tests.<suite> lists. Suites with no files are absent.

Usage: testing__tests_for_areas "$areas" "$area_names"

### `testing__derive_for_files`

The per-suite test files derived for an ad-hoc set of source files, as if they
formed one area -- "for these files, what tests does a suite's discovery claim?".

Each suite's discovery strategies run against the files (the resolver-owned
sibling/filename, plus any the runner contributes). The result is the suite-keyed
union of what they derive, "{}" when no strategy matches any of the files.

  files   [<file>, ...]  source files, $PROJ-relative
  suites  the effective `suites` config (as testing__attach_tests takes)

Usage: testing__derive_for_files "$files" "$suites"

### `testing__pick_areas`

Restricts a flat area map to a set of area names, dropping the rest. Lets a
caller scope expensive per-area work (test discovery -- especially cargo's
per-file crate resolution) to just the areas it cares about, instead of deriving
it for all areas and selecting afterwards.

  areas      the flat area map (from areas__compute_areas)
  area_names [<area>, ...]

Usage: testing__pick_areas "$areas" "$area_names"

### `testing__attach_own_tests`

Returns the areas object with every area's .tests filled in from the filesystem
per suite: the area's own tests, none of its importers'.

Parameters:
  areas   the manifest `areas` object
  suites  {"<suite>": {"runner": .., "root": .., "glob": .., "exclude": ..,
                       "discovery": [..]}}
          `glob` and `exclude` are each a single pattern or an array of them;
          a matched file whose basename matches an exclude pattern is dropped.

For each area x suite, test files come from the strategies named in the suite's
"discovery" list, unioned with each other and with any tests already on the
area, so explicit overrides survive. Only tracked files are candidates, hidden
paths and vendored test-framework libs are skipped, and an empty or unpopulated
root yields no matches.

Only `default` is universal. `sibling` and `filename` are common strategies the
resolver owns (a runner opts in via <id>_strategies), and `embedded` is a common
name a runner implements itself. Anything else is the runner's: the resolver
calls <runner>_discover_all once per strategy when the runner defines it, and
<runner>_discover once per area otherwise.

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
  native    The framework's own definition of its test set: by executing a
            list command (vitest: `vitest list`) or by reading the framework's
            metadata (cargo: the tracked Cargo.tomls), keyed to areas via
            testing__files_by_area or the runner's own ownership rule. The
            framework stays the one answer to "what is a test?".
            Runner-implemented via <id>_discover; vitest and cargo ship it.

Usage: testing__attach_own_tests "$areas" "$suites"

### `testing__attach_tests`

Returns the areas object with every area's .tests filled in as
testing__attach_own_tests fills them, then grown by the tests of the areas that
load it (__testing__resolver__attach_importers), so a change to a module runs
what depends on it. A review asks this; a site running an adaptor's floor asks
testing__attach_own_tests.

Usage: testing__attach_tests "$areas" "$suites"

### `testing__with_importers`

Returns the named areas together with every area that loads one of them,
however many hops away over the import graph of the tracked files, sorted.
Attaching tests over this set rather than the named areas alone is what lets
a named area gain its importers' tests: an importer the map does not hold is
an importer the attachment cannot see.

  testing__with_importers "$areas" '["lib.beta"]'  ->  ["lib.alpha","lib.beta"]

  areas  the flat area map (from areas__compute_areas), every area
  names  [<dotted-name>, ...]

Usage: testing__with_importers "$areas" "$names"

### `testing__glob_files`

Files at or under the given paths whose basename matches any of the globs, minus
any matching an exclude pattern, as a sorted, unique struct array of
$PROJ-relative paths. Shared by runner-implemented strategies (e.g. cargo's
native package walk) so multi-glob/exclude semantics live in one place.

  $1 paths (struct array)   $2 globs (struct array)   $3 excludes (struct array)

### `testing__glob_files_by_area`

The by-area form of testing__glob_files: the matching files under each area's
paths, for every area in one pass over the tracked file list, as
{"<area>": [<file>, ...]}. Each area's list is sorted and unique, and an area
whose paths match nothing is absent. A runner's batch discovery gathers its
candidate files with this.

  $1 paths by area ({<area>: [<path>, ...]})
  $2 globs (struct array)
  $3 excludes (struct array)

### `testing__untested_areas`

The names of the areas in an attached map that are neither declared inert nor
attached to any test, sorted. Selection has nothing to run for such an area,
and nothing to run proves nothing: it is a gap in the mapping, not a no-code
declaration.

  testing__untested_areas '{"docs":{"tests":{},"inert":true},"builtins":{"tests":{},"inert":false}}'
  -> ["builtins"]

  $1 attached areas (from testing__attach_tests)

## Private functions

- `__testing__resolver__filter`
- `__testing__resolver__tracked_files`
- `__testing__resolver__attach_importers`
- `__testing__resolver__import_edges`
- `__testing__resolver__derive_all`
- `__testing__resolver__resolver_owned`
- `__testing__resolver__runner_derived`
- `__testing__resolver__runner_derived_suite`
- `__testing__resolver__runner_strategies`
- `__testing__resolver__batch_derived`
- `__testing__resolver__area_derived`
- `__testing__resolver__runner_batch_strategy`
- `__testing__resolver__runner_derived_area`
- `__testing__resolver__resolve_suites`
- `__testing__resolver__resolve_suite`
- `__testing__resolver__derive_suite_tests`
- `__testing__resolver__expand_discovery`
- `__testing__resolver__expand_strategy`
- `__testing__resolver__union_strategy`
- `__testing__resolver__runner_discover`

## Constants and variables

### `__testing__resolver__DIR` (private constant)

This module's directory, resolved under $SHELLOPS_DIR rather than a captured
BASH_SOURCE dir (POSIX sh has none), so a relocated tree resolves the same way.

### `__testing__resolver__MAX_ARGV_BYTES` (private constant)

The ceiling on a struct handed to jq as a --argjson value. Linux caps a single
argv entry at MAX_ARG_STRLEN -- no getconf name, no /proc entry, only the
kernel's own definition of PAGE_SIZE * 32 counting the terminating NUL, in
include/uapi/linux/binfmts.h:

  https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/tree/include/uapi/linux/binfmts.h

This is that figure for 4 KiB pages, less the NUL. A larger-page kernel raises
the real cap, so the constant only ever errs toward refusing a payload that
would exec -- and the guard below reports that refusal rather than leaving a
failure the caller cannot see.

### `__testing__resolver__JQLIB` (private constant)

The testing jq module library, handed to jq with -L so a co-located filter can
`include "testing"` -- the pathname, glob and area-coverage rules the resolver
and the scorecard both select by.

### `__testing__resolver__ADHOC_AREA` (private constant)

The key the ad-hoc derivation (testing__derive_for_files) files its synthetic
area under. "new" is the reserved area name, never a real area, so it cannot
collide with a manifest area.

