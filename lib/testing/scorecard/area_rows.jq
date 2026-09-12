# Per-area scorecard rows, built in a single jq pass.
#
# Input: the attached areas (dotted name -> {paths, tests, inert, full_suite, ...}).
# Output: a row per area -- {name, paths, tests: {suite: count}, total, inert,
# full_suite}. `tests` normalizes to a suite-keyed object (non-objects become
# {}), matching testing_normalize_tests.

include "structs";
include "testing";

# One scorecard row for an area entry ({key: <dotted name>, value: <area>}): its
# name, source paths, per-suite test counts, the total across suites, whether it
# is declared no-code, and whether it runs the full suite.
def area_row:
  .key as $name
  | .value as $area
  | ($area | normalized_tests) as $tests
  | { name: $name,
      paths: ($area.paths // []),
      tests: ($tests | map_values(length)),
      total: ([$tests[] | length] | add // 0),
      inert: ($area.inert // false),
      full_suite: ($area.full_suite // false) };

[ to_entries[] | area_row ]
