# Per-area scorecard rows, built in a single jq pass.
#
# Input: the attached areas (dotted name -> {paths, tests, full_suite, ...}).
# Output: a row per area -- {name, paths, tests: {suite: count}, total, full_suite}.
# `tests` normalizes to a suite-keyed object (non-objects become {}), matching
# testing_normalize_tests.

include "structs";

# An area's tests as a suite-keyed object (a non-object .tests -> {}), matching
# the shell testing_normalize_tests.
def normalized_tests:
  if (.tests | type) == "object" then .tests else {} end;

# One scorecard row for an area entry ({key: <dotted name>, value: <area>}): its
# name, source paths, per-suite test counts, the total across suites, and whether
# it runs the full suite.
def area_row:
  .key as $name
  | .value as $area
  | ($area | normalized_tests) as $tests
  | { name: $name,
      paths: ($area.paths // []),
      tests: ($tests | map_values(length)),
      total: ([$tests[] | length] | add // 0),
      full_suite: ($area.full_suite // false) };

[ to_entries[] | area_row ]
