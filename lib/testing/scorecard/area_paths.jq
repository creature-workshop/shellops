# Every area's declared source paths, one "<area>\t<path>" line per pair
# (raw output). The missing-path check reads these once and existence-tests
# them with the shell's builtin [ -e ], so the whole audit costs one jq run.
#
# Input: the areas object (from areas__compute_areas).

to_entries[]
| .key as $area
| (.value.paths // [])[]
| [$area, .]
| @tsv
