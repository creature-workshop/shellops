#!/bin/sh

:<<'FRAGMENT'
What a plan does to the version struct lib/versions/api.sh parses for it: bump
it at a level, put it on a tier, drop its prerelease suffix, and print the
release name it stands for.

Its own module because every planner beside it is built from these moves
and none of them owns one.

  __bump__apply_bump <0.63.3> minor      ->  <0.64.0>
  __bump__with_tier <0.63.4-3.dev> alpha ->  <0.63.4-alpha>
  __bump__format_version <0.64.0-dev.1>  ->  0.64.0-dev.1
FRAGMENT

: <<'FUN'
Takes a version struct + level (major|minor|patch); echoes the bumped struct.
An unknown level echoes the struct unchanged.
FUN
__bump__apply_bump() {
  __bump__apply_bump__version="$1"
  __bump__apply_bump__level="$2"

  case "$__bump__apply_bump__level" in
    major)
      __bump__apply_bump__next="$(( $(@get "$__bump__apply_bump__version" '.major' 0) + 1 ))"
      @set "$__bump__apply_bump__version" '.major' "$__bump__apply_bump__next" '.minor' 0 '.patch' 0
      ;;
    minor)
      __bump__apply_bump__next="$(( $(@get "$__bump__apply_bump__version" '.minor' 0) + 1 ))"
      @set "$__bump__apply_bump__version" '.minor' "$__bump__apply_bump__next" '.patch' 0
      ;;
    patch)
      __bump__apply_bump__next="$(( $(@get "$__bump__apply_bump__version" '.patch' 0) + 1 ))"
      @set "$__bump__apply_bump__version" '.patch' "$__bump__apply_bump__next"
      ;;
    *)
      println "$__bump__apply_bump__version"
      ;;
  esac
}

: <<'FUN'
Takes a version struct; echoes the struct with any prerelease suffix removed,
a clean version.
FUN
__bump__clear_prerelease() {
  @set "$1" '.pre_type' "" '.pre_inc' "" '.form' "$versions__FORM_CLEAN"
}

: <<'FUN'
Takes a version struct and a tier; echoes the struct on that tier. In the
increment form, and for a clean version opening a series, that is the tier's
first increment. In the counter and tier forms it is the tier alone, since
the count there is the tags' to hand out (ADR.17@global).

  __bump__with_tier <0.63.4>        dev    ->  <0.63.4-dev.1>
  __bump__with_tier <0.63.4-dev.3>  alpha  ->  <0.63.4-alpha.1>
  __bump__with_tier <0.63.4-3.dev>  alpha  ->  <0.63.4-alpha>
  __bump__with_tier <0.63.4-dev>    alpha  ->  <0.63.4-alpha>
FUN
__bump__with_tier() {
  case "$(@get "$1" '.form' '')" in
    "$versions__FORM_COUNTER"|"$versions__FORM_TIER") __bump__tier_alone "$1" "$2" ;;
    *) __bump__first_increment "$1" "$2" ;;
  esac
}

: <<'FUN'
Takes a version struct and a tier; echoes the struct on the tier alone, in
the tier form.
FUN
__bump__tier_alone() {
  @set "$1" '.pre_type' "$2" '.pre_inc' "" '.form' "$versions__FORM_TIER"
}

: <<'FUN'
Takes a version struct and a tier; echoes the struct at the tier's first
increment, in the increment form.
FUN
__bump__first_increment() {
  @set "$1" '.pre_type' "$2" '.pre_inc' 1 '.form' "$versions__FORM_INCREMENT"
}

: <<'FUN'
Takes a version struct; echoes the release name it stands for, its
prerelease part in the struct's form.

  __bump__format_version <0.64.0-dev.1>  ->  0.64.0-dev.1
  __bump__format_version <0.64.0-3.rc>   ->  0.64.0-3.rc
  __bump__format_version <0.64.0-dev>    ->  0.64.0-dev
FUN
__bump__format_version() {
  @let "$1" __bump__format_version__ major minor patch pre_type pre_inc form
  __bump__format_version__numbers="$__bump__format_version__major.$__bump__format_version__minor.$__bump__format_version__patch"

  if @defined "$__bump__format_version__pre_type"; then
    printf '%s-%s\n' \
      "$__bump__format_version__numbers" \
      "$(__bump__format_prerelease "$__bump__format_version__pre_type" "$__bump__format_version__pre_inc" "$__bump__format_version__form")"
  else
    printf '%s\n' "$__bump__format_version__numbers"
  fi
  @unlet __bump__format_version__ major minor patch pre_type pre_inc form
}

: <<'FUN'
Prints the prerelease part of a release name: the tier <tier> and the
number <number> in the form <form>, and the tier alone when there is no
number.

  __bump__format_prerelease rc 3 counter    ->  3.rc
  __bump__format_prerelease rc 3 increment  ->  rc.3
  __bump__format_prerelease dev "" tier     ->  dev
FUN
__bump__format_prerelease() {
  if ! @defined "$2"; then
    printf '%s\n' "$1"
  elif [ "$3" = "$versions__FORM_COUNTER" ]; then
    printf '%s.%s\n' "$2" "$1"
  else
    printf '%s.%s\n' "$1" "$2"
  fi
}
