# undeclared_dirs.jq -- directories under a grouping area's source through
# which tracked files fall to the grouper itself.
#
# Input: the manifest `areas` object (see schema/testmap.schema.json).
# Args:  --argjson files [<file>, ...]   the tracked tree, repo-relative
#
# A grouping area is one with declared children (a dotted name beneath it). Its
# source is a level the tree has subdivided, so a file there that resolves to
# the grouper rather than to a child is in a module the tree has not declared,
# and a change to it widens to whatever the grouper runs. The finding is the
# directory directly under the source that holds such a file. A bare file
# directly under the source is not reported; it belongs to the grouper. A
# directory whose files all resolve to deeper areas is not reported either,
# since nothing falls through it. A leaf area's internal directories are its
# own layout: the check starts when an area declares its first child. A
# virtual grouper has no source and nothing to scan.
#
# Which area a file resolves to is source_area, the rule the resolver selects
# by, so this check and the selection cannot place a file differently. Judged
# against the tracked file list, so an empty or untracked directory does not
# count. Findings are {area, path}, sorted. The report is advisory: the ready
# verdict does not read it.

include "testing";

# The grouping areas: every dotted name's parent, since a name is a grouper
# exactly when some area is declared beneath it.
def groupers($areas):
  [ $areas | keys[] | select(contains(".")) | sub("\\.[^.]*$"; "") ] | unique;

# Whether $area is one of the grouping areas.
def is_grouper($groupers; $area):
  any($groupers[]; . == $area);

# The source path of $area that covers $file.
def owning_path($areas; $area; $file):
  first($areas[$area].paths[] | select(covers(.; $file)));

# The directory directly under $source that holds $file, or nothing when $file
# sits directly in $source.
def child_dir($source; $file):
  ($file | ltrimstr($source + "/")) as $rest
  | select($rest | contains("/"))
  | $source + "/" + ($rest | split("/")[0]);

# One tracked file's finding: the directory it falls through to its grouping
# area, or nothing when its area is a leaf, when no area covers it, or when it
# sits directly in the source.
def finding($areas; $groupers; $file):
  source_area($areas; $file)[] as $area
  | select(is_grouper($groupers; $area))
  | owning_path($areas; $area; $file) as $source
  | { area: $area, path: child_dir($source; $file) };

# Every tracked file's finding, over the areas.
def findings:
  groupers(.) as $groupers
  | . as $areas
  | [ $files[] | finding($areas; $groupers; .) ];

findings | unique
