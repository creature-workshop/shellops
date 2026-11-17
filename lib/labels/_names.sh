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
  @map __labels__from_areas__mapped __labels__names__to_label "$1"
  @unique __labels__from_areas__out "$__labels__from_areas__mapped"
  println "$__labels__from_areas__out"
}

:<<'FUN'
@map callback: one area name (wrapped) to its "area/<name>" label.

  $1 the variable that receives the label
  $2 area name (wrapped)
FUN
__labels__names__to_label() {
  @unwrap __labels__names__to_label__area "$2"
  @copy "$1" "area/$__labels__names__to_label__area"
}
