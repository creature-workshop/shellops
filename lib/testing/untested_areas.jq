# untested_areas.jq -- the names of the areas in an attached map that are
# neither declared inert nor attached to any test, sorted. Such an area is
# code the mapping cannot speak for: a change under it selects nothing, which
# proves nothing.
#
#   input: the attached areas ({<dotted name>: {tests, inert, ...}})
#
#   {"docs": {"tests": {}, "inert": true}, "builtins": {"tests": {}, "inert": false}}
#   ->  ["builtins"]

# Whether an area is declared no-code.
def inert:
  .inert // false;

# Whether an area has no test attached in any suite.
def untested:
  ((.tests // {}) | map_values(select(length > 0))) == {};

[ to_entries[] | select(.value | (inert | not) and untested) | .key ]
| sort
