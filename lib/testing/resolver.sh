#!/usr/bin/env bash

:<<'DOC'
Pure, framework-agnostic core of Test Impact Analysis (TIA).

This layer knows about files, paths, and areas -- never a test framework. It
answers three questions:

  - Which areas does a set of changed files touch?
  - Which test files run for a set of areas, grouped by suite?
  - How are an area's per-suite test files derived from the filesystem?

A "suite" is the framework-shaped bucket a test belongs to (e.g. "bats", "go").
Its "runner" field is opaque here -- only the adapter layer interprets it.
Discovery reads the tree under $PROJ; the path/area matching that needs no
filesystem lives in co-located .jq filters run through @jq.
DOC

# Co-located filters, resolved under $SHELLOPS_DIR rather than a captured
# BASH_SOURCE dir.
__testing_resolver__AREAS_FOR_PATHS="$SHELLOPS_DIR/lib/testing/areas_for_paths.jq"
__testing_resolver__UNMAPPED_FOR_PATHS="$SHELLOPS_DIR/lib/testing/unmapped_for_paths.jq"
__testing_resolver__TESTS_FOR_AREAS="$SHELLOPS_DIR/lib/testing/tests_for_areas.jq"
__testing_resolver__PICK_AREAS="$SHELLOPS_DIR/lib/testing/pick_areas.jq"
__testing_resolver__FILENAME_MATCH="$SHELLOPS_DIR/lib/testing/filename_match.jq"
__testing_resolver__STRIP_PREFIX="$SHELLOPS_DIR/lib/testing/strip_prefix.jq"
__testing_resolver__ATTACH_MERGE="$SHELLOPS_DIR/lib/testing/attach_merge.jq"

: <<'DOC'
The testing jq module library, handed to jq with -L so a co-located filter can
`include "testmap"` -- the shared area-coverage predicate the resolver and the
scorecard both match on.
DOC
__testing_resolver__JQLIB="$SHELLOPS_DIR/lib/testing/jq"

# The key the ad-hoc derivation (testing_derive_for_files) files its synthetic
# area under. "new" is the reserved area name, never a real area, so it cannot
# collide with a manifest area.
__testing_resolver__ADHOC_AREA="new"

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
  @jq "$__testing_resolver__AREAS_FOR_PATHS" \
    "$1" \
    -L "$__testing_resolver__JQLIB" \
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
  @jq "$__testing_resolver__UNMAPPED_FOR_PATHS" \
    "$1" \
    -L "$__testing_resolver__JQLIB" \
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
  @jq "$__testing_resolver__TESTS_FOR_AREAS" "$1" --argjson names "$2"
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
  @jq "$__testing_resolver__PICK_AREAS" "$1" --argjson names "$2"
}

:<<'DOC'
Returns the areas object with every area's .tests filled in from the filesystem.

  areas  the manifest `areas` object
  suites {"<suite>": {"runner": .., "root": .., "glob": .., "exclude": ..,
                      "discovery": [..]}}

For each area x suite, test files are derived by the strategies named in the
suite's "discovery" list (their results are unioned) and then unioned with any
tests already present on the area, so explicit overrides survive. `glob` and
`exclude` are each a single pattern or an array of patterns; matched files whose
basename matches any exclude pattern are dropped.

Discovery strategies. The only UNIVERSAL strategy is `default`. `sibling` and
`filename` are COMMON strategies the resolver implements, but a runner must opt
into them (via <id>_strategies) for them to appear in its suite schema.
`embedded` is a common strategy a runner implements itself. A runner may also
add its own one-off strategies (e.g. cargo's "crate").

  default   Expands to the runner's own default discovery (its suite_defaults
            .discovery), so a manifest can say "use this runner's conventions"
            explicitly.
  sibling   Files under the area's own paths matching the suite glob, emitted
            relative to $PROJ. (Resolver-owned; formerly "colocate".)
  filename  Tests under the suite root matching the glob whose stem matches a
            source file's stem in the area. A test stem is its basename with the
            matching glob's literal suffix removed (*.bats -> ".bats"); a source
            stem is its basename with the final extension removed (string.api.sh
            -> "string.api"; pr-hygiene -> "pr-hygiene"). (Resolver-owned;
            formerly "stem".)
  embedded  In-source tests (e.g. Rust #[cfg(test)]). Runner-implemented via
            <id>_discover; a reserved common name (no runner ships it yet).

Any other strategy is runner-specific: it is dispatched to the runner's
<runner>_discover callback (e.g. cargo's "crate"), which yields [] when the
runner defines no such callback.

Hidden paths are skipped and an empty or missing root/dir yields no matches.

Usage: testing_attach_tests "$areas" "$suites"
DOC
testing_attach_tests() {
  __testing_resolver__attach_tests__derived="$(__testing_resolver__derive_all "$1" "$2")"
  @jq "$__testing_resolver__ATTACH_MERGE" "$1" \
    --argjson derived "$__testing_resolver__attach_tests__derived"
}

:<<'DOC'
The filesystem-derived test files for every area x suite, as a map
{<area>: {<suite>: [files]}}. The per-area finds stay in the shell; attach_merge.jq
unions the result with each area's explicit tests in one pass.

  $1 areas   $2 suites
DOC
__testing_resolver__derive_all() {
  # Resolve each suite's patterns + discovery once up front, so the per-area loop
  # below reuses them rather than recomputing them for every area.
  __testing_resolver__derive_all__resolved="$(__testing_resolver__resolve_suites "$2")"
  @reduce __testing_resolver__derive_all_area "$(@entries "$1")" "$(@obj)" \
    "$__testing_resolver__derive_all__resolved"
}

:<<'DOC'
@reduce callback: one area's per-suite derived files, keyed under its name.

  $1 acc   $2 area entry   $3 suites
DOC
__testing_resolver__derive_all_area() {
  @set "$1" ".\"$(@get "$2" '.key')\"" \
    "$(__testing_resolver__derive_all_suites "$(@get "$2" '.value.paths' "$(@arr)")" "$3")"
}

:<<'DOC'
The derived files per suite for one area's paths, as {<suite>: [files]}.

  $1 paths   $2 suites
DOC
__testing_resolver__derive_all_suites() {
  @reduce __testing_resolver__derive_all_suite "$(@entries "$2")" "$(@obj)" "$1"
}

:<<'DOC'
@reduce callback: one suite's derived files, keyed under the suite name.

  $1 acc   $2 suite entry   $3 paths
DOC
__testing_resolver__derive_all_suite() {
  @set "$1" ".\"$(@get "$2" '.key')\"" \
    "$(__testing_resolver__derive_suite_tests "$3" "$(@get "$2" '.value')")"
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
Derives one suite's test files for an area as a sorted, unique struct array by
unioning the files of every strategy in the suite's resolved discovery list. The
strategy callbacks see the resolved suite with this area's paths plugged in.

  $1 paths   $2 resolved suite ({root, globs, excludes, runner, discovery})
DOC
__testing_resolver__derive_suite_tests() {
  @reduce __testing_resolver__union_strategy \
    "$(@get "$2" '.discovery')" "$(@arr)" \
    "$(@set "$2" '.paths' "$1")"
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

  $1 acc   $2 strategy (wrapped)   $3 spec ({paths, root, globs, excludes, runner})
DOC
__testing_resolver__union_strategy() {
  __testing_resolver__union_strategy__files="$(__testing_resolver__strategy_files \
    "$(@unwrap "$2")" "$3")"
  @unique "$(@concat "$1" "$__testing_resolver__union_strategy__files")"
}

:<<'DOC'
Dispatches one strategy to its file-array producer. The universal strategies
(sibling/filename) are owned here; any other strategy is dispatched to the runner's
<runner>_discover callback so a runner can contribute its own strategy (e.g.
cargo's "crate"). A runner with no such callback yields []. Each producer unpacks
what it needs from the spec, so the dispatch stays a flat one-line-per-strategy
case.

  $1 strategy   $2 spec ({paths, root, globs, excludes, runner})
DOC
__testing_resolver__strategy_files() {
  case "$1" in
    sibling) __testing_resolver__sibling_files "$2" ;;
    filename) __testing_resolver__spec_filename_files "$2" ;;
    *) __testing_resolver__spec_runner_discover "$1" "$2" ;;
  esac
}

:<<'DOC'
sibling: files under the area's own paths matching the suite globs (minus
excludes), unpacked from the spec.

  $1 spec
DOC
__testing_resolver__sibling_files() {
  testing_glob_files \
    "$(@get "$1" '.paths' "$(@arr)")" \
    "$(@get "$1" '.globs' "$(@arr)")" \
    "$(@get "$1" '.excludes' "$(@arr)")"
}

:<<'DOC'
filename: centralized tests under the suite root matching by source stem, unpacked
from the spec.

  $1 spec
DOC
__testing_resolver__spec_filename_files() {
  __testing_resolver__filename_files \
    "$(@get "$1" '.paths' "$(@arr)")" \
    "$(@get "$1" '.root' '')" \
    "$(@get "$1" '.globs' "$(@arr)")" \
    "$(@get "$1" '.excludes' "$(@arr)")"
}

:<<'DOC'
Dispatches a runner-specific strategy to <runner>_discover, unpacked from the
spec.

  $1 strategy   $2 spec
DOC
__testing_resolver__spec_runner_discover() {
  __testing_resolver__runner_discover \
    "$(@get "$2" '.runner' '')" \
    "$1" \
    "$(@get "$2" '.paths' "$(@arr)")" \
    "$(@get "$2" '.globs' "$(@arr)")" \
    "$(@get "$2" '.excludes' "$(@arr)")"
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
Files under the given area paths matching any of the globs, minus any whose
basename matches an exclude pattern, as a sorted, unique struct array of
$PROJ-relative paths. Shared by the sibling strategy and by runner-specific
strategies (e.g. cargo's "crate") so multi-glob/exclude semantics live in one
place.

  $1 paths (struct array)   $2 globs (struct array)   $3 excludes (struct array)
DOC
testing_glob_files() {
  __testing_resolver__glob_files__matched="$(@reduce __testing_resolver__gather_path "$1" "$(@arr)" "$2")"
  @unique "$(__testing_resolver__apply_excludes "$__testing_resolver__glob_files__matched" "$3")"
}

:<<'DOC'
@reduce callback: unions the files under one area path matching any glob.

  $1 acc   $2 path (wrapped)   $3 globs
DOC
__testing_resolver__gather_path() {
  @concat "$1" "$(__testing_resolver__rel_files_globs "$PROJ/$(@unwrap "$2")" "$3")"
}

:<<'DOC'
Files under <dir> matching any of the globs, as a struct array of $PROJ-relative
paths.

  $1 dir   $2 globs (struct array)
DOC
__testing_resolver__rel_files_globs() {
  @reduce __testing_resolver__rel_files_glob "$2" "$(@arr)" "$1"
}

:<<'DOC'
@reduce callback: unions the files under <dir> matching one glob.

  $1 acc   $2 glob (wrapped)   $3 dir
DOC
__testing_resolver__rel_files_glob() {
  @concat "$1" "$(__testing_resolver__rel_files "$3" "$(@unwrap "$2")")"
}

:<<'DOC'
Drops files whose basename matches any exclude pattern. With no excludes the
input passes through unchanged.

  $1 files (struct array)   $2 excludes (struct array)
DOC
__testing_resolver__apply_excludes() {
  if [ "$2" = "$(@arr)" ]; then
    echo "$1"
    return
  fi
  @filter "$(@map __testing_resolver__keep_unless_excluded "$1" "$2")" '. != ""'
}

:<<'DOC'
@map callback: a file path unless its basename matches an exclude pattern, else
"".

  $1 file (wrapped)   $2 excludes
DOC
__testing_resolver__keep_unless_excluded() {
  __testing_resolver__keep_unless_excluded__path="$(@unwrap "$1")"
  __testing_resolver__keep_unless_excluded__base="${__testing_resolver__keep_unless_excluded__path##*/}"
  if [ "$(@find __testing_resolver__glob_match "$2" "$__testing_resolver__keep_unless_excluded__base")" != "null" ]; then
    printf ''
  else
    printf '%s' "$__testing_resolver__keep_unless_excluded__path"
  fi
}

:<<'DOC'
@find predicate: true when a basename matches an exclude glob pattern.

  $1 pattern (wrapped)   $2 basename
DOC
__testing_resolver__glob_match() {
  __testing_resolver__glob_match__pat="$(@unwrap "$1")"
  # SC2254: the unquoted expansion is deliberate -- the pattern is a glob to
  # match against the basename, not a literal string.
  # shellcheck disable=SC2254
  case "$2" in
    $__testing_resolver__glob_match__pat) return 0 ;;
  esac
  return 1
}

:<<'DOC'
filename: tests under the suite root (matching any glob, minus excludes) whose stem
matches a source stem in the area, as a struct array of $PROJ-relative paths.

  $1 paths   $2 root   $3 globs (struct array)   $4 excludes (struct array)
DOC
__testing_resolver__filename_files() {
  if [ -z "$2" ] || [ ! -d "$PROJ/$2" ]; then
    @arr
    return
  fi

  # Match in a single jq pass over the candidate + source lists rather than a
  # fork per file: filename_match.jq derives the source and candidate stems and
  # keeps the candidates whose stem matches a source stem.
  __testing_resolver__filename_files__candidates="$(__testing_resolver__apply_excludes \
    "$(__testing_resolver__rel_files_globs "$PROJ/$2" "$3")" "$4")"
  @jq "$__testing_resolver__FILENAME_MATCH" \
    "$__testing_resolver__filename_files__candidates" \
    --argjson sources "$(__testing_resolver__source_files "$1")" \
    --argjson globs "$3"
}

:<<'DOC'
Every non-hidden source file under the area's paths, as a struct array of absolute
paths. Only the basenames matter -- the filename match derives stems from them.

  $1 paths (struct array)
DOC
__testing_resolver__source_files() {
  @reduce __testing_resolver__source_files_under "$1" "$(@arr)"
}

:<<'DOC'
@reduce callback: unions the source files under one area path.

  $1 acc   $2 path (wrapped)
DOC
__testing_resolver__source_files_under() {
  @concat "$1" "$(@split "$(__testing_resolver__find_all "$PROJ/$(@unwrap "$2")")")"
}

:<<'DOC'
Files under <dir> matching <glob>, as a struct array of $PROJ-relative paths.

  $1 dir   $2 glob
DOC
__testing_resolver__rel_files() {
  @jq "$__testing_resolver__STRIP_PREFIX" \
    "$(@split "$(__testing_resolver__find_glob "$1" "$2")")" \
    --arg prefix "$PROJ/"
}

:<<'DOC'
Prints the files matching <glob> at or under <path>, skipping hidden paths and
vendored test-framework libs. <path> may be a directory (scanned) or a single
file (matched as itself); a missing path yields nothing -- so an area whose
source is one file derives from just that file.

  $1 path   $2 glob
DOC
__testing_resolver__find_glob() {
  [ -e "$1" ] || return 0
  find "$1" -type f -name "$2" -not -path '*/.*' -not -path '*/lib/bats-*/*' -print
}

:<<'DOC'
Prints every non-hidden file at or under <path>, skipping vendored test-framework
libs. <path> may be a directory (scanned) or a single file (itself); a missing
path yields nothing.

  $1 path
DOC
__testing_resolver__find_all() {
  [ -e "$1" ] || return 0
  find "$1" -type f -not -path '*/.*' -not -path '*/lib/bats-*/*' -print
}
