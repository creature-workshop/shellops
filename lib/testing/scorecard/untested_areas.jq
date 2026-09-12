# untested_areas.jq -- the rows whose area is code the mapping cannot speak
# for: no test attached, not declared inert, not a full-suite area (which runs
# everything regardless), and not a virtual grouping (which owns no path a
# change could land in). Their names, sorted.
#
#   input: the area rows (array)

# Whether a row is worth reporting as untested.
def untested:
  (.total // 0) == 0
  and ((.inert // false) | not)
  and ((.full_suite // false) | not)
  and ((.paths // []) != []);

[ .[] | select(untested) | .name ]
| sort
