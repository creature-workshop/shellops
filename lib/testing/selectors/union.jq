# The union of every selection's tests, per suite and de-duplicated, with
# the structs merge module so array-union has one source of truth.
#
#   input: the selections ([{id, confidence, tests, claimed, unclaimed}])

include "merge";

def union:
  reduce (.[] | .tests // {}) as $tests ({};
    merge_with(.; $tests; {arrays: "union"}; "shallow"))
  | with_entries(select((.value | length) > 0));

union
