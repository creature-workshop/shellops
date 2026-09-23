# Unions every transitive importer's tests onto the area it loads from, in a
# single jq pass, so a change to a module runs the tests of whatever depends
# on it while the manifest only ever names a module's own tests.
#
#   input:   the areas map with each area's own tests attached (attach_merge.jq)
#   $edges:  [{from, to}, ...] -- the import graph over the tracked files,
#            project-relative (testing__imports__import_edges)
#
# An area's importers are every area that reaches it over the area edges the
# library reads off the file edges (area_edges), however many hops away, so
# a chain through a full-suite area still carries its far end's tests. Each
# area's .tests gains the per-suite union of its importers' own tests, and
# .importer_tests counts the files that added. An area that runs the full
# suite is left as it is: a change there runs everything already.

include "testing";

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
| direct_importers(area_edges($areas; $edges)) as $direct
| with_entries(
    .key as $name
    | (.value | normalized_tests) as $own
    | with_importers($areas; $direct; $name; $own) as $tests
    | .value += { tests: $tests, importer_tests: (($tests | total) - ($own | total)) })
