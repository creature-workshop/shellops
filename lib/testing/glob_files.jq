# The files at or under a set of paths that match a suite's patterns.
#
#   input:      the candidate files -- a $PROJ-relative path array.
#   $paths:     the paths to look under; each may be a directory or a file.
#   $globs:     the patterns a basename must match.
#   $excludes:  the patterns a basename must not match.
#
# Yields the sorted, unique matches.

include "path";
include "discovery";

[ .[] | select(discoverable) | select(covered_by($paths)) ]
| matching($globs; $excludes)
| unique
