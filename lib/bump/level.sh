#!/bin/sh

:<<'FRAGMENT'
Which bump level a merge is owed: the level its labels ask for, capped at minor
while the major is still 0, and the level a version's own numbers record as the
target its prerelease works toward. Ranking two levels tells a caller whether
one outranks the other.

  __bump_api__infer_bump_level '["type/feature"]' <1.2.3>     ->  minor
  __bump_api__infer_bump_level '["crit/breaking"]' <0.63.3>   ->  minor
  __bump_api__current_target_level <0.64.0-dev.1>             ->  minor
FRAGMENT

__bump_api__infer_bump_level() {
  __bump_api__infer_bump_level__labels="$1"
  __bump_api__infer_bump_level__version="$2"

  __bump_api__infer_bump_level__raw_level="$versions__LEVEL_PATCH"

  if @is_true "$(__bump_api__has_any_label "$__bump_api__infer_bump_level__labels" "crit/breaking" "crit/removal")"; then
    __bump_api__infer_bump_level__raw_level="$versions__LEVEL_MAJOR"
  elif @is_true "$(__bump_api__has_any_label "$__bump_api__infer_bump_level__labels" "type/feature" "area/new")"; then
    __bump_api__infer_bump_level__raw_level="$versions__LEVEL_MINOR"
  fi

  __bump_api__apply_pre10_ceiling "$__bump_api__infer_bump_level__raw_level" "$__bump_api__infer_bump_level__version"
}

__bump_api__apply_pre10_ceiling() {
  __bump_api__apply_pre10_ceiling__level="$1"
  __bump_api__apply_pre10_ceiling__version="$2"

  __bump_api__apply_pre10_ceiling__major="$(@get "$__bump_api__apply_pre10_ceiling__version" '.major')"
  if [ "$__bump_api__apply_pre10_ceiling__level" = "$versions__LEVEL_MAJOR" ] && [ "$__bump_api__apply_pre10_ceiling__major" = "0" ]; then
    printf '%s\n' "$versions__LEVEL_MINOR"
    return
  fi

  echo "$__bump_api__apply_pre10_ceiling__level"
}

__bump_api__current_target_level() {
  @let "$1" __bump_api__current_target_level__ patch minor
  @defined "$__bump_api__current_target_level__patch" || __bump_api__current_target_level__patch=0
  @defined "$__bump_api__current_target_level__minor" || __bump_api__current_target_level__minor=0

  if [ "$__bump_api__current_target_level__patch" -gt 0 ]; then
    printf '%s\n' "$versions__LEVEL_PATCH"
  elif [ "$__bump_api__current_target_level__minor" -gt 0 ]; then
    printf '%s\n' "$versions__LEVEL_MINOR"
  else
    printf '%s\n' "$versions__LEVEL_MAJOR"
  fi
  @unlet __bump_api__current_target_level__ patch minor
}

__bump_api__level_rank() {
  case "$1" in
    "$versions__LEVEL_PATCH") echo 1 ;;
    "$versions__LEVEL_MINOR") echo 2 ;;
    "$versions__LEVEL_MAJOR") echo 3 ;;
    *) echo 0 ;;
  esac
}
