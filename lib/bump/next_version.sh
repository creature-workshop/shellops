#!/bin/sh

:<<'FRAGMENT'
The version a merge's labels plan, worked out from the current version alone:
no manifest, no tags, no network. A prerelease plans its next prerelease and a
clean version opens a dev series or cuts a release; the labels pick the level
either way.

This is the planner CI runs on a code review, so the version lands in the diff
the review is judged on.
FRAGMENT

: <<'PUB_FUN'
Computes the next version from the current version, the PR labels, and the
channel a clean version plans on when the labels name none.

Pure function: no side effects, no API calls.

Usage: compute_next_version "$latest" "$labels" "$channel"

  latest:  current version string (e.g. "1.0.0" or "1.1.0-dev.3")
  labels:  JSON array of PR label names
  channel: dev or stable, what manifest.json's default-channel declares;
           empty or omitted reads as dev

The labels pick the level, and on a clean version the channel picks the
track:

  compute_next_version 0.63.3 '["type/fix"]' dev         ->  0.63.4-dev.1
  compute_next_version 0.63.3 '["type/feature"]' dev     ->  0.64.0-dev.1
  compute_next_version 0.63.3 '["type/fix"]' stable      ->  0.63.4
  compute_next_version 0.63.3 '["meta/release"]' dev     ->  0.63.4

A prerelease plans the same on either channel: the next dev, a promotion up
the ladder, or the clean version from meta/release.

Outputs the next version string.
PUB_FUN
compute_next_version() {
  __compute_next_version__latest="$1"
  __compute_next_version__labels="$2"
  __compute_next_version__channel="$(__bump_api__check_channel "${3:-}")" || return 1

  validate_meta_labels "$__compute_next_version__labels" || return 1

  __compute_next_version__version="$(parse_version "$__compute_next_version__latest")" || return 1

  __compute_next_version__level="$(__bump_api__infer_bump_level "$__compute_next_version__labels" "$__compute_next_version__version")"

  __compute_next_version__pre_type="$(@get "$__compute_next_version__version" '.pre_type' '')"

  if @defined "$__compute_next_version__pre_type"; then
    __compute_next_version__version="$(__bump_api__plan_prerelease "$__compute_next_version__version" "$__compute_next_version__labels" "$__compute_next_version__level")"
  else
    __compute_next_version__version="$(__bump_api__plan_from_clean "$__compute_next_version__version" "$__compute_next_version__labels" "$__compute_next_version__level" "$__compute_next_version__channel")"
  fi

  __bump_api__format_version "$__compute_next_version__version"
}

: <<'FUN'
Takes a clean version struct, the labels, the bump level and the default
channel; echoes the planned struct. The labels or the channel put the plan on
the dev track (__bump_api__opens_dev_series); otherwise it is the clean
version at the level.
FUN
__bump_api__plan_from_clean() {
  __bump_api__plan_from_clean__version="$1"
  __bump_api__plan_from_clean__labels="$2"
  __bump_api__plan_from_clean__level="$3"
  __bump_api__plan_from_clean__channel="$4"

  __bump_api__plan_from_clean__dev="$(__bump_api__opens_dev_series "$__bump_api__plan_from_clean__labels" "$__bump_api__plan_from_clean__channel")"
  if @is_true "$__bump_api__plan_from_clean__dev"; then
    __bump_api__plan_dev "$__bump_api__plan_from_clean__version" "$__bump_api__plan_from_clean__level"
    return
  fi

  __bump_api__plan_release "$__bump_api__plan_from_clean__version" "$__bump_api__plan_from_clean__level"
}
