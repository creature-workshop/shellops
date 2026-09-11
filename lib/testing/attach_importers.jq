# Unions every transitive importer's tests onto the area it loads from, in a
# single jq pass, so a change to a module runs the tests of whatever depends
# on it while the manifest only ever names a module's own tests.
#
#   input:   the areas map with each area's own tests attached (attach_merge.jq)
#   $edges:  [{from, to}, ...] -- the import graph over the tracked files,
#            project-relative (testing_import_edges)
#
# A file edge becomes an area edge through the most-specific-area rule the
# resolver selects by (source_area); an edge whose end no area's source
# covers, or that stays inside one area, joins nothing. An area's importers
# are every area that reaches it over those edges, however many hops away, so
# a chain through a full-suite area still carries its far end's tests. Each
# area's .tests gains the per-suite union of its importers' own tests, and
# .importer_tests counts the files that added. An area that runs the full
# suite is left as it is: a change there runs everything already.

include "testing";

# The source area of each file the edges name, looked up once per file (null
# for a file no area's source covers).
def area_of_file($areas):
  reduce ([ $edges[] | .from, .to ] | unique)[] as $file ({};
    .[$file] = (source_area($areas; $file) | .[0]));

# The distinct importer -> imported area pairs the file edges make.
def area_edges($areas):
  area_of_file($areas) as $by_file
  | [ $edges[]
      | { from: $by_file[.from], to: $by_file[.to] }
      | select(.from != null and .to != null and .from != .to) ]
  | unique;

# Each area's direct importers: {<area>: [<importer>, ...]}.
def direct_importers($pairs):
  reduce $pairs[] as $edge ({}; .[$edge.to] += [$edge.from]);

# Every area that reaches one of $seen over the importer map, $seen included.
def reach($direct; $seen):
  ([ $seen[] | $direct[.][]? ] | unique) as $next
  | ($next - $seen) as $new
  | if $new == [] then $seen else reach($direct; ($seen + $new | unique)) end;

# The areas whose tests a change to $area must run: its transitive importers.
def importers($direct; $area):
  reach($direct; [$area]) - [$area];

# A suite-keyed tests object as the per-suite union with $other's.
def union_tests($other):
  reduce ($other | keys_unsorted[]) as $suite (.;
    .[$suite] = ((.[$suite] // []) + $other[$suite] | unique));

# The number of files across a suite-keyed tests object.
def total:
  [ .[][] ] | length;

# An area's tests once its importers' are unioned in, or its own when it
# runs the full suite.
def with_importers($areas; $direct; $name; $own):
  if $areas[$name].full_suite // false then $own
  else
    reduce importers($direct; $name)[] as $importer ($own;
      union_tests($areas[$importer] | normalized_tests))
  end;

. as $areas
| direct_importers(area_edges($areas)) as $direct
| with_entries(
    .key as $name
    | (.value | normalized_tests) as $own
    | with_importers($areas; $direct; $name; $own) as $tests
    | .value += { tests: $tests, importer_tests: (($tests | total) - ($own | total)) })
