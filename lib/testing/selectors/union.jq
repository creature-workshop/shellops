# The tests the run selects: the union of every active selection's tests,
# per suite and de-duplicated, with the structs merge module so array-union
# has one source of truth. When an active ground_truth selection claims
# every changed file, the priors are left out: the ground truth is the whole
# answer.
#
#   input:          the selections ([{id, confidence, mode, tests, claimed, unclaimed}])
#   $changed:       the changed files
#   $prior:         the confidence word of a prior
#   $ground_truth:  the confidence word of a ground truth
#   $shadow:        the mode word of a selector composed into nothing

include "merge";

def active:
  map(select(.mode != $shadow));

# Whether every changed file is claimed by an active ground_truth selection.
# A run that names no changed files, one selected by area alone, settles
# nothing: there is no file for a ground truth to have claimed.
def settled:
  ([ .[] | select(.confidence == $ground_truth) | .claimed[] ] | unique) as $claimed
  | ($changed | length) > 0
    and all($changed[]; . as $file | $claimed | index($file) != null);

def composed:
  active
  | if settled then map(select(.confidence != $prior)) else . end;

def union:
  reduce (composed[] | .tests // {}) as $tests ({};
    merge_with(.; $tests; {arrays: "union"}; "shallow"))
  | with_entries(select((.value | length) > 0));

union
