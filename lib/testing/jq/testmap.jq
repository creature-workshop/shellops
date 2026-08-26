# testmap.jq -- the area half of the testmap rule: when does an area's declared
# source coverage claim a file?
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be): the
# labeler (unmapped_for_paths) and the scorecard (unmapped_files) both ask it,
# and asking it in one place is what keeps their answers the same. The path
# arithmetic underneath assumes an OS rather than a data structure, so it is the
# lib/path module's, not structs'.
#
# Reached the same way as structs.jq: the @jq runner is given `-L <this dir>`
# alongside the structs and path lib dirs, so an external filter can
# `include "testmap"`.

include "path";

# True when any of an area's source paths covers $file.
def area_covers($area; $file):
  $file | covered_by($area.paths);
