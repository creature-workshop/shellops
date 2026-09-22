# widened_by.jq -- the full_suite areas a review reached, each with the changed
# files that resolved to it.
#
# Input: the flat {<dotted-name>: <area>} map (from areas__compute_areas), every area,
#        so a file resolves to its single most specific one.
# Args:  --argjson picked  {<dotted-name>: <area>}  the impacted areas
#        --argjson changed [<file>, ...]            the review's changed files
#
# An impacted area tagged full_suite widens the run to everything. Naming the
# areas and the files that put the review in them makes a widened run say what
# would narrow it: an area for the file's directory, or the tag dropped. A
# picked area no changed file resolves to (a label a human added) is still
# named, with no files. Which area a file resolves to is source_area, the rule
# the resolver selects by.
#
#   widened_by  ->  [{"area": "lib", "files": ["lib/log/api.sh"]}]

include "testing";

# The picked areas tagged full_suite, by name, sorted.
def full_suite_names($picked):
  [ $picked | to_entries[] | select(.value.full_suite == true) | .key ] | sort;

# The accumulator with $file filed under the area it resolves to, or unchanged
# when no area covers it.
def filed($areas; $file):
  source_area($areas; $file) as $owner
  | if $owner == [] then . else .[$owner[0]] += [$file] end;

# The changed files grouped by the area each resolves to.
def files_by_owner($areas; $changed):
  reduce $changed[] as $file ({}; filed($areas; $file));

# One full_suite area's entry: its name and the files it owns, sorted.
def widened($owned):
  { area: ., files: ($owned[.] // [] | sort) };

# Every picked full_suite area's entry, over the files grouped by owner.
def widened_areas:
  files_by_owner(.; $changed) as $owned
  | [ full_suite_names($picked)[] | widened($owned) ];

widened_areas
