#!/bin/sh

:<<'FRAGMENT'
What a plan does to the version struct lib/versions/api.sh parses for it: bump
it at a level, drop its prerelease suffix, and print the version string it
stands for.

Its own module because every planner beside it is built from these three moves
and none of them owns one.

  __bump_api__apply_bump <0.63.3> minor      ->  <0.64.0>
  __bump_api__format_version <0.64.0-dev.1>  ->  0.64.0-dev.1
FRAGMENT

: <<'FUN'
Takes a version struct + level (major|minor|patch); echoes the bumped struct.
An unknown level echoes the struct unchanged.
FUN
__bump_api__apply_bump() {
  __bump_api__apply_bump__version="$1"
  __bump_api__apply_bump__level="$2"

  case "$__bump_api__apply_bump__level" in
    major)
      __bump_api__apply_bump__next="$(( $(@get "$__bump_api__apply_bump__version" '.major' 0) + 1 ))"
      @set "$__bump_api__apply_bump__version" '.major' "$__bump_api__apply_bump__next" '.minor' 0 '.patch' 0
      ;;
    minor)
      __bump_api__apply_bump__next="$(( $(@get "$__bump_api__apply_bump__version" '.minor' 0) + 1 ))"
      @set "$__bump_api__apply_bump__version" '.minor' "$__bump_api__apply_bump__next" '.patch' 0
      ;;
    patch)
      __bump_api__apply_bump__next="$(( $(@get "$__bump_api__apply_bump__version" '.patch' 0) + 1 ))"
      @set "$__bump_api__apply_bump__version" '.patch' "$__bump_api__apply_bump__next"
      ;;
    *)
      printf '%s\n' "$__bump_api__apply_bump__version"
      ;;
  esac
}

: <<'FUN'
Takes a version struct; echoes the struct with any prerelease suffix removed.
FUN
__bump_api__clear_prerelease() {
  @set "$1" '.pre_type' "" '.pre_inc' ""
}

: <<'FUN'
Takes a version struct; echoes its canonical version string.
FUN
__bump_api__format_version() {
  @let "$1" __bump_api__format_version__ major minor patch pre_type pre_inc

  if @defined "$__bump_api__format_version__pre_type"; then
    echo "$__bump_api__format_version__major.$__bump_api__format_version__minor.$__bump_api__format_version__patch-$__bump_api__format_version__pre_type.$__bump_api__format_version__pre_inc"
  else
    echo "$__bump_api__format_version__major.$__bump_api__format_version__minor.$__bump_api__format_version__patch"
  fi
  @unlet __bump_api__format_version__ major minor patch pre_type pre_inc
}
