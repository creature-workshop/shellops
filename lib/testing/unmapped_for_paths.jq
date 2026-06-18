# Changed files that belong to no area -- the inverse of areas_for_paths. Drives
# the area/new fallback: a diff with unmapped files is touching code the testmap
# does not cover, so the reconcile flags it for the full suite rather than
# silently selecting nothing for it.
#
#   input            the flat {<dotted-name>: <area>} map (from compute_areas)
#   --argjson changed [<file>, ...]  the changed files, repo-relative

# True when some area's path equals $file or is a directory prefix of it.
def mapped($areas; $file):
  any($areas | to_entries[];
    (.value.paths // [])[] as $path
    | $file == $path or ($file | startswith($path + "/")));

. as $areas
| [ $changed[] | select(mapped($areas; .) | not) ]
