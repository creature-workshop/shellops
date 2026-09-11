# Tests an importing area attaches that the area it loads from does not, as
# an array of {area, importer, tests} findings, one per pair of areas: for
# every edge "A loads B" whose ends sit in different source areas, every test
# attached to A's area must be attached to B's, unless B's area runs the full
# suite. A change to B then runs A's tests, which is what the testmap
# convention promises and what selection relies on. The finding sits on B's
# area, the one that has to list the tests, and names A and the tests it is
# missing.
#
# Input: the attached areas (every .tests filled in).
# Args:  --argjson edges [{from, to}, ...]   the import graph, project-relative
#
# Direct edges only: hop by hop, the rule over A -> B and B -> C already
# covers A -> C. An edge whose end no area's source covers contributes
# nothing, so a load of a file outside the project -- a consumer's
# shell/.ops -- never reads as a gap.

include "testing";

# Every test attached to an area, across its suites.
def attached_tests:
  normalized_tests | [ .[][] ] | unique;

# The source area of each file the edges name, looked up once per file
# (null for a file no area's source covers).
def area_of_file($areas):
  reduce ([ $edges[] | .from, .to ] | unique)[] as $file ({};
    .[$file] = (source_area($areas; $file) | .[0]));

# The pairs of areas the edges join, importer to area, each once.
def area_pairs($by_file):
  [ $edges[] | { importer: $by_file[.from], area: $by_file[.to] } ]
  | map(select(.importer != null and .area != null and .importer != .area))
  | unique;

# The tests the importer attaches that the area does not, empty when the
# area runs the full suite.
def unlisted($areas; $importer; $area):
  if $areas[$area].full_suite // false then []
  else
    ($areas[$area] | attached_tests) as $listed
    | ($areas[$importer] | attached_tests)
    | map(select(. as $test | $listed | index($test) | not))
  end;

. as $areas
| area_of_file($areas) as $by_file
| [ area_pairs($by_file)[]
    | { area, importer, tests: unlisted($areas; .importer; .area) }
    | select(.tests != [])
  ]
| sort_by(.area, .importer)
