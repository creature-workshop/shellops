# Google's BooleanCondition for the one test a criterion or a rule
# names: a custom formula, a text test, a number test, or a blank test.
# A struct naming no test is an error.
def condition:
  if has("formula") then {type: "CUSTOM_FORMULA", values: [{userEnteredValue: .formula}]}
  elif has("equals") then {type: "TEXT_EQ", values: [{userEnteredValue: (.equals | tostring)}]}
  elif has("contains") then {type: "TEXT_CONTAINS", values: [{userEnteredValue: (.contains | tostring)}]}
  elif has("greater_than") then {type: "NUMBER_GREATER", values: [{userEnteredValue: (.greater_than | tostring)}]}
  elif has("less_than") then {type: "NUMBER_LESS", values: [{userEnteredValue: (.less_than | tostring)}]}
  elif has("not_empty") then {type: "NOT_BLANK"}
  elif has("empty") then {type: "BLANK"}
  else error("names no test: " + tostring)
  end;
