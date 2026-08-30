# The files matching a suite's patterns under each area's paths, for every
# area in one pass.
#
#   input:      the candidate files -- a $PROJ-relative path array.
#   $areas:     {<area>: [<path>, ...]} -- the paths to look under.
#   $globs:     the patterns a basename must match.
#   $excludes:  the patterns a basename must not match.
#
# Yields {<area>: [<file>, ...]}, sorted and unique per area; areas whose
# paths match nothing are absent. The by-area form of glob_files.jq.

include "path";
include "discovery";

[ .[] | select(discoverable) ]
| matching($globs; $excludes)
| files_by_area($areas)
| map_values(unique)
