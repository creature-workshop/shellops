# Filename discovery, resolved in a single pass -- one jq invocation rather than a
# fork per source/candidate file (which is O(areas x files) and dominated CI).
#
#   input:     the candidate test files -- a $PROJ-relative path array, already
#              glob-matched under the suite root and exclude-filtered.
#   $sources:  the area's source files -- a path array; only basenames matter.
#   $globs:    the suite's globs (e.g. ["*.bats"]).
#
# Keeps each candidate whose stem matches a source-file stem.

# A path's basename -- everything after the last slash.
def basename:
  sub(".*/"; "");

# A source file's stem: its basename minus the final extension
# (lib/string/api.sh -> api).
def source_stem:
  basename | sub("\\.[^.]*$"; "");

# A candidate's stem: its basename minus the first glob suffix it ends with,
# where a glob's suffix is the pattern minus its leading "*" (string.api.bats
# with *.bats -> string.api).
def candidate_stem($suffixes):
  basename as $b
  | ([$suffixes[] | select(. as $s | $b | endswith($s))][0] // "") as $suf
  | $b | rtrimstr($suf);

# The candidates whose stem matches one of the source stems.
def matching_candidates($stems; $suffixes):
  map(select(candidate_stem($suffixes) as $stem | ($stems | index($stem)) != null));

($sources | map(source_stem) | unique) as $stems
| ($globs | map(sub("^\\*"; ""))) as $suffixes
| matching_candidates($stems; $suffixes)
