# The run-time trees of a lock's dependencies section: the map under
# imports, or, for a lock written before that map existed, the run-time
# entries of its git map without their scope. The empty map when the
# section records neither.

if has("imports") then
  .imports
else
  (.git // {})
  | with_entries(select(.value.scope == "run-time"))
  | map_values(del(.scope))
end
