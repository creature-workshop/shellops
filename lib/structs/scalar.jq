# Coerces a value to a single scalar string: arrays -> first element,
# strings -> as-is, null/missing -> "", anything else -> stringified.
if type == "array" then .[0] // ""
elif type == "string" then .
elif . == null then ""
else tostring
end
