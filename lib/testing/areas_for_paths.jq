# Touched area names for a set of changed files.
#
# Input: the manifest `areas` object (see schema/testmap.schema.json).
# Args:  --argjson changed [<file>, ...]
#
# A file belongs to an area in one of two ways: a source match (an area path
# equals it or is a directory prefix of it) or a test match (the file is one of
# the area's declared tests). Source paths and test files are disjoint (lib/ vs
# test/), so a source file resolves to its single most-specific area -- the
# longest matching path, so a catch-all never shadows a nested one -- and a test
# file to every area that lists it. A file matching neither contributes nothing.
# The result is sorted and de-duplicated.

# The single area whose source path most specifically covers $file, or empty.
def source_area($areas; $file):
  [ $areas
    | to_entries[]
    | .key as $area
    | (.value.paths // [])[] as $path
    | select($file == $path or ($file | startswith($path + "/")))
    | {area: $area, length: ($path | length)}
  ]
  | if length > 0 then [ max_by(.length) | .area ] else [] end;

# Every area whose declared tests include $file.
def test_areas($areas; $file):
  [ $areas
    | to_entries[]
    | select([ (.value.tests // {}) | .[][]? ] | index($file))
    | .key
  ];

# The areas a changed file belongs to: its source area when it has one, else the
# areas that own it as a test.
def areas_of($areas; $file):
  source_area($areas; $file) as $src
  | if ($src | length) > 0 then $src else test_areas($areas; $file) end;

. as $areas
| [ $changed[] | areas_of($areas; .)[] ]
| unique
