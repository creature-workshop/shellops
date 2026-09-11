# The criteria map a filter takes, from criteria carrying their column
# index: each index to the condition the criterion's one test names, or
# to the values it hides.
include "condition";

def criterion:
  if has("hide") then {hiddenValues: (.hide | map(tostring))}
  else {condition: condition}
  end;

map({key: (.index | tostring), value: criterion}) | from_entries
