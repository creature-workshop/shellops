# Per-suite union of the named areas' test files.
#
# Input: the manifest `areas` object (see schema/testmap.schema.json),
#        with each area's per-suite tests filled in by testing__attach_tests.
# Args:  --argjson names [<area>, ...]

include "array";
include "merge";

# Per-suite union of the named areas' .tests, folded with the structs merge
# module (array-union, shallow) so array-union has a single source of truth.
def union_named_tests($areas; $names):
  reduce ($names[]) as $n (
    {};
    merge_with(.; ($areas[$n].tests // {}); {arrays:"union"}; "shallow")
  );

# Drops suites whose unioned file list is empty.
def drop_empty_suites:
  with_entries(select((.value | length) > 0));

union_named_tests(.; $names)
| drop_empty_suites
