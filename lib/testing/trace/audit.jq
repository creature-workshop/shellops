# audit.jq -- the reads the static selection does not answer for: every
# (test, file) pair the trace map holds where a change to the file would not
# select the test, grouped by file.
#
#   input:   the trace map (schema/testing-trace.schema.json)
#   $areas:  the attached areas (dotted name -> {paths, tests, inert,
#            full_suite}), every area's tests filled in the way selection
#            fills them, importers included
#
# A change to a file selects the tests of the area its source falls under
# (the most specific one, as the resolver places it), or of every area that
# lists it as a test. The pair is answered for when one of those areas runs
# the full suite, or is untested and so widens the run, and when the file
# falls under no area at all, since dispatch reads an edit there as mapping
# drift and runs everything. It is a finding when the areas select and the
# test is not among what they select. The finding names the area the file
# falls under, so the fix has an address.
#
#   [{"file": ".envrc", "area": "repo.envrc", "tests": ["test/a.bats"]}]

include "testing";

# Every area whose declared tests include $file.
def test_areas($areas; $file):
  [ $areas
    | to_entries[]
    | select([ (.value.tests // {}) | .[][]? ] | index($file))
    | .key
  ];

# The areas a change to $file selects for: its source area, else the areas
# that own it as a test.
def areas_of($areas; $file):
  source_area($areas; $file) as $src
  | if ($src | length) > 0 then $src else test_areas($areas; $file) end;

# Whether an area's selection is everything: it runs the full suite, or it
# is code no test speaks for, which widens the run.
def widens($area):
  ($area.full_suite // false)
  or ((($area.inert // false) | not) and (([ ($area.tests // {}) | .[][]? ] | length) == 0));

# Whether a change to a file whose areas are $names selects $test in $suite:
# always, for a file no area covers, since dispatch widens on it.
def selects($areas; $names; $suite; $test):
  $names == []
  or any($names[]; . as $name | $areas[$name] | widens(.) or ((.tests // {})[$suite] // [] | index($test)) != null);

# One (suite, test, file) triple as a finding line, or nothing when the
# static selection answers for it.
def gap($areas; $suite; $test; $file):
  areas_of($areas; $file) as $names
  | select(selects($areas; $names; $suite; $test) | not)
  | { file: $file, area: $names[0], test: $test };

. as $map
| [ $map.suites | to_entries[]
    | .key as $suite
    | .value.tests | to_entries[]
    | .key as $test
    | .value.reads[]
    | gap($areas; $suite; $test; .) ]
| group_by(.file)
| map({ file: .[0].file, area: .[0].area, tests: (map(.test) | unique) })
| sort_by(.file)
