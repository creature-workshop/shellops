#!/bin/sh

:<<'MODULE'
API for the manifest "testing" block: the explicit, nested area tree that drives
area-label generation and test selection.

Each area declares its own `source` path (repo-relative) and may nest sub-areas
under `areas`. An area whose only field is its source may be written in shorthand
as that source string ("name": "path"), sugar for {"source": "path"}.
compute_areas flattens that tree to a flat map keyed by the
area's dotted name (parent.child), resolving inheritance top-down: a child
inherits its parent's full_suite and coverage unless it overrides them. The
output feeds the label taxonomy (areas_to_label_items), the resolver, and the
scorecard. There is no filesystem scan -- areas are authored explicitly.
MODULE

:<<'PUB_FUN'
Loads the testing config, resolving it from the first source that applies, in
precedence order: an inline .testing object in manifest.json; a .testing string
naming a testmap file (repo-relative); a sibling testmap.json; otherwise none.
Returns the config object or "null".

Usage: load_areas_config
PUB_FUN
load_areas_config() {
  __load_areas_config__manifest="$(cat "$PROJ/manifest.json")"

  case "$(__areas_api__testing_kind "$__load_areas_config__manifest")" in
    object) __areas_api__inline_config "$__load_areas_config__manifest" ;;
    string) __areas_api__testmap_config "$__load_areas_config__manifest" ;;
    *)      __areas_api__sibling_config ;;
  esac
}

:<<'FUN'
The inline .testing object as the config.

args:
  $1  The manifest JSON
FUN
__areas_api__inline_config() {
  @compact "$(@get "$1" '.testing' 'null')"
}

:<<'FUN'
The config loaded from the testmap file the .testing string names.

args:
  $1  The manifest JSON
FUN
__areas_api__testmap_config() {
  __areas_api__load_testmap "$(@get "$1" '.testing' '')"
}

:<<'FUN'
The config from a sibling testmap file, or "null" when there is none.

Usage: __areas_api__sibling_config
FUN
__areas_api__sibling_config() {
  __areas_api__sibling_config__path="$(__areas_api__sibling_testmap)"
  if @defined "$__areas_api__sibling_config__path"; then  # private-name-check: allow -- the name predates its module path
    __areas_api__load_testmap "$__areas_api__sibling_config__path"
  else
    printf 'null'
  fi
}

:<<'FUN'
The JSON type of the manifest's .testing value -- "object" (an inline block),
"string" (a testmap path), or "null" (absent). Selects load_areas_config's
resolution branch.

args:
  $1  The manifest JSON
FUN
__areas_api__testing_kind() {
  @unwrap "$(@jq "$SHELLOPS_DIR/lib/areas/testing_kind.jq" "$1")"
}

:<<'FUN'
Loads and parses a testmap file at a repo-relative path, returning its config
object. Logs an error and returns "null" when the path names no readable file.
Only JSON is parsed today; other extensions are reserved until shellops gains
their parsers.

args:
  $1  The testmap path, relative to the manifest (PROJ root)
FUN
__areas_api__load_testmap() {
  __areas_api__load_testmap__path="$PROJ/$1"
  if [ ! -f "$__areas_api__load_testmap__path" ]; then
    error "testmap file not found: $1"
    printf 'null'
    return
  fi
  @compact "$(cat "$__areas_api__load_testmap__path")"
}

:<<'FUN'
The repo-relative path of a sibling testmap file next to manifest.json, or empty
when none exists. Only testmap.json is recognized today.

Usage: __areas_api__sibling_testmap
FUN
__areas_api__sibling_testmap() {
  if [ -f "$PROJ/testmap.json" ]; then
    printf 'testmap.json'
  fi
}

:<<'PUB_FUN'
Prints the struct boolean for whether the repo declares a testing config
(inline, a testmap path, or a sibling testmap file).

Usage: if @is_true "$(has_areas_config)"; then ... fi
PUB_FUN
has_areas_config() {
  @succeeds @defined "$(load_areas_config)"
}

:<<'PUB_FUN'
The repo-relative path of the file that holds the testing config, by the same
precedence load_areas_config uses: manifest.json for an inline .testing object,
the .testing string for a named testmap, the sibling testmap.json, else empty.

Lets callers (e.g. the area/new pr-hygiene gate) tell whether a diff touched the
area mapping.

Usage: areas_config_path
PUB_FUN
areas_config_path() {
  __areas_config_path__manifest="$(cat "$PROJ/manifest.json" 2>/dev/null)" || return 0
  @defined "$__areas_config_path__manifest" || return 0  # private-name-check: allow -- the name predates its module path

  case "$(__areas_api__testing_kind "$__areas_config_path__manifest")" in
    object) __areas_api__inline_config_path ;;
    string) __areas_api__testmap_config_path "$__areas_config_path__manifest" ;;
    *)      __areas_api__sibling_testmap ;;
  esac
}

:<<'FUN'
The path of an inline config: manifest.json itself.

Usage: __areas_api__inline_config_path
FUN
__areas_api__inline_config_path() {
  printf 'manifest.json'
}

:<<'FUN'
The testmap path the manifest's .testing string names.

args:
  $1  The manifest JSON
FUN
__areas_api__testmap_config_path() {
  @get "$1" '.testing' ''
}

:<<'PUB_FUN'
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
  $1  The testing config object (from load_areas_config)
PUB_FUN
compute_areas() {
  @jq "$SHELLOPS_DIR/lib/areas/compute_areas.jq" "$1"
}

:<<'PUB_FUN'
Converts a canonical area set into the flat name-to-description format that
merged_labels() expects for injection into the area category. The name is the
dotted area name (parent.child); the description is auto-generated from the
area's source path (or marked virtual when it has none).

args:
  $1  The canonical area set (from compute_areas)
PUB_FUN
areas_to_label_items() {
  @reduce __areas_api__area_to_label_item "$(@entries "$1")" "$(@obj)"
}

:<<'FUN'
@reduce callback: one canonical area entry to a dotted-name to description label
item.

args:
  $1  The accumulator (label items object)
  $2  The entry (its key is the dotted area name, its value the area)
FUN
__areas_api__area_to_label_item() {
  __areas_api__area_to_label_item__name="$(@get "$2" '.key')"
  __areas_api__area_to_label_item__paths="$(@get "$2" '.value.paths')"
  __areas_api__area_to_label_item__joined="$(@join "$__areas_api__area_to_label_item__paths" ", ")"

  if ! @defined "$__areas_api__area_to_label_item__joined"; then
    __areas_api__area_to_label_item__desc="Virtual area (no source path)"
  else
    __areas_api__area_to_label_item__desc="Source: $__areas_api__area_to_label_item__joined"
  fi

  @set "$1" ".\"$__areas_api__area_to_label_item__name\"" "$__areas_api__area_to_label_item__desc"
}
