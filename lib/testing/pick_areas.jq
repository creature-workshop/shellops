# Keeps only the named areas from a flat area map, dropping every entry whose
# dotted name is not in $names. Lets a caller scope expensive per-area work
# (e.g. test discovery) to just the areas it cares about.
#
#   input            the flat {<dotted-name>: <area>} map (from areas__compute_areas)
#   --argjson names  [<dotted-name>, ...]  the area names to keep
with_entries(select(.key as $k | $names | index($k)))
