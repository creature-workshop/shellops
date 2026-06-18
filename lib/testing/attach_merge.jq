# Merges filesystem-derived tests into the areas map in a single jq pass: the
# per-area, per-suite union of explicit and derived tests, written back per area.
#
#   input:     the areas map (each area {paths, tests?, full_suite, ...}).
#   $derived:  {<area>: {<suite>: [files]}} -- the discovery results, found in the
#              shell (the filesystem part stays there; only the assembly is here).
#
# Each area's .tests becomes the per-suite union of its explicit tests and the
# derived files (sorted/unique), dropping suites whose union is empty. Suites the
# area declared explicitly but that aren't in the derived map pass through. Suite
# order follows the explicit tests first, then any new derived suites.

include "structs";

# An area's declared tests as a suite-keyed object (a non-object .tests -> {}).
def explicit_tests:
  if (.tests | type) == "object" then .tests else {} end;

# The keys of $a then $b, de-duplicated with first-seen order preserved.
def ordered_key_union($a; $b):
  reduce (($a | keys_unsorted[]), ($b | keys_unsorted[])) as $k ([];
    if any(.[]; . == $k) then . else . + [$k] end);

# An area's resolved per-suite tests: for each suite present in $explicit or
# $derived, the sorted/unique union of both sides, dropping empty unions.
def merged_suite_tests($explicit; $derived):
  reduce ordered_key_union($explicit; $derived)[] as $suite ({};
    (($explicit[$suite] // []) + ($derived[$suite] // []) | unique) as $union
    | if ($union | length) > 0 then . + { ($suite): $union } else . end);

. as $areas
| reduce ($areas | keys_unsorted[]) as $name ({};
    ($areas[$name]) as $area
    | . + { ($name): ($area + { tests: merged_suite_tests($area | explicit_tests; $derived[$name] // {}) }) }
  )
