# testmap.jq -- the shared area-coverage predicate for the testmap sidecars.
#
# DEFS-ONLY (see lib/structs/jq/structs.jq for why a library must be): the
# resolver (areas_for_paths), the labeler (unmapped_for_paths), and the
# scorecard (unmapped_files) all decide whether an area's source path covers a
# file by the same rule -- the path equals the file or is a directory prefix of
# it. Defining that rule once here, and once only, is the single source of truth
# the three consumers `include "testmap"` so they cannot drift (they had).
#
# Reached the same way as structs.jq: the @jq runner is given `-L <this dir>`
# alongside the structs lib dir, so an external filter can `include "testmap"`.

# True when $path equals $file or is a directory prefix of it.
def covers($path; $file):
  $file == $path or ($file | startswith($path + "/"));

# The same rule read backwards: every value a path must equal for `covers` to
# hold of the input file -- each of its ancestor directories, then the file
# itself. A consumer with many files and an index of declared paths inverts the
# match this way instead of testing every path against every file, so the two
# forms have to agree and live together.
def ancestors:
  split("/") as $parts
  | [ range(1; ($parts | length) + 1) | $parts[0:.] | join("/") ];

# True when any of an area's source paths covers $file.
def area_covers($area; $file):
  any(($area.paths // [])[]; covers(.; $file));
