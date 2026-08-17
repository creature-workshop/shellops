# The files at or under a set of paths that match a suite's patterns.
#
#   input:      the candidate files -- a $PROJ-relative path array.
#   $paths:     the paths to look under; each may be a directory or a file.
#   $globs:     the patterns a basename must match.
#   $excludes:  the patterns a basename must not match.
#
# Yields the sorted, unique matches.

include "testmap";
include "discovery";

# True when any of $paths equals the input path or is a directory prefix of it.
def under($paths):
  . as $file | any($paths[]; covers(.; $file));

[ .[] | select(discoverable) | select(under($paths)) ]
| matching($globs; $excludes)
| unique
