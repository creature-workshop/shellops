#!/bin/sh

:<<'FRAGMENT'
Prerelease planning: the prerelease a merge lands on, and the ladder it climbs.
dev, alpha, beta and rc rank in that order; meta/promote moves a version one
rung up and off the ladder past rc, a label naming a level above the one the
version targets retargets it to a fresh dev.1 at the higher base, and an ops
git-bump flag names its channel outright.

  __bump_api__channel_order beta  ->  2
  __bump_api__channel_at 3        ->  rc
FRAGMENT

: <<'FUN'
Maps a prerelease channel to its order rank (dev<alpha<beta<rc). Unknown
channels rank 0. Backed by a struct literal read through @get.
FUN
__bump_api__channel_order() {
  @get '{"dev":0,"alpha":1,"beta":2,"rc":3}' "$1" 0
}

: <<'FUN'
Inverse of __bump_api__channel_order: maps an order index back to its channel
name. Indices outside 0-3 echo nothing.
FUN
__bump_api__channel_at() {
  case "$1" in
    0) echo "dev" ;;
    1) echo "alpha" ;;
    2) echo "beta" ;;
    3) echo "rc" ;;
  esac
}

: <<'FUN'
Takes a version struct + options; echoes the struct with the requested
prerelease channel applied.
FUN
__bump_api__plan_flag_prerelease() {
  __bump_api__plan_flag_prerelease__version="$1"
  __bump_api__plan_flag_prerelease__options="$2"

  __bump_api__plan_flag_prerelease__target="$(__bump_api__prerelease_type "$__bump_api__plan_flag_prerelease__options")"
  @let "$__bump_api__plan_flag_prerelease__version" __bump_api__plan_flag_prerelease__ pre_type pre_inc patch
  @defined "$__bump_api__plan_flag_prerelease__pre_inc" || __bump_api__plan_flag_prerelease__pre_inc=0
  @defined "$__bump_api__plan_flag_prerelease__patch" || __bump_api__plan_flag_prerelease__patch=0

  if [ "$__bump_api__plan_flag_prerelease__target" = "$__bump_api__plan_flag_prerelease__pre_type" ]; then
    @set "$__bump_api__plan_flag_prerelease__version" '.pre_inc' "$((__bump_api__plan_flag_prerelease__pre_inc + 1))"
    return
  fi

  if ! @defined "$__bump_api__plan_flag_prerelease__pre_type" \
    && @is_false "$(__bump_api__is_release_bump "$__bump_api__plan_flag_prerelease__options")"; then
    __bump_api__plan_flag_prerelease__version="$(@set "$__bump_api__plan_flag_prerelease__version" '.patch' "$((__bump_api__plan_flag_prerelease__patch + 1))")"
  fi

  if @is_true "$(__bump_api__is_release_bump "$__bump_api__plan_flag_prerelease__options")"; then
    __bump_api__plan_flag_prerelease__release_type="$(__bump_api__release_type "$__bump_api__plan_flag_prerelease__options")"
    __bump_api__plan_flag_prerelease__version="$(__bump_api__apply_bump "$__bump_api__plan_flag_prerelease__version" "$__bump_api__plan_flag_prerelease__release_type")"
  fi

  @set "$__bump_api__plan_flag_prerelease__version" '.pre_type' "$__bump_api__plan_flag_prerelease__target" '.pre_inc' 1
  __bump_api__plan_flag_prerelease__status=$?
  @unlet __bump_api__plan_flag_prerelease__ pre_type pre_inc patch
  return "$__bump_api__plan_flag_prerelease__status"
}

: <<'FUN'
Takes a version struct + labels + bump level; echoes the planned struct.
FUN
__bump_api__plan_prerelease() {
  __bump_api__plan_prerelease__version="$1"
  __bump_api__plan_prerelease__labels="$2"
  __bump_api__plan_prerelease__level="$3"
  __bump_api__plan_prerelease__retargeted=false

  if __bump_api__needs_retarget "$__bump_api__plan_prerelease__version" "$__bump_api__plan_prerelease__level"; then
    __bump_api__plan_prerelease__version="$(__bump_api__retarget "$__bump_api__plan_prerelease__version" "$__bump_api__plan_prerelease__level")"
    __bump_api__plan_prerelease__retargeted=true
  fi

  if @is_true "$(__bump_api__has_label "$__bump_api__plan_prerelease__labels" "meta/release")"; then
    @set "$__bump_api__plan_prerelease__version" '.pre_type' "" '.pre_inc' ""
    return
  fi

  if @is_true "$(__bump_api__has_label "$__bump_api__plan_prerelease__labels" "meta/promote")"; then
    __bump_api__promote_channel "$__bump_api__plan_prerelease__version"
    return
  fi

  if [ "$__bump_api__plan_prerelease__retargeted" = true ]; then
    printf '%s\n' "$__bump_api__plan_prerelease__version"
    return
  fi

  @let "$__bump_api__plan_prerelease__version" __bump_api__plan_prerelease__ pre_type pre_inc
  @defined "$__bump_api__plan_prerelease__pre_inc" || __bump_api__plan_prerelease__pre_inc=0

  if [ "$__bump_api__plan_prerelease__pre_type" != "dev" ]; then
    __bump_api__plan_prerelease__pre_inc="$(__bump_api__next_dev_inc_for "$__bump_api__plan_prerelease__version")"
    @set "$__bump_api__plan_prerelease__version" '.pre_type' "dev" '.pre_inc' "$__bump_api__plan_prerelease__pre_inc"
  else
    @set "$__bump_api__plan_prerelease__version" '.pre_inc' "$((__bump_api__plan_prerelease__pre_inc + 1))"
  fi
  __bump_api__plan_prerelease__status=$?
  @unlet __bump_api__plan_prerelease__ pre_type pre_inc
  return "$__bump_api__plan_prerelease__status"
}

: <<'FUN'
Takes a version struct; echoes the struct promoted to the next channel (or
stripped to stable when promoting past rc).
FUN
__bump_api__promote_channel() {
  __bump_api__promote_channel__version="$1"
  __bump_api__promote_channel__channel="$(@get "$__bump_api__promote_channel__version" '.pre_type' '')"
  __bump_api__promote_channel__order="$(__bump_api__channel_order "$__bump_api__promote_channel__channel")"
  __bump_api__promote_channel__next_order=$((__bump_api__promote_channel__order + 1))

  if [ "$__bump_api__promote_channel__next_order" -gt 3 ]; then
    @set "$__bump_api__promote_channel__version" '.pre_type' "" '.pre_inc' ""
    return
  fi

  __bump_api__promote_channel__next_channel="$(__bump_api__channel_at "$__bump_api__promote_channel__next_order")"
  @set "$__bump_api__promote_channel__version" '.pre_type' "$__bump_api__promote_channel__next_channel" '.pre_inc' 1
}

: <<'FUN'
Returns 0 when the inferred bump level outranks the current prerelease
target level (and a retarget is therefore needed).
FUN
__bump_api__needs_retarget() {
  __bump_api__needs_retarget__version="$1"
  __bump_api__needs_retarget__level="$2"

  __bump_api__needs_retarget__current_level="$(__bump_api__current_target_level "$__bump_api__needs_retarget__version")"

  __bump_api__needs_retarget__bump_rank="$(__bump_api__level_rank "$__bump_api__needs_retarget__level")"
  __bump_api__needs_retarget__current_rank="$(__bump_api__level_rank "$__bump_api__needs_retarget__current_level")"
  [ "$__bump_api__needs_retarget__bump_rank" -gt "$__bump_api__needs_retarget__current_rank" ]
}

: <<'FUN'
Takes a version struct + bump level; echoes the struct retargeted to a fresh
dev.1 at the bumped base.
FUN
__bump_api__retarget() {
  __bump_api__retarget__version="$1"
  __bump_api__retarget__level="$2"

  __bump_api__retarget__version="$(@set "$__bump_api__retarget__version" '.pre_type' "" '.pre_inc' "")"
  __bump_api__retarget__version="$(__bump_api__reset_to_base "$__bump_api__retarget__version")"
  __bump_api__retarget__version="$(__bump_api__apply_bump "$__bump_api__retarget__version" "$__bump_api__retarget__level")"

  @set "$__bump_api__retarget__version" '.pre_type' "dev" '.pre_inc' 1
}

: <<'FUN'
Takes a version struct; echoes the struct rewound by one increment of its
current target level (so a subsequent apply_bump lands on the same number).
FUN
__bump_api__reset_to_base() {
  __bump_api__reset_to_base__version="$1"
  __bump_api__reset_to_base__level="$(__bump_api__current_target_level "$__bump_api__reset_to_base__version")"

  case "$__bump_api__reset_to_base__level" in
    patch)
      __bump_api__reset_to_base__patch="$(@get "$__bump_api__reset_to_base__version" '.patch' 0)"
      @set "$__bump_api__reset_to_base__version" '.patch' "$((__bump_api__reset_to_base__patch - 1))"
      ;;
    minor)
      __bump_api__reset_to_base__minor="$(@get "$__bump_api__reset_to_base__version" '.minor' 0)"
      @set "$__bump_api__reset_to_base__version" '.minor' "$((__bump_api__reset_to_base__minor - 1))" '.patch' 0
      ;;
    major)
      __bump_api__reset_to_base__major="$(@get "$__bump_api__reset_to_base__version" '.major' 0)"
      @set "$__bump_api__reset_to_base__version" '.major' "$((__bump_api__reset_to_base__major - 1))" '.minor' 0 '.patch' 0
      ;;
    *)
      printf '%s\n' "$__bump_api__reset_to_base__version"
      ;;
  esac
}
