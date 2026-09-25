# The tests the run selects: the union of every active selection's tests,
# per suite and de-duplicated, with the structs merge module so array-union
# has one source of truth. When an active ground_truth selection claims
# every changed file, the priors' tests are left out where a ground truth
# knows them: a test no ground truth holds an entry for is unknown to the
# ground truths, and stays as the priors selected it. A ground truth that
# names no known set knows every test.
#
#   input:          the selections ([{id, confidence, mode, tests, claimed, unclaimed, known?}])
#   $changed:       the changed files
#   $prior:         the confidence word of a prior
#   $ground_truth:  the confidence word of a ground truth
#   $shadow:        the mode word of a selector composed into nothing

include "merge";

def active:
  map(select(.mode != $shadow));

def ground_truths:
  map(select(.confidence == $ground_truth));

# Whether every changed file is claimed by an active ground_truth selection.
# A run that names no changed files, one selected by area alone, settles
# nothing: there is no file for a ground truth to have claimed.
def settled:
  ([ ground_truths[] | .claimed[] ] | unique) as $claimed
  | ($changed | length) > 0
    and all($changed[]; . as $file | $claimed | index($file) != null);

# The tests the ground truths know between them, per suite, or null when
# one of them names no known set and so knows every test.
def known:
  ground_truths
  | if any(.[]; has("known") | not) then null
    else reduce (.[] | .known) as $known ({};
           merge_with(.; $known; {arrays: "union"}; "shallow"))
    end;

# A prior's selection with the tests the ground truths know taken out, or
# nothing when they know every test.
def unknown_to($known):
  if $known == null then empty
  else .tests |= with_entries(.value -= ($known[.key] // []))
  end;

def composed:
  active
  | if settled
    then known as $known
         | map(if .confidence == $prior then unknown_to($known) else . end)
    else .
    end;

def union:
  reduce (composed[] | .tests // {}) as $tests ({};
    merge_with(.; $tests; {arrays: "union"}; "shallow"))
  | with_entries(select((.value | length) > 0));

union
