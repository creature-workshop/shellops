#!/bin/sh

:<<'MODULE'
Names the area/* label of an area, the one fact the label reconcile
(lib/labels/apply.sh) and the label establish (lib/labels/_establish.sh)
share.

Usage:
  import "$SHELLOPS_DIR/lib/labels/_names.sh"

  labels="$(labels__from_areas "$area_names")"
MODULE

:<<'PUB_FUN'
Maps a sorted, unique struct array of area names to the matching area/* label
names.

  area_names ["lib", "cli", ...]

Usage: labels__from_areas "$area_names"
PUB_FUN
labels__from_areas() {
  @unique "$(@map __labels__names__to_label "$1")"
}

:<<'FUN'
@map callback: one area name (wrapped) to its "area/<name>" label.

  $1 area name (wrapped)
FUN
__labels__names__to_label() {
  printf 'area/%s' "$(@unwrap "$1")"
}
