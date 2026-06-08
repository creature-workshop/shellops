# Touched area names for a set of changed files.
#
# Input: the manifest `areas` object (see schema/manifest.optional.schema.json).
# Args:  --argjson changed [<file>, ...]
#
# A file belongs to an area when an area path equals the file or is a directory
# prefix of it. When several areas match one file, the area with the longest
# matching path wins, so a catch-all never shadows a nested area. Files matching
# no area contribute nothing. The result is sorted and de-duplicated.

# The single area a file belongs to, or empty when it matches none.
def area_of($areas; $file):
  [ $areas
    | to_entries[]
    | .key as $area
    | (.value.paths // [])[] as $path
    | select($file == $path or ($file | startswith($path + "/")))
    | {area: $area, length: ($path | length)}
  ]
  | select(length > 0)
  | max_by(.length)
  | .area;

. as $areas
| [ $changed[] | area_of($areas; .) ]
| unique
