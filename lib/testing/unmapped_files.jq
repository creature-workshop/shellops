# Tracked files no area covers, plus a top-level rollup.
#
# Input: the manifest `areas` object (see schema/manifest.optional.schema.json).
# Args:  --argjson files [<file>, ...]
#
# Matching mirrors areas_for_paths.jq: a file belongs to an area when an area
# path equals the file or is a directory prefix of it. Files matching no area
# form the unmapped set; top_level counts them by first path segment so the
# report points at directories rather than file-by-file noise.

def is_mapped($areas; $file):
  [ $areas
    | to_entries[]
    | (.value.paths // [])[] as $path
    | select($file == $path or ($file | startswith($path + "/")))
  ]
  | length > 0;

. as $areas
| [ $files[] | select(is_mapped($areas; .) | not) ]
| sort
| { files: .,
    top_level: (group_by(split("/")[0])
                | map({key: (.[0] | split("/")[0]), value: length})
                | from_entries) }
