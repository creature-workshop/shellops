#!/bin/sh

:<<'DOC'
The version ops git-bump plans against the repository it runs in:
manifest.json's version when that already outranks the newest tag, and
otherwise the bump the flags name -- or, with no flag at all, the dev-gravity
increment -- advanced to a slot no tag holds.

This is the planner a person runs by hand, so it reads the repository where
compute_next_version is handed everything it needs.
DOC

plan_bump() {
  __plan_bump__options="$1"

  if __plan_bump__current="$(use_project_manifest)"; then
    __plan_bump__planned="$__plan_bump__current"
  else
    if ! is_valid_semver "$__plan_bump__current"; then
      error "Invalid version: $__plan_bump__current"
      return 1
    fi

    __plan_bump__version="$(parse_version "$__plan_bump__current")"

    if @is_true "$(__bump_api__is_prerelease_bump "$__plan_bump__options")"; then
      __plan_bump__version="$(__bump_api__plan_flag_prerelease "$__plan_bump__version" "$__plan_bump__options")"
    elif @is_true "$(__bump_api__is_release_bump "$__plan_bump__options")" \
      || @is_true "$(__bump_api__is_releasing_prerelease "$__plan_bump__version" "$__plan_bump__options")"; then
      check_release_safety "$__plan_bump__current" "$__plan_bump__options" || return 1
      __plan_bump__release_type="$(__bump_api__release_type "$__plan_bump__options")"
      __plan_bump__version="$(__bump_api__apply_bump "$__plan_bump__version" "$__plan_bump__release_type")"
      __plan_bump__version="$(__bump_api__clear_prerelease "$__plan_bump__version")"
    else
      __plan_bump__channel="$(default_channel)" || return 1
      __plan_bump__version="$(__bump_api__plan_auto_bump "$__plan_bump__version" "$__plan_bump__channel")"
    fi

    __plan_bump__planned="$(__bump_api__format_version "$__plan_bump__version")"
  fi

  __bump_api__ensure_tag_available "$__plan_bump__planned" "$__plan_bump__options"
}

use_project_manifest() {
  __use_project_manifest__git_version="$(latest_version)"
  __use_project_manifest__manifest_version="$(manifest_get latest)"

  __use_project_manifest__comparison="$(compare_versions "$__use_project_manifest__git_version" "$__use_project_manifest__manifest_version")"
  if [ "$__use_project_manifest__comparison" -gt 0 ]; then
    echo "$__use_project_manifest__manifest_version"
    return 0
  fi

  echo "$__use_project_manifest__git_version"
  return 1
}

: <<'DOC'
Takes a version struct and the default channel; echoes the struct after the
flagless git-bump increment. A prerelease gravitates to dev: the next dev on
the dev track, the first free dev from any other channel. A clean version
opens the next patch on the channel, 1.0.0 -> 1.0.1-dev.1 on dev and 1.0.1
on stable.
DOC
__bump_api__plan_auto_bump() {
  __bump_api__plan_auto_bump__version="$1"
  __bump_api__plan_auto_bump__channel="$2"
  @let "$__bump_api__plan_auto_bump__version" __bump_api__plan_auto_bump__ pre_type pre_inc
  @defined "$__bump_api__plan_auto_bump__pre_inc" || __bump_api__plan_auto_bump__pre_inc=0

  if @defined "$__bump_api__plan_auto_bump__pre_type"; then
    if [ "$__bump_api__plan_auto_bump__pre_type" != "dev" ]; then
      __bump_api__plan_auto_bump__pre_inc="$(__bump_api__next_dev_inc_for "$__bump_api__plan_auto_bump__version")"
      @set "$__bump_api__plan_auto_bump__version" '.pre_type' "dev" '.pre_inc' "$__bump_api__plan_auto_bump__pre_inc"
    else
      @set "$__bump_api__plan_auto_bump__version" '.pre_inc' "$((__bump_api__plan_auto_bump__pre_inc + 1))"
    fi
    return
  fi

  if [ "$__bump_api__plan_auto_bump__channel" = "dev" ]; then
    __bump_api__plan_dev "$__bump_api__plan_auto_bump__version" "patch"
    return
  fi

  __bump_api__plan_release "$__bump_api__plan_auto_bump__version" "patch"
  __bump_api__plan_auto_bump__status=$?
  @unlet __bump_api__plan_auto_bump__ pre_type pre_inc
  return "$__bump_api__plan_auto_bump__status"
}
