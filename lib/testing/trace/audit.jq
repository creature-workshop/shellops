# audit.jq -- the reads the static selection does not answer for: every
# (test, file) pair in the trace map where a change to the file would not
# select the test, grouped by file and naming the area the file falls under.
#
#   input:   two documents, a blank line between them: the trace map
#            (schema/testing-trace.schema.json), then the attached areas,
#            every area's tests filled the way selection fills them,
#            importers included
#
# A pair is answered for when one of the file's areas runs the full suite or
# is untested and so widens the run, or when no area covers the file, since
# dispatch reads an edit there as mapping drift.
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

# Every (suite, test, file) triple the map holds, as a gap or nothing.
def gaps($areas):
  [ .suites | to_entries[]
    | .key as $suite
    | .value.tests | to_entries[]
    | .key as $test
    | .value.reads[]
    | gap($areas; $suite; $test; .) ];

# The gaps grouped by file, each with the tests that read it.
def by_file:
  group_by(.file)
  | map({ file: .[0].file, area: .[0].area, tests: (map(.test) | unique) })
  | sort_by(.file);

input as $areas
| gaps($areas)
| by_file
