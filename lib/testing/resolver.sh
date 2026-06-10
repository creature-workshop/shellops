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
__testing_resolver__TESTS_FOR_AREAS="$SHELLOPS_DIR/lib/testing/tests_for_areas.jq"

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
  @jq "$__testing_resolver__AREAS_FOR_PATHS" "$1" --argjson changed "$2"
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
Returns the areas object with every area's .tests filled in from the filesystem.

  areas  the manifest `areas` object
  suites {"<suite>": {"runner": .., "root": .., "glob": .., "exclude": ..,
                      "discovery": [..]}}

For each area x suite, test files are derived by the strategies named in the
suite's "discovery" list (their results are unioned) and then unioned with any
tests already present on the area, so explicit overrides survive. `glob` and
`exclude` are each a single pattern or an array of patterns; matched files whose
basename matches any exclude pattern are dropped.

Universal strategies (owned by the resolver, available to any runner):

  colocate  Files under the area's own paths matching the suite glob, emitted
            relative to $PROJ.
  stem      Tests under the suite root matching the glob whose stem matches a
            source file's stem in the area. A test stem is its basename with the
            matching glob's literal suffix removed (*.bats -> ".bats"); a source
            stem is its basename with the final extension removed (string.api.sh
            -> "string.api"; pr-hygiene -> "pr-hygiene").
  default   Expands to the runner's own default discovery (its suite_defaults
            .discovery), so a manifest can say "use this runner's conventions"
            explicitly.

Any other strategy is runner-specific: it is dispatched to the runner's
<runner>_discover callback (e.g. cargo's "crate"), which yields [] when the
runner defines no such callback.

Hidden paths are skipped and an empty or missing root/dir yields no matches.

Usage: testing_attach_tests "$areas" "$suites"
DOC
testing_attach_tests() {
  @reduce __testing_resolver__attach_area "$(@entries "$1")" "$1" "$2"
}

:<<'DOC'
Fills one area's .tests (from an @entries pair) and writes it back into the
accumulating areas object. Areas are independent, so order does not matter.

  $1 acc (areas)   $2 area entry   $3 suites
DOC
__testing_resolver__attach_area() {
  __testing_resolver__attach_area__name="$(@get "$2" '.key')"
  __testing_resolver__attach_area__value="$(@get "$2" '.value')"
  __testing_resolver__attach_area__paths="$(@get "$__testing_resolver__attach_area__value" '.paths' "$(@arr)")"
  __testing_resolver__attach_area__existing="$(__testing_resolver__existing_tests "$__testing_resolver__attach_area__value")"

  __testing_resolver__attach_area__new="$(__testing_resolver__tests_for_area \
    "$__testing_resolver__attach_area__paths" "$__testing_resolver__attach_area__existing" "$3")"
  __testing_resolver__attach_area__updated="$(@set "$__testing_resolver__attach_area__value" \
    '.tests' "$__testing_resolver__attach_area__new")"
  @set "$1" ".\"$__testing_resolver__attach_area__name\"" "$__testing_resolver__attach_area__updated"
}

:<<'DOC'
Normalizes an area's pre-existing tests to a suite-keyed object: a missing or
non-object value (e.g. the legacy "[]") becomes "{}".

  $1 area value
DOC
__testing_resolver__existing_tests() {
  __testing_resolver__existing_tests__tests="$(@get "$1" '.tests' "$(@obj)")"
  if [ "$(@typeof "$__testing_resolver__existing_tests__tests")" = "object" ]; then
    @compact "$__testing_resolver__existing_tests__tests"
  else
    @obj
  fi
}

:<<'DOC'
Reduces over the suites, unioning each suite's derived tests with whatever the
area already declared; starts from the existing tests so overrides survive.

  $1 paths   $2 existing_tests   $3 suites
DOC
__testing_resolver__tests_for_area() {
  @reduce __testing_resolver__attach_suite "$(@entries "$3")" "$2" "$1"
}

:<<'DOC'
Unions one suite's derived files with any already on the accumulator. Empty
unions are not written, so a suite that matched nothing stays absent.

  $1 acc   $2 suite entry   $3 paths
DOC
__testing_resolver__attach_suite() {
  __testing_resolver__attach_suite__suite="$(@get "$2" '.key')"
  __testing_resolver__attach_suite__def="$(@get "$2" '.value')"
  __testing_resolver__attach_suite__derived="$(__testing_resolver__derive_suite_tests \
    "$3" "$__testing_resolver__attach_suite__def")"
  __testing_resolver__attach_suite__existing="$(@get "$1" ".\"$__testing_resolver__attach_suite__suite\"" "$(@arr)")"
  __testing_resolver__attach_suite__union="$(@unique "$(@concat \
    "$__testing_resolver__attach_suite__existing" "$__testing_resolver__attach_suite__derived")")"

  if [ "$__testing_resolver__attach_suite__union" = "$(@arr)" ]; then
    echo "$1"
    return
  fi
  @set "$1" ".\"$__testing_resolver__attach_suite__suite\"" "$__testing_resolver__attach_suite__union"
}

:<<'DOC'
Derives one suite's test files for an area as a sorted, unique struct array by
unioning the files of every strategy named in the suite's "discovery" list. A
"default" strategy is first expanded to the runner's own default discovery.

  $1 paths   $2 suite_def
DOC
__testing_resolver__derive_suite_tests() {
  __testing_resolver__derive_suite_tests__runner="$(@get "$2" '.runner' '')"
  # Bundle the per-suite resolution context into one struct so the strategy
  # callbacks take a single spec rather than a long positional parameter list.
  __testing_resolver__derive_suite_tests__spec="$(@obj \
    '.paths' "$1" \
    '.root' "$(@get "$2" '.root' '')" \
    '.globs' "$(__testing_resolver__as_patterns "$2" '.glob')" \
    '.excludes' "$(__testing_resolver__as_patterns "$2" '.exclude')" \
    '.runner' "$__testing_resolver__derive_suite_tests__runner")"
  __testing_resolver__derive_suite_tests__discovery="$(__testing_resolver__expand_discovery \
    "$(@get "$2" '.discovery' "$(@arr)")" "$__testing_resolver__derive_suite_tests__runner")"

  @reduce __testing_resolver__union_strategy "$__testing_resolver__derive_suite_tests__discovery" "$(@arr)" \
    "$__testing_resolver__derive_suite_tests__spec"
}

:<<'DOC'
Normalizes a suite-config pattern field (glob/exclude) to a struct array: a
string becomes a single-element array, an array passes through, anything absent
becomes [].

  $1 suite_def   $2 path (e.g. '.glob')
DOC
__testing_resolver__as_patterns() {
  @get "$1" "$2 | if type == \"array\" then . elif type == \"string\" then [.] else [] end" "$(@arr)"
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
(colocate/stem) are owned here; any other strategy is dispatched to the runner's
<runner>_discover callback so a runner can contribute its own strategy (e.g.
cargo's "crate"). A runner with no such callback yields []. Each producer unpacks
what it needs from the spec, so the dispatch stays a flat one-line-per-strategy
case.

  $1 strategy   $2 spec ({paths, root, globs, excludes, runner})
DOC
__testing_resolver__strategy_files() {
  case "$1" in
    colocate) __testing_resolver__colocate_files "$2" ;;
    stem) __testing_resolver__spec_stem_files "$2" ;;
    *) __testing_resolver__spec_runner_discover "$1" "$2" ;;
  esac
}

:<<'DOC'
colocate: files under the area's own paths matching the suite globs (minus
excludes), unpacked from the spec.

  $1 spec
DOC
__testing_resolver__colocate_files() {
  testing_glob_files \
    "$(@get "$1" '.paths' "$(@arr)")" \
    "$(@get "$1" '.globs' "$(@arr)")" \
    "$(@get "$1" '.excludes' "$(@arr)")"
}

:<<'DOC'
stem: centralized tests under the suite root matching by source stem, unpacked
from the spec.

  $1 spec
DOC
__testing_resolver__spec_stem_files() {
  __testing_resolver__stem_files \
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
$PROJ-relative paths. Shared by the colocate strategy and by runner-specific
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
stem: tests under the suite root (matching any glob, minus excludes) whose stem
matches a source stem in the area, as a struct array of $PROJ-relative paths.

  $1 paths   $2 root   $3 globs (struct array)   $4 excludes (struct array)
DOC
__testing_resolver__stem_files() {
  if [ -z "$2" ] || [ ! -d "$PROJ/$2" ]; then
    @arr
    return
  fi

  __testing_resolver__stem_files__stems="$(__testing_resolver__collect_source_stems "$1")"
  __testing_resolver__stem_files__candidates="$(__testing_resolver__apply_excludes \
    "$(__testing_resolver__rel_files_globs "$PROJ/$2" "$3")" "$4")"
  __testing_resolver__stem_files__matched="$(@map __testing_resolver__stem_match \
    "$__testing_resolver__stem_files__candidates" \
    "$__testing_resolver__stem_files__stems" \
    "$3")"
  @filter "$__testing_resolver__stem_files__matched" '. != ""'
}

:<<'DOC'
@map callback: a candidate test path when its stem is among the area's source
stems, or "" otherwise. The stem is the basename with the matching glob's literal
suffix removed.

  $1 candidate (wrapped)   $2 stems   $3 globs
DOC
__testing_resolver__stem_match() {
  __testing_resolver__stem_match__path="$(@unwrap "$1")"
  __testing_resolver__stem_match__base="${__testing_resolver__stem_match__path##*/}"
  __testing_resolver__stem_match__stem="$(__testing_resolver__strip_glob_suffix \
    "$__testing_resolver__stem_match__base" "$3")"
  if [ "$(@find __testing_resolver__stem_eq "$2" "$__testing_resolver__stem_match__stem")" != "null" ]; then
    printf '%s' "$__testing_resolver__stem_match__path"
  else
    printf ''
  fi
}

:<<'DOC'
The basename with the literal suffix of the first matching glob removed (a glob's
literal suffix is the pattern with its leading "*" dropped). Returns the basename
unchanged when no glob suffix matches.

  $1 base   $2 globs (struct array)
DOC
__testing_resolver__strip_glob_suffix() {
  __testing_resolver__strip_glob_suffix__glob="$(@find __testing_resolver__suffix_matches "$2" "$1")"
  if [ "$__testing_resolver__strip_glob_suffix__glob" = "null" ]; then
    printf '%s' "$1"
    return
  fi
  __testing_resolver__strip_glob_suffix__suffix="$(@unwrap "$__testing_resolver__strip_glob_suffix__glob")"
  __testing_resolver__strip_glob_suffix__suffix="${__testing_resolver__strip_glob_suffix__suffix#\*}"
  printf '%s' "${1%"$__testing_resolver__strip_glob_suffix__suffix"}"
}

:<<'DOC'
@find predicate: true when a basename ends with a glob's literal suffix.

  $1 glob (wrapped)   $2 basename
DOC
__testing_resolver__suffix_matches() {
  __testing_resolver__suffix_matches__suffix="$(@unwrap "$1")"
  __testing_resolver__suffix_matches__suffix="${__testing_resolver__suffix_matches__suffix#\*}"
  case "$2" in
    *"$__testing_resolver__suffix_matches__suffix") return 0 ;;
  esac
  return 1
}

:<<'DOC'
@find predicate: true when a source-stem element equals the target stem.

  $1 element (wrapped)   $2 target stem
DOC
__testing_resolver__stem_eq() {
  [ "$(@unwrap "$1")" = "$2" ]
}

:<<'DOC'
The source stems of every non-hidden file under the area's paths, as a struct
string array.

  $1 paths
DOC
__testing_resolver__collect_source_stems() {
  @reduce __testing_resolver__path_stems "$1" "$(@arr)"
}

:<<'DOC'
@reduce callback: unions the source stems of files under one area path.

  $1 acc   $2 path (wrapped)
DOC
__testing_resolver__path_stems() {
  @concat "$1" "$(__testing_resolver__stems_under "$PROJ/$(@unwrap "$2")")"
}

:<<'DOC'
The source stems (basename minus final extension) of files under <dir>, as a
struct string array.

  $1 dir
DOC
__testing_resolver__stems_under() {
  @map __testing_resolver__file_stem "$(@split "$(__testing_resolver__find_all "$1")")"
}

:<<'DOC'
@map callback: a file's source stem (basename with the final extension removed).

  $1 file (wrapped)
DOC
__testing_resolver__file_stem() {
  __testing_resolver__file_stem__base="$(@unwrap "$1")"
  __testing_resolver__file_stem__base="${__testing_resolver__file_stem__base##*/}"
  printf '%s' "${__testing_resolver__file_stem__base%.*}"
}

:<<'DOC'
Files under <dir> matching <glob>, as a struct array of $PROJ-relative paths.

  $1 dir   $2 glob
DOC
__testing_resolver__rel_files() {
  @map __testing_resolver__strip_proj "$(@split "$(__testing_resolver__find_glob "$1" "$2")")"
}

:<<'DOC'
@map callback: a file path made relative to $PROJ.

  $1 file (wrapped)
DOC
__testing_resolver__strip_proj() {
  __testing_resolver__strip_proj__file="$(@unwrap "$1")"
  printf '%s' "${__testing_resolver__strip_proj__file#"$PROJ"/}"
}

:<<'DOC'
Prints files under <dir> matching <glob>, skipping hidden paths. A missing
directory yields nothing.

  $1 dir   $2 glob
DOC
__testing_resolver__find_glob() {
  [ -d "$1" ] || return 0
  find "$1" -type f -name "$2" -not -path '*/.*' -print
}

:<<'DOC'
Prints every non-hidden file under <dir>. A missing directory yields nothing.

  $1 dir
DOC
__testing_resolver__find_all() {
  [ -d "$1" ] || return 0
  find "$1" -type f -not -path '*/.*' -print
}
