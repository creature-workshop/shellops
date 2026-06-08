# Per-suite union of the named areas' test files.
#
# Input: the manifest `areas` object (see schema/manifest.optional.schema.json),
#        with each area's per-suite tests filled in by testing_attach_tests.
# Args:  --argjson names [<area>, ...]
#
# Folds the named areas' .tests objects with the structs merge module's
# merge_with def (array-union strategy, shallow depth), then drops empty suites.
# Single jq pass, single source of array-union truth.

include "structs";

. as $areas
| reduce ($names[]) as $n (
    {};
    merge_with(.; ($areas[$n].tests // {}); {arrays:"union"}; "shallow")
  )
| with_entries(select((.value | length) > 0))
