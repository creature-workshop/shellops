# testmap.jq -- the area half of the testmap rule: when does an area's declared
# source coverage claim a file?
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be): the
# labeler (unmapped_for_paths) and the scorecard (unmapped_files) both ask it,
# and had drifted apart doing so; asking it in one place is what holds them
# together. The path arithmetic underneath belongs to no one domain and lives
# in path.jq.
#
# Reached the same way as structs.jq: the @jq runner is given `-L <this dir>`
# alongside the structs lib dir, so an external filter can `include "testmap"`.

include "path";

# True when any of an area's source paths covers $file.
def area_covers($area; $file):
  $file | covered_by($area.paths);
