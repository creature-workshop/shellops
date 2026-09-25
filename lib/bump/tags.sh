#!/bin/sh

:<<'FRAGMENT'
What the git tags leave free: whether a version is already tagged, the first
slot at a bump level that no tag holds, and the next dev increment available
for a target release.

Its own module because this is the one place the planners leave the version
struct and ask the repository a question. A tag counts in either form, bare or
v-prefixed, since a repository may carry either or be mid-move, and a repo with
no tags at all answers every question with "free".
FRAGMENT

:<<'FUN'
Prints the struct boolean for whether a tag records the version, bare or
v-prefixed.

Usage: if @is_true "$(__bump__tag_exists "1.2.3")"; then ... fi
FUN
__bump__tag_exists() {
  git tag -l "$1" "v$1" | @succeeds grep -q .
}

: <<'FUN'
Advances past any existing tags to find an available version slot,
incrementing at the requested bump level. A tag holds its slot wherever its
commit sits: a release above dev is recorded off the trunk (ADR 000044), and
git tag -l lists it where git describe from the trunk never reaches it.
FUN
__bump__ensure_tag_available() {
  __bump__ensure_tag_available__version="$1"
  __bump__ensure_tag_available__options="$2"

  __bump__ensure_tag_available__parsed="$(versions__parse_version "$__bump__ensure_tag_available__version")"
  __bump__ensure_tag_available__pre_type="$(@get "$__bump__ensure_tag_available__parsed" '.pre_type' '')"

  if @defined "$__bump__ensure_tag_available__pre_type"; then
    __bump__ensure_tag_available__level="pre"
  else
    __bump__ensure_tag_available__level="$(__bump__release_type "$__bump__ensure_tag_available__options")"
    ! @defined "$__bump__ensure_tag_available__level" && __bump__ensure_tag_available__level="patch"
  fi

  while @is_true "$(__bump__tag_exists "$__bump__ensure_tag_available__version")"; do
    log "Tag ${__bump__ensure_tag_available__version} already exists, advancing..."
    case "$__bump__ensure_tag_available__level" in
      major)
        __bump__ensure_tag_available__next="$(( $(@get "$__bump__ensure_tag_available__parsed" '.major' 0) + 1 ))"
        __bump__ensure_tag_available__parsed="$(@set "$__bump__ensure_tag_available__parsed" '.major' "$__bump__ensure_tag_available__next" '.minor' 0 '.patch' 0)"
        ;;
      minor)
        __bump__ensure_tag_available__next="$(( $(@get "$__bump__ensure_tag_available__parsed" '.minor' 0) + 1 ))"
        __bump__ensure_tag_available__parsed="$(@set "$__bump__ensure_tag_available__parsed" '.minor' "$__bump__ensure_tag_available__next" '.patch' 0)"
        ;;
      pre)
        __bump__ensure_tag_available__next="$(( $(@get "$__bump__ensure_tag_available__parsed" '.pre_inc' 0) + 1 ))"
        __bump__ensure_tag_available__parsed="$(@set "$__bump__ensure_tag_available__parsed" '.pre_inc' "$__bump__ensure_tag_available__next")"
        ;;
      *)
        __bump__ensure_tag_available__next="$(( $(@get "$__bump__ensure_tag_available__parsed" '.patch' 0) + 1 ))"
        __bump__ensure_tag_available__parsed="$(@set "$__bump__ensure_tag_available__parsed" '.patch' "$__bump__ensure_tag_available__next")"
        ;;
    esac

    __bump__ensure_tag_available__version="$(__bump__format_version "$__bump__ensure_tag_available__parsed")"
  done

  echo "$__bump__ensure_tag_available__version"
}

: <<'FUN'
Finds the next available dev increment for a given target release by
scanning existing git tags. Falls back to 1 when no git repo is
available or no prior dev tags exist.

  __bump__next_dev_inc <major> <minor> <patch>
FUN
__bump__next_dev_inc() {
  __bump__next_dev_inc__prefix="$1.$2.$3-dev."

  # Both tag forms count, since a repository may carry either or be mid-move.
  __bump__next_dev_inc__max="$(git tag -l "${__bump__next_dev_inc__prefix}*" "v${__bump__next_dev_inc__prefix}*" 2>/dev/null \
    | sed "s|^v\{0,1\}${__bump__next_dev_inc__prefix}||" \
    | sort -rn \
    | head -1)"

  echo "$(( ${__bump__next_dev_inc__max:-0} + 1 ))"
}

: <<'FUN'
Convenience wrapper: computes __bump__next_dev_inc for the major.minor.patch
target carried by a version struct.
FUN
__bump__next_dev_inc_for() {
  @let "$1" __bump__next_dev_inc_for__ major minor patch
  __bump__next_dev_inc "$__bump__next_dev_inc_for__major" "$__bump__next_dev_inc_for__minor" "$__bump__next_dev_inc_for__patch"
  __bump__next_dev_inc_for__status=$?
  @unlet __bump__next_dev_inc_for__ major minor patch
  return "$__bump__next_dev_inc_for__status"
}
