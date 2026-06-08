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
  suites {"<suite>": {"runner": .., "root": .., "glob": .., "match": [..]}}

For each area x suite, test files are derived by the strategies named in the
suite's "match" list (their results are unioned) and then unioned with any tests
already present on the area, so explicit overrides survive. Strategies:

  colocate  Files under the area's own paths matching the suite glob, emitted
            relative to $PROJ.
  stem      Tests under the suite root matching the glob whose stem matches a
            source file's stem in the area. A test stem is its basename with the
            glob's literal suffix removed (*.bats -> ".bats"); a source stem is
            its basename with the final extension removed (string.api.sh ->
            "string.api"; pr-hygiene -> "pr-hygiene").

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
  __testing_resolver__attach_area__paths="$(@get "$__testing_resolver__attach_area__value" '.paths' '[]')"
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
  __testing_resolver__existing_tests__tests="$(@get "$1" '.tests' '{}')"
  if [ "$(@typeof "$__testing_resolver__existing_tests__tests")" = "object" ]; then
    @compact "$__testing_resolver__existing_tests__tests"
  else
    echo "{}"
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
  __testing_resolver__attach_suite__existing="$(@get "$1" ".\"$__testing_resolver__attach_suite__suite\"" '[]')"
  __testing_resolver__attach_suite__union="$(@unique "$(@concat \
    "$__testing_resolver__attach_suite__existing" "$__testing_resolver__attach_suite__derived")")"

  if [ "$__testing_resolver__attach_suite__union" = "[]" ]; then
    echo "$1"
    return
  fi
  @set "$1" ".\"$__testing_resolver__attach_suite__suite\"" "$__testing_resolver__attach_suite__union"
}

:<<'DOC'
Derives one suite's test files for an area as a sorted, unique struct array by
unioning the files of every strategy named in the suite's "match" list.

  $1 paths   $2 suite_def
DOC
__testing_resolver__derive_suite_tests() {
  __testing_resolver__derive_suite_tests__root="$(@get "$2" '.root' '')"
  __testing_resolver__derive_suite_tests__glob="$(@get "$2" '.glob' '')"
  __testing_resolver__derive_suite_tests__match="$(@get "$2" '.match' '[]')"

  @reduce __testing_resolver__union_strategy "$__testing_resolver__derive_suite_tests__match" '[]' \
    "$1" \
    "$__testing_resolver__derive_suite_tests__root" \
    "$__testing_resolver__derive_suite_tests__glob"
}

:<<'DOC'
@reduce callback: unions one strategy's files into the accumulating array.

  $1 acc   $2 strategy (wrapped)   $3 paths   $4 root   $5 glob
DOC
__testing_resolver__union_strategy() {
  __testing_resolver__union_strategy__files="$(__testing_resolver__strategy_files \
    "$(@unwrap "$2")" "$3" "$4" "$5")"
  @unique "$(@concat "$1" "$__testing_resolver__union_strategy__files")"
}

:<<'DOC'
Dispatches one strategy to its file-array producer. Unknown strategies yield [].

  $1 strategy   $2 paths   $3 root   $4 glob
DOC
__testing_resolver__strategy_files() {
  case "$1" in
    colocate) __testing_resolver__colocate_files "$2" "$4" ;;
    stem) __testing_resolver__stem_files "$2" "$3" "$4" ;;
    *) echo '[]' ;;
  esac
}

:<<'DOC'
colocate: files under the area's own paths matching the suite glob, as a struct
array of $PROJ-relative paths.

  $1 paths   $2 glob
DOC
__testing_resolver__colocate_files() {
  @reduce __testing_resolver__colocate_path "$1" '[]' "$2"
}

:<<'DOC'
@reduce callback: unions the colocated test files under one area path.

  $1 acc   $2 path (wrapped)   $3 glob
DOC
__testing_resolver__colocate_path() {
  @concat "$1" "$(__testing_resolver__rel_files "$PROJ/$(@unwrap "$2")" "$3")"
}

:<<'DOC'
stem: tests under the suite root whose stem matches a source stem in the area,
as a struct array of $PROJ-relative paths.

  $1 paths   $2 root   $3 glob
DOC
__testing_resolver__stem_files() {
  if [ -z "$2" ] || [ ! -d "$PROJ/$2" ]; then
    echo '[]'
    return
  fi

  __testing_resolver__stem_files__stems="$(__testing_resolver__collect_source_stems "$1")"
  __testing_resolver__stem_files__suffix="${3#\*}"
  __testing_resolver__stem_files__candidates="$(__testing_resolver__rel_files "$PROJ/$2" "$3")"
  __testing_resolver__stem_files__matched="$(@map __testing_resolver__stem_match \
    "$__testing_resolver__stem_files__candidates" \
    "$__testing_resolver__stem_files__stems" \
    "$__testing_resolver__stem_files__suffix")"
  @filter "$__testing_resolver__stem_files__matched" '. != ""'
}

:<<'DOC'
@map callback: a candidate test path when its stem is among the area's source
stems, or "" otherwise.

  $1 candidate (wrapped)   $2 stems   $3 suffix
DOC
__testing_resolver__stem_match() {
  __testing_resolver__stem_match__path="$(@unwrap "$1")"
  __testing_resolver__stem_match__base="${__testing_resolver__stem_match__path##*/}"
  __testing_resolver__stem_match__stem="${__testing_resolver__stem_match__base%"$3"}"
  if [ "$(@find __testing_resolver__stem_eq "$2" "$__testing_resolver__stem_match__stem")" != "null" ]; then
    printf '%s' "$__testing_resolver__stem_match__path"
  else
    printf ''
  fi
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
  @reduce __testing_resolver__path_stems "$1" '[]'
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
