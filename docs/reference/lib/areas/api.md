# lib/areas/api.sh (module)

API for the manifest "testing" block: the explicit, nested area tree that drives
area-label generation and test selection.

Each area declares its own `source` path (repo-relative) and may nest sub-areas
under `areas`. An area whose only field is its source may be written in shorthand
as that source string ("name": "path"), sugar for {"source": "path"}.
areas__compute_areas flattens that tree to a flat map keyed by the
area's dotted name (parent.child), resolving inheritance top-down: a child
inherits its parent's full_suite and coverage unless it overrides them. The
output feeds the label taxonomy (areas__to_label_items), the resolver, and the
scorecard. There is no filesystem scan -- areas are authored explicitly.

## Public functions

### `areas__load_areas_config`

Loads the testing config, resolving it from the first source that applies, in
precedence order: an inline .testing object in manifest.json; a .testing string
naming a testmap file (repo-relative); a sibling testmap.json; otherwise none.
Returns the config object or "null".

Usage: areas__load_areas_config

### `areas__has_areas_config`

Prints the struct boolean for whether the repo declares a testing config
(inline, a testmap path, or a sibling testmap file).

Usage: if @is_true "$(areas__has_areas_config)"; then ... fi

### `areas__config_path`

The repo-relative path of the file that holds the testing config, by the same
precedence areas__load_areas_config uses: manifest.json for an inline .testing object,
the .testing string for a named testmap, the sibling testmap.json, else empty.

Lets callers (e.g. the area/new pr-hygiene gate) tell whether a diff touched the
area mapping.

Usage: areas__config_path

### `areas__compute_areas`

Computes the canonical area set from a manifest testing config.

Reads testing.areas (the explicit nested tree) and testing.coverage (the default
gate), flattens the tree to a flat map keyed by dotted area name, and resolves
inheritance. A string-shorthand area (a child written as its source string,
"name": "path") is expanded to {source: "path"} before flattening. Each emitted
area carries: paths (a one-element list of its source,
or empty for a virtual area), tests (suite-keyed test globs), inert (true when
the area, or the nearest ancestor that declares tests, declares none), full_suite (a
bool), and coverage (min and mode, present only when an effective gate exists).

args:
  $1  The testing config object (from areas__load_areas_config)

| Argument | Meaning |
| --- | --- |
| `$1` | The testing config object (from areas__load_areas_config) |

### `areas__to_label_items`

Converts a canonical area set into the flat name-to-description format that
labels__merged_labels() expects for injection into the area category. The name is the
dotted area name (parent.child); the description is auto-generated from the
area's source path (or marked virtual when it has none).

args:
  $1  The canonical area set (from areas__compute_areas)

| Argument | Meaning |
| --- | --- |
| `$1` | The canonical area set (from areas__compute_areas) |

## Private functions

- `__areas__inline_config`
- `__areas__testmap_config`
- `__areas__sibling_config`
- `__areas__testing_kind`
- `__areas__load_testmap`
- `__areas__sibling_testmap`
- `__areas__inline_config_path`
- `__areas__testmap_config_path`
- `__areas__area_to_label_item`

