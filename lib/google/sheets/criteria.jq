# The criteria map a filter takes, from criteria carrying their column
# index: each index to the condition the criterion's one test names, or
# to the values it hides. A criterion naming no test is an error.
def condition:
  if has("equals") then {type: "TEXT_EQ", values: [{userEnteredValue: (.equals | tostring)}]}
  elif has("contains") then {type: "TEXT_CONTAINS", values: [{userEnteredValue: (.contains | tostring)}]}
  elif has("greater_than") then {type: "NUMBER_GREATER", values: [{userEnteredValue: (.greater_than | tostring)}]}
  elif has("less_than") then {type: "NUMBER_LESS", values: [{userEnteredValue: (.less_than | tostring)}]}
  elif has("not_empty") then {type: "NOT_BLANK"}
  elif has("empty") then {type: "BLANK"}
  else error("a criterion names no test: " + tostring)
  end;

def criterion:
  if has("hide") then {hiddenValues: (.hide | map(tostring))}
  else {condition: condition}
  end;

map({key: (.index | tostring), value: criterion}) | from_entries
