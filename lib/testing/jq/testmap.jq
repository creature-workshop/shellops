# testmap.jq -- the area half of the testmap rule: when does an area's declared
# source coverage claim a file?
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be): the
# labeler (unmapped_for_paths) and the scorecard (unmapped_files) both ask it,
# and asking it in one place is what keeps their answers the same. The path
# arithmetic underneath assumes an OS rather than a data structure, so it is
# path.jq's, not structs'.
#
# Reached the same way as structs.jq: the @jq runner is given `-L <this dir>`
# alongside the structs and path lib dirs, so an external filter can
# `include "testmap"`.

include "path";

# True when any of an area's source paths covers $file.
def area_covers($area; $file):
  $file | covered_by($area.paths);

# An area value's tests as a suite-keyed object (a missing or non-object
# .tests -> {}), the same normalization testing_normalize_tests applies in
# shell. The scorecard's row counts and its dead-entry audit both read
# entries through this, so they cannot disagree on what an area declares.
def normalized_tests:
  if (.tests | type) == "object" then .tests else {} end;
