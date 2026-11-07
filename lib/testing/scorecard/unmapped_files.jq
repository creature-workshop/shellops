# Tracked source files no area covers, plus a top-level rollup.
#
# Input: two documents, a blank line between them: the manifest `areas` object (see
#        schema/testmap.schema.json), then the tracked tree, repo-relative
#        ([<file>, ...]).
# Args:  --argjson suites {<suite>: {...}}  the effective suites
#
# A file is unmapped when no area's source path covers it AND it does not live
# under a suite root. Test trees are deliberately excluded from the universe:
# whether each test is attached to an area is the orphan check's job (api.sh),
# not this one, so neither a test nor its fixtures ever reads as unmapped source.
# This is the choice OPS-298 left open -- scope the universe to non-test files
# rather than make the predicate test-aware -- so the scorecard agrees with the
# resolver (an attached test is never "unmapped") without double-reporting an
# unattached test as both unmapped and orphan. top_level counts the unmapped by
# first path segment so the report points at directories, not file-by-file noise.

include "testing";

# True when some area's source path covers $file.
def is_mapped($areas; $file):
  any($areas | to_entries[]; area_covers(.value; $file));

# The suite roots -- the test trees the orphan check owns. A suite that selects
# by manifest rather than a directory (e.g. cargo) has no root and adds none.
def suite_roots($suites):
  [ $suites[] | .root // empty ];

# The first path segment: "test/foo.bats" -> "test", "README.md" -> "README.md".
def top_segment: split("/")[0];

input as $files
| suite_roots($suites) as $roots
| . as $areas
| [ $files[]
    | select(covered_by($roots) | not)
    | select(is_mapped($areas; .) | not)
  ]
| sort
| { files: .,
    top_level: (reduce .[] as $file ({}; .[$file | top_segment] += 1)) }
