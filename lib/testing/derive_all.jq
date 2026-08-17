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

include "testmap";
include "discovery";

# Every ancestor directory of a path, plus the path itself -- the values an area
# path must equal for that area to cover the path.
def ancestors:
  split("/") as $parts
  | [ range(1; ($parts | length) + 1) | $parts[0:.] | join("/") ];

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

# One suite's area-independent context: the patterns every area matches against,
# and the suite root's test files indexed by the stem `filename` matches on.
def suite_context($files; $suite):
  ($suite.globs // []) as $globs
  | ($suite.excludes // []) as $excludes
  | ($suite.root // "") as $root
  | (if $root == "" then []
     else $files | map(select(covers($root; .))) | matching($globs; $excludes)
     end) as $candidates
  | ($globs | glob_suffixes) as $suffixes
  | { globs: $globs,
      excludes: $excludes,
      discovery: ($suite.discovery // []),
      by_stem: (reduce $candidates[] as $candidate ({};
                  .[$candidate | candidate_stem($suffixes)] += [$candidate])) };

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
| ($area_files | map_values(map(source_stem) | unique)) as $area_stems
| (reduce ($areas | keys_unsorted[]) as $area ({}; .[$area] = {})) as $empty
| reduce ($suites | to_entries[]) as $suite ($empty;
    suite_context($files; $suite.value) as $ctx
    | reduce ($areas | keys_unsorted[]) as $area (.;
        .[$area][$suite.key] = derived($ctx;
                                       $area_files[$area] // [];
                                       $area_stems[$area] // [];
                                       $runner[$area][$suite.key] // [])))
