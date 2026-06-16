#!/bin/sh

:<<'DOC'
API for the manifest "testing" block: the explicit, nested area tree that drives
area-label generation and test selection.

Each area declares its own `source` path (repo-relative) and may nest sub-areas
under `areas`. compute_areas flattens that tree to a flat map keyed by the
area's dotted name (parent.child), resolving inheritance top-down: a child
inherits its parent's full_suite and coverage unless it overrides them. The
output feeds the label taxonomy (areas_to_label_items), the resolver, and the
scorecard. There is no filesystem scan -- areas are authored explicitly.
DOC

:<<'DOC'
Loads the testing config from manifest.json. Returns the JSON object or "null".

Usage: load_areas_config
DOC
load_areas_config() {
  __load_areas_config__manifest="$(cat "$PROJ/manifest.json")"
  __load_areas_config__config="$(@get "$__load_areas_config__manifest" '.testing' 'null')"
  @compact "$__load_areas_config__config"
}

:<<'DOC'
Returns true (0) if the manifest has a testing config block.

Usage: has_areas_config
DOC
has_areas_config() {
  @defined "$(load_areas_config)"
}

# ── Flattening + inheritance ──────────────────────────────────────────

:<<'DOC'
Computes the canonical area set from a manifest testing config.

Reads testing.areas (the explicit nested tree) and testing.coverage (the default
gate), flattens the tree to a flat map keyed by dotted area name, and resolves
inheritance. Each emitted area carries: paths (a one-element list of its source,
or empty for a virtual area), tests (suite-keyed test globs), full_suite (a
bool), and coverage (min and mode, present only when an effective gate exists).

args:
  $1  The testing config object (from load_areas_config)
DOC
compute_areas() {
  __compute_areas__areas="$(@get "$1" '.areas' "$(@obj)")"
  __compute_areas__coverage="$(@get "$1" '.coverage' 'null')"

  __areas_api__flatten "$__compute_areas__areas" "" "false" "$__compute_areas__coverage"
}

:<<'DOC'
Flattens one level of the area tree into the canonical flat map, recursing into
each node's sub-areas. Inheritance flows in via the last three args.

args:
  $1  The areas object at this level (area name to area node)
  $2  The dotted name prefix ("" at the top level)
  $3  The inherited full_suite ("true"/"false")
  $4  The inherited coverage object (or "null")
DOC
__areas_api__flatten() {
  @reduce __areas_api__flatten_entry "$(@entries "$1")" "$(@obj)" "$2" "$3" "$4"
}

:<<'DOC'
@reduce callback: materializes one area node (with inheritance resolved) into the
accumulator under its dotted name, then merges in its flattened sub-areas.

args:
  $1  The accumulator (flat area map)
  $2  The entry (its key is the area name, its value the area node)
  $3  The dotted name prefix
  $4  The inherited full_suite
  $5  The inherited coverage
DOC
__areas_api__flatten_entry() {
  __areas_api__flatten_entry__acc="$1"
  __areas_api__flatten_entry__name="$(@get "$2" '.key')"
  __areas_api__flatten_entry__node="$(@get "$2" '.value')"
  __areas_api__flatten_entry__prefix="$3"

  if [ -z "$__areas_api__flatten_entry__prefix" ]; then
    __areas_api__flatten_entry__dotted="$__areas_api__flatten_entry__name"
  else
    __areas_api__flatten_entry__dotted="${__areas_api__flatten_entry__prefix}.${__areas_api__flatten_entry__name}"
  fi

  # Effective full_suite: the node's own value if present, else inherited. The
  # sentinel default distinguishes an explicit "full_suite": false (an override)
  # from an absent key (inherit) -- @get alone cannot, and there is no @has.
  __areas_api__flatten_entry__fs="$(@get "$__areas_api__flatten_entry__node" '.full_suite' '__INHERIT__')"
  if [ "$__areas_api__flatten_entry__fs" = "__INHERIT__" ]; then
    __areas_api__flatten_entry__fs="$4"
  fi

  # Effective coverage: inherited overlaid per-field with the node's own.
  __areas_api__flatten_entry__own_cov="$(@get "$__areas_api__flatten_entry__node" '.coverage' 'null')"
  __areas_api__flatten_entry__cov="$(__areas_api__merge_coverage "$5" "$__areas_api__flatten_entry__own_cov")"

  __areas_api__flatten_entry__entry="$(__areas_api__area_entry "$__areas_api__flatten_entry__node" "$__areas_api__flatten_entry__fs" "$__areas_api__flatten_entry__cov")"
  __areas_api__flatten_entry__acc="$(@set "$__areas_api__flatten_entry__acc" ".\"$__areas_api__flatten_entry__dotted\"" "$__areas_api__flatten_entry__entry")"

  __areas_api__flatten_entry__children="$(@get "$__areas_api__flatten_entry__node" '.areas' 'null')"
  if @defined "$__areas_api__flatten_entry__children"; then
    __areas_api__flatten_entry__sub="$(__areas_api__flatten "$__areas_api__flatten_entry__children" "$__areas_api__flatten_entry__dotted" "$__areas_api__flatten_entry__fs" "$__areas_api__flatten_entry__cov")"
    __areas_api__flatten_entry__acc="$(@merge "$__areas_api__flatten_entry__acc" "$__areas_api__flatten_entry__sub")"
  fi

  printf '%s' "$__areas_api__flatten_entry__acc"
}

:<<'DOC'
Builds one area's canonical entry -- paths, tests, full_suite, and (only when an
effective gate exists) coverage. The coverage key is omitted for an empty gate.

args:
  $1  The area node
  $2  The resolved full_suite ("true"/"false")
  $3  The resolved coverage object (possibly empty)
DOC
__areas_api__area_entry() {
  __areas_api__area_entry__paths="$(__areas_api__node_paths "$1")"
  __areas_api__area_entry__tests="$(@get "$1" '.tests' "$(@obj)")"
  __areas_api__area_entry__entry="$(@obj '.paths' "$__areas_api__area_entry__paths" '.tests' "$__areas_api__area_entry__tests" '.full_suite' "$2")"

  if [ "$3" != "$(@obj)" ]; then
    __areas_api__area_entry__entry="$(@set "$__areas_api__area_entry__entry" '.coverage' "$3")"
  fi

  printf '%s' "$__areas_api__area_entry__entry"
}

:<<'DOC'
The area's paths array: a one-element source list for a real area, or an empty
list for a virtual area (source null or absent). The schema forbids an
empty-string source, so an empty value here always means virtual.

args:
  $1  The area node
DOC
__areas_api__node_paths() {
  __areas_api__node_paths__source="$(@get "$1" '.source' '')"
  if [ -z "$__areas_api__node_paths__source" ]; then
    @arr
  else
    @arr "$__areas_api__node_paths__source"
  fi
}

:<<'DOC'
Per-field merge of two coverage objects (inherited overlaid by own): the own
object's fields win, missing fields fall through to inherited. "null"/absent on
either side is treated as the empty object, so the result is empty when neither
declares a gate.

args:
  $1  The inherited coverage (or "null")
  $2  The own coverage (or "null")
DOC
__areas_api__merge_coverage() {
  @merge "$(__areas_api__or_empty "$1")" "$(__areas_api__or_empty "$2")"
}

:<<'DOC'
Echoes the argument unchanged, or the empty object when it is absent/"null".

args:
  $1  A struct object or "null"
DOC
__areas_api__or_empty() {
  if [ -z "$1" ] || [ "$1" = "null" ]; then
    @obj
  else
    printf '%s' "$1"
  fi
}

# ── Label items ───────────────────────────────────────────────────────

:<<'DOC'
Converts a canonical area set into the flat name-to-description format that
merged_labels() expects for injection into the area category. The name is the
dotted area name (parent.child); the description is auto-generated from the
area's source path (or marked virtual when it has none).

args:
  $1  The canonical area set (from compute_areas)
DOC
areas_to_label_items() {
  @reduce __areas_api__area_to_label_item "$(@entries "$1")" '{}'
}

:<<'DOC'
@reduce callback: one canonical area entry to a dotted-name to description label
item.

args:
  $1  The accumulator (label items object)
  $2  The entry (its key is the dotted area name, its value the area)
DOC
__areas_api__area_to_label_item() {
  __areas_api__area_to_label_item__name="$(@get "$2" '.key')"
  __areas_api__area_to_label_item__paths="$(@get "$2" '.value.paths')"
  __areas_api__area_to_label_item__joined="$(@join "$__areas_api__area_to_label_item__paths" ", ")"

  if [ -z "$__areas_api__area_to_label_item__joined" ]; then
    __areas_api__area_to_label_item__desc="Virtual area (no source path)"
  else
    __areas_api__area_to_label_item__desc="Source: $__areas_api__area_to_label_item__joined"
  fi

  @set "$1" ".\"$__areas_api__area_to_label_item__name\"" "$__areas_api__area_to_label_item__desc"
}
