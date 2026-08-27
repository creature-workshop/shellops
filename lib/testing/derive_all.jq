# The filesystem-derived test files for every area x suite, in one pass.
#
#   input:     the candidate files -- a $PROJ-relative path array.
#   $areas:    the areas map (each area {paths, ...}).
#   $suites:   the resolved suites, {<suite>: {root, globs, excludes, discovery}}.
#   $runner:   {<area>: {<suite>: [files]}} -- what the runner-specific discovery
#              strategies derived, which only a runner can answer.
#
# Yields {<area>: {<suite>: [files]}} for every area and every suite, sorted and
# de-duplicated, empty where nothing matched. The resolver-owned strategies are
# resolved here: `sibling` keeps the area's own files that match the suite
# patterns, `filename` keeps the tests under the suite root whose stem matches
# one of the area's source stems. Both are indexed once over the whole file list
# rather than re-scanned per area.

include "path";
include "discovery";

# {<path>: [<area>, ...]} -- the areas each declared source path belongs to.
def areas_by_path($areas):
  reduce ($areas | to_entries[]) as $area ({};
    reduce ($area.value.paths // [])[] as $path (.;
      .[$path] += [$area.key]));

# {<area>: [<file>, ...]} -- each area's own files, in one pass over the input.
def files_by_area($by_path):
  reduce .[] as $file ({};
    reduce ($file | ancestors)[] as $ancestor (.;
      reduce ($by_path[$ancestor] // [])[] as $area (.;
        .[$area] += [$file])));

# The suite root's own test files: everything under it matching its patterns.
# A suite with no root (cargo selects by manifest) offers none.
def root_tests($files; $root; $globs; $excludes):
  if $root == "" then []
  else $files | map(select(covers($root; .))) | matching($globs; $excludes)
  end;

# Those files keyed by the stem `filename` compares against, so an area's
# lookup is by key rather than a scan.
def index_by_stem($tests; $globs):
  ($globs | glob_suffixes) as $suffixes
  | reduce $tests[] as $test ({};
      .[$test | candidate_stem($suffixes)] += [$test]);

# One suite's area-independent context: the patterns every area matches
# against, and the stem index every area looks itself up in.
def suite_context($files; $suite):
  ($suite.globs // []) as $globs
  | ($suite.excludes // []) as $excludes
  | root_tests($files; $suite.root // ""; $globs; $excludes) as $tests
  | { globs: $globs,
      excludes: $excludes,
      discovery: ($suite.discovery // []),
      by_stem: index_by_stem($tests; $globs) };

# True when a suite's discovery list names a strategy.
def runs($ctx; $strategy):
  $ctx.discovery | any(. == $strategy);

# The area's own files that match the suite patterns.
def sibling_files($ctx; $files):
  if runs($ctx; "sibling") then $files | matching($ctx.globs; $ctx.excludes) else [] end;

# The suite root's tests whose stem matches one of the area's source stems.
def filename_files($ctx; $stems):
  if runs($ctx; "filename") then [ $stems[] as $stem | ($ctx.by_stem[$stem] // [])[] ] else [] end;

# One area's derived files for one suite.
def derived($ctx; $files; $stems; $extra):
  (sibling_files($ctx; $files) + filename_files($ctx; $stems) + $extra) | unique;

map(select(discoverable)) as $files
| ($files | files_by_area(areas_by_path($areas))) as $area_files
| ($area_files | map_values(map(stem) | unique)) as $area_stems
| (reduce ($areas | keys_unsorted[]) as $area ({}; .[$area] = {})) as $empty
| reduce ($suites | to_entries[]) as $suite ($empty;
    suite_context($files; $suite.value) as $ctx
    | reduce ($areas | keys_unsorted[]) as $area (.;
        ($area_files[$area] // []) as $own
        | ($area_stems[$area] // []) as $stems
        | ($runner[$area][$suite.key] // []) as $extra
        | .[$area][$suite.key] = derived($ctx; $own; $stems; $extra)))
