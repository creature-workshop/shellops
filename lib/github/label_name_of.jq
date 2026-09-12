# The name of the label whose id is $id, from the labels the repository
# lists; empty when none has it.

def carries_id:
  select((.id | tostring) == $id);

def names:
  [.[] | carries_id | .name];

names | first // ""
