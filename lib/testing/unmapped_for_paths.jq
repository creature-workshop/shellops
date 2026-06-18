# Changed files that belong to no area -- the inverse of areas_for_paths. Drives
# the area/new fallback: a diff with unmapped files is touching code the testmap
# does not cover, so the reconcile flags it for the full suite rather than
# silently selecting nothing for it.
#
#   input            the flat {<dotted-name>: <area>} map (from compute_areas)
#   --argjson changed [<file>, ...]  the changed files, repo-relative

# True when one of an area's source paths equals $file or is a directory prefix.
def path_covers($area; $file):
  any(($area.paths // [])[];
    . as $path | $file == $path or ($file | startswith($path + "/")));

# True when $file is one of an area's declared tests.
def test_covers($area; $file):
  [ ($area.tests // {}) | .[][]? ] | index($file) != null;

# True when some area covers $file by source path or as a declared test.
def mapped($areas; $file):
  any($areas | to_entries[]; path_covers(.value; $file) or test_covers(.value; $file));

. as $areas
| [ $changed[] | select(mapped($areas; .) | not) ]
