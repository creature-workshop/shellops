# Every area's declared source paths, keyed by area: {<area>: [<path>, ...]}.
# The batch discovery role takes this map, so the resolver can pass every
# area's paths to a runner in one call.
#
# Input: the areas map (each area {paths, ...}).

map_values(.paths // [])
