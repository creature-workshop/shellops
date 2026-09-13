#!/bin/sh

: <<'DOC'
API for planning the next semver version from PR labels, git tags, and the
project manifest.

POSIX sh-clean (no local/[[ ]]/(( ))/arrays/namerefs): parsed versions flow
through the structs API as immutable struct strings rather than bash
associative arrays. Mutating helpers take a version struct and echo a new one;
readers take a struct and read its fields through the structs API -- mirroring
how lib/versions/api.sh models parsed versions.
DOC

import \
  "$SHELLOPS_DIR/lib/versions/api.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh"

# Maps a prerelease channel to its order rank (dev<alpha<beta<rc). Unknown
# channels rank 0. Backed by a struct literal read through @get.
__bump_api__channel_order() {
  @get '{"dev":0,"alpha":1,"beta":2,"rc":3}' "$1" 0
}

# Inverse of __bump_api__channel_order: maps an order index back to its channel
# name. Indices outside 0-3 echo nothing.
__bump_api__channel_at() {
  case "$1" in
    0) echo "dev" ;;
    1) echo "alpha" ;;
    2) echo "beta" ;;
    3) echo "rc" ;;
  esac
}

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

: <<'DOC'
Prints the channel a merge carrying no channel label plans on a clean
version, as manifest.json's default-channel declares it: dev or stable, and
dev when the manifest is silent, a repository with no manifest included. A
manifest that is present has to read; any other value fails.
DOC
default_channel() {
  if @is_false "$(manifest_present)"; then
    __bump_api__check_channel ""
    return
  fi

  __default_channel__channel="$(manifest_get default_channel)" || return 1
  __bump_api__check_channel "$__default_channel__channel"
}

: <<'DOC'
Prints the channel $1 when it is one a merge may default to, dev or stable;
fails naming the value otherwise. An empty value reads as dev, so a caller
that was handed nothing gets the manifest's own default.
DOC
__bump_api__check_channel() {
  case "${1:-dev}" in
    dev|stable)
      printf '%s\n' "${1:-dev}"
      ;;
    *)
      error "default-channel must be dev or stable, not '$1'"
      return 1
      ;;
  esac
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
Validates that no contradictory meta labels are present.

Returns 0 on success, 1 on conflict with a message describing the issue.

Usage: validate_meta_labels "$labels"
DOC
validate_meta_labels() {
  __validate_meta_labels__labels="$1"
  __validate_meta_labels__count=0
  __validate_meta_labels__found=""

  if @is_true "$(__bump_api__has_label "$__validate_meta_labels__labels" "meta/experimental")"; then
    __validate_meta_labels__found="${__validate_meta_labels__found:+$__validate_meta_labels__found,}meta/experimental"
    __validate_meta_labels__count=$((__validate_meta_labels__count + 1))
  fi
  if @is_true "$(__bump_api__has_label "$__validate_meta_labels__labels" "meta/promote")"; then
    __validate_meta_labels__found="${__validate_meta_labels__found:+$__validate_meta_labels__found,}meta/promote"
    __validate_meta_labels__count=$((__validate_meta_labels__count + 1))
  fi
  if @is_true "$(__bump_api__has_label "$__validate_meta_labels__labels" "meta/release")"; then
    __validate_meta_labels__found="${__validate_meta_labels__found:+$__validate_meta_labels__found,}meta/release"
    __validate_meta_labels__count=$((__validate_meta_labels__count + 1))
  fi

  if [ "$__validate_meta_labels__count" -gt 1 ]; then
    error "Contradictory meta labels: $__validate_meta_labels__found. Only one version-transition label is allowed per PR."
    return 1
  fi
}

: <<'DOC'
Folds the label arrays of every merged code review into a single
de-duplicated JSON array.

Pure function: no side effects, no API calls. Takes a JSON array of
merged-code-review records -- each shaped {iid, merged_at, labels:[...]}, where
.labels is the array of label name strings -- unions every record's labels and
removes duplicates, yielding one label array.

The union + de-dup matches how the bump logic reads labels:
__bump_api__infer_bump_level is presence-based (a single max bump), so N feature
code reviews collapse to one minor, and a label repeated across code reviews
(e.g. meta/promote on two) does not false-trip validate_meta_labels, which
counts distinct meta labels.

Usage: aggregate_code_review_labels "$merged_code_reviews_json"  # -> ["type/feature","crit/breaking"]
DOC
aggregate_code_review_labels() {
  __aggregate_code_review_labels__label_lists="$(@pluck "$1" '.labels')"
  __aggregate_code_review_labels__union="$(@reduce __bump_api__concat_labels "$__aggregate_code_review_labels__label_lists" "$(@arr)")"
  @unique "$__aggregate_code_review_labels__union"
}

: <<'DOC'
@reduce callback: appends one code review's label array onto the running union.
DOC
__bump_api__concat_labels() {
  @concat "$1" "$2"
}

: <<'DOC'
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
DOC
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

__bump_api__infer_bump_level() {
  __bump_api__infer_bump_level__labels="$1"
  __bump_api__infer_bump_level__version="$2"

  __bump_api__infer_bump_level__raw_level="patch"

  if @is_true "$(__bump_api__has_any_label "$__bump_api__infer_bump_level__labels" "crit/breaking" "crit/removal")"; then
    __bump_api__infer_bump_level__raw_level="major"
  elif @is_true "$(__bump_api__has_any_label "$__bump_api__infer_bump_level__labels" "type/feature" "area/new")"; then
    __bump_api__infer_bump_level__raw_level="minor"
  fi

  __bump_api__apply_pre10_ceiling "$__bump_api__infer_bump_level__raw_level" "$__bump_api__infer_bump_level__version"
}

__bump_api__apply_pre10_ceiling() {
  __bump_api__apply_pre10_ceiling__level="$1"
  __bump_api__apply_pre10_ceiling__version="$2"

  __bump_api__apply_pre10_ceiling__major="$(@get "$__bump_api__apply_pre10_ceiling__version" '.major')"
  if [ "$__bump_api__apply_pre10_ceiling__level" = "major" ] && [ "$__bump_api__apply_pre10_ceiling__major" = "0" ]; then
    echo "minor"
    return
  fi

  echo "$__bump_api__apply_pre10_ceiling__level"
}

# Takes a version struct + options; echoes the struct with the requested
# prerelease channel applied.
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

: <<'DOC'
Takes a clean version struct, the labels, the bump level and the default
channel; echoes the planned struct. The labels or the channel put the plan on
the dev track (__bump_api__opens_dev_series); otherwise it is the clean
version at the level.
DOC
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

: <<'DOC'
Prints true when a merge from a clean version opens a dev series rather than
cutting a release: meta/experimental asks for one on either channel, and the
dev channel gives one to every merge not carrying meta/release. Prints false
otherwise: the stable channel with no meta/experimental, or meta/release on
either.

  __bump_api__opens_dev_series '["type/fix"]' dev              ->  true
  __bump_api__opens_dev_series '["type/fix"]' stable           ->  false
  __bump_api__opens_dev_series '["meta/experimental"]' stable  ->  true
  __bump_api__opens_dev_series '["meta/release"]' dev          ->  false
DOC
__bump_api__opens_dev_series() {
  __bump_api__opens_dev_series__labels="$1"
  __bump_api__opens_dev_series__channel="$2"

  if @is_true "$(__bump_api__has_label "$__bump_api__opens_dev_series__labels" "meta/experimental")"; then
    @true
    return
  fi

  if @is_true "$(__bump_api__has_label "$__bump_api__opens_dev_series__labels" "meta/release")"; then
    @false
    return
  fi

  if [ "$__bump_api__opens_dev_series__channel" = "dev" ]; then
    @true
    return
  fi

  @false
}

: <<'DOC'
Takes a clean version struct and the bump level; echoes the struct bumped at
the level with the dev series opened.

  __bump_api__plan_dev <0.63.3> patch  ->  <0.63.4-dev.1>
DOC
__bump_api__plan_dev() {
  __bump_api__plan_dev__version="$(__bump_api__apply_bump "$1" "$2")"
  @set "$__bump_api__plan_dev__version" '.pre_type' "dev" '.pre_inc' 1
}

: <<'DOC'
Takes a clean version struct and the bump level; echoes the clean version
bumped at the level, the release a promotion or the stable channel cuts.

  __bump_api__plan_release <0.63.3> minor  ->  <0.64.0>
DOC
__bump_api__plan_release() {
  __bump_api__apply_bump "$1" "$2"
}

# Takes a version struct + labels + bump level; echoes the planned struct.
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

# Takes a version struct; echoes the struct promoted to the next channel (or
# stripped to stable when promoting past rc).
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

# Returns 0 when the inferred bump level outranks the current prerelease
# target level (and a retarget is therefore needed).
__bump_api__needs_retarget() {
  __bump_api__needs_retarget__version="$1"
  __bump_api__needs_retarget__level="$2"

  __bump_api__needs_retarget__current_level="$(__bump_api__current_target_level "$__bump_api__needs_retarget__version")"

  __bump_api__needs_retarget__bump_rank="$(__bump_api__level_rank "$__bump_api__needs_retarget__level")"
  __bump_api__needs_retarget__current_rank="$(__bump_api__level_rank "$__bump_api__needs_retarget__current_level")"
  [ "$__bump_api__needs_retarget__bump_rank" -gt "$__bump_api__needs_retarget__current_rank" ]
}

# Takes a version struct + bump level; echoes the struct retargeted to a fresh
# dev.1 at the bumped base.
__bump_api__retarget() {
  __bump_api__retarget__version="$1"
  __bump_api__retarget__level="$2"

  __bump_api__retarget__version="$(@set "$__bump_api__retarget__version" '.pre_type' "" '.pre_inc' "")"
  __bump_api__retarget__version="$(__bump_api__reset_to_base "$__bump_api__retarget__version")"
  __bump_api__retarget__version="$(__bump_api__apply_bump "$__bump_api__retarget__version" "$__bump_api__retarget__level")"

  @set "$__bump_api__retarget__version" '.pre_type' "dev" '.pre_inc' 1
}

# Takes a version struct; echoes the struct rewound by one increment of its
# current target level (so a subsequent apply_bump lands on the same number).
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

__bump_api__current_target_level() {
  @let "$1" __bump_api__current_target_level__ patch minor
  @defined "$__bump_api__current_target_level__patch" || __bump_api__current_target_level__patch=0
  @defined "$__bump_api__current_target_level__minor" || __bump_api__current_target_level__minor=0

  if [ "$__bump_api__current_target_level__patch" -gt 0 ]; then
    echo "patch"
  elif [ "$__bump_api__current_target_level__minor" -gt 0 ]; then
    echo "minor"
  else
    echo "major"
  fi
  @unlet __bump_api__current_target_level__ patch minor
}

__bump_api__level_rank() {
  case "$1" in
    patch) echo 1 ;;
    minor) echo 2 ;;
    major) echo 3 ;;
    *) echo 0 ;;
  esac
}

: <<'DOC'
Finds the next available dev increment for a given target release by
scanning existing git tags. Falls back to 1 when no git repo is
available or no prior dev tags exist.

  __bump_api__next_dev_inc <major> <minor> <patch>
DOC
__bump_api__next_dev_inc() {
  __bump_api__next_dev_inc__prefix="$1.$2.$3-dev."

  # Both tag forms count, since a repository may carry either or be mid-move.
  __bump_api__next_dev_inc__max="$(git tag -l "${__bump_api__next_dev_inc__prefix}*" "v${__bump_api__next_dev_inc__prefix}*" 2>/dev/null \
    | sed "s|^v\{0,1\}${__bump_api__next_dev_inc__prefix}||" \
    | sort -rn \
    | head -1)"

  echo "$(( ${__bump_api__next_dev_inc__max:-0} + 1 ))"
}

# Convenience wrapper: computes __bump_api__next_dev_inc for the major.minor.patch
# target carried by a version struct.
__bump_api__next_dev_inc_for() {
  @let "$1" __bump_api__next_dev_inc_for__ major minor patch
  __bump_api__next_dev_inc "$__bump_api__next_dev_inc_for__major" "$__bump_api__next_dev_inc_for__minor" "$__bump_api__next_dev_inc_for__patch"
  __bump_api__next_dev_inc_for__status=$?
  @unlet __bump_api__next_dev_inc_for__ major minor patch
  return "$__bump_api__next_dev_inc_for__status"
}

: <<'DOC'
Checks whether releasing from the current prerelease channel is below the
confidence gate. Emits a warning to stderr, or returns non-zero in strict mode.

  check_release_safety "$current_version" "$options"

Options JSON fields:
  .confidence_gate  - override SHELLOPS_CONFIDENCE_GATE (default: beta)
  .strict_release   - "true" to treat below-gate releases as errors
DOC
check_release_safety() {
  __check_release_safety__version="$1"
  __check_release_safety__options="$2"
  __check_release_safety__gate="${SHELLOPS_CONFIDENCE_GATE:-beta}"

  @let "$__check_release_safety__options" __check_release_safety__ confidence_gate strict_release
  @defined "$__check_release_safety__confidence_gate" \
    && __check_release_safety__gate="$__check_release_safety__confidence_gate"

  __check_release_safety__parsed="$(parse_version "$__check_release_safety__version")" || return 0

  __check_release_safety__pre_type="$(@get "$__check_release_safety__parsed" '.pre_type' '')"
  @defined "$__check_release_safety__pre_type" || return 0

  if ! version_meets_confidence "$__check_release_safety__version" "$__check_release_safety__gate"; then
    __check_release_safety__message="Warning: releasing from $__check_release_safety__pre_type (below $__check_release_safety__gate confidence)"

    if [ "$__check_release_safety__strict_release" = "true" ]; then
      error "$__check_release_safety__message"
      return 1
    fi

    warn "$__check_release_safety__message"
  fi
  __check_release_safety__status=$?
  @unlet __check_release_safety__ confidence_gate strict_release
  return "$__check_release_safety__status"
}

__bump_api__is_release_bump() {
  @succeeds @defined "$(__bump_api__release_type "$1")"
}

__bump_api__is_prerelease_bump() {
  @succeeds @defined "$(__bump_api__prerelease_type "$1")"
}

__bump_api__is_releasing_prerelease() {
  __bump_api__is_releasing_prerelease__version="$1"
  __bump_api__is_releasing_prerelease__options="$2"

  __bump_api__is_releasing_prerelease__pre_type="$(@get "$__bump_api__is_releasing_prerelease__version" '.pre_type' '')"
  __bump_api__is_releasing_prerelease__release_requested="$(__bump_api__release_requested "$__bump_api__is_releasing_prerelease__options")"
  if @defined "$__bump_api__is_releasing_prerelease__pre_type" && @is_true "$__bump_api__is_releasing_prerelease__release_requested"; then
    @true
  else
    @false
  fi
}

__bump_api__release_type() {
  @get "$1" '.release_type' ''
}

__bump_api__prerelease_type() {
  @get "$1" '.prerelease_type' ''
}

__bump_api__release_requested() {
  @get "$1" '.release' 'false'
}

# Takes a version struct + level (major|minor|patch); echoes the bumped struct.
# An unknown level echoes the struct unchanged.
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

# Takes a version struct; echoes the struct with any prerelease suffix removed.
__bump_api__clear_prerelease() {
  @set "$1" '.pre_type' "" '.pre_inc' ""
}

# Takes a version struct; echoes its canonical version string.
__bump_api__format_version() {
  @let "$1" __bump_api__format_version__ major minor patch pre_type pre_inc

  if @defined "$__bump_api__format_version__pre_type"; then
    echo "$__bump_api__format_version__major.$__bump_api__format_version__minor.$__bump_api__format_version__patch-$__bump_api__format_version__pre_type.$__bump_api__format_version__pre_inc"
  else
    echo "$__bump_api__format_version__major.$__bump_api__format_version__minor.$__bump_api__format_version__patch"
  fi
  @unlet __bump_api__format_version__ major minor patch pre_type pre_inc
}

: <<'DOC'
Advances past any existing tags to find an available version slot.
Handles orphaned tags that git describe can't see but git tag -l can.
Respects the requested bump level when incrementing.
DOC
__bump_api__ensure_tag_available() {
  __bump_api__ensure_tag_available__version="$1"
  __bump_api__ensure_tag_available__options="$2"

  __bump_api__ensure_tag_available__parsed="$(parse_version "$__bump_api__ensure_tag_available__version")"
  __bump_api__ensure_tag_available__pre_type="$(@get "$__bump_api__ensure_tag_available__parsed" '.pre_type' '')"

  if @defined "$__bump_api__ensure_tag_available__pre_type"; then
    __bump_api__ensure_tag_available__level="pre"
  else
    __bump_api__ensure_tag_available__level="$(__bump_api__release_type "$__bump_api__ensure_tag_available__options")"
    [ -z "$__bump_api__ensure_tag_available__level" ] && __bump_api__ensure_tag_available__level="patch"
  fi

  while @is_true "$(__bump_api__tag_exists "$__bump_api__ensure_tag_available__version")"; do
    log "Tag ${__bump_api__ensure_tag_available__version} already exists, advancing..."
    case "$__bump_api__ensure_tag_available__level" in
      major)
        __bump_api__ensure_tag_available__next="$(( $(@get "$__bump_api__ensure_tag_available__parsed" '.major' 0) + 1 ))"
        __bump_api__ensure_tag_available__parsed="$(@set "$__bump_api__ensure_tag_available__parsed" '.major' "$__bump_api__ensure_tag_available__next" '.minor' 0 '.patch' 0)"
        ;;
      minor)
        __bump_api__ensure_tag_available__next="$(( $(@get "$__bump_api__ensure_tag_available__parsed" '.minor' 0) + 1 ))"
        __bump_api__ensure_tag_available__parsed="$(@set "$__bump_api__ensure_tag_available__parsed" '.minor' "$__bump_api__ensure_tag_available__next" '.patch' 0)"
        ;;
      pre)
        __bump_api__ensure_tag_available__next="$(( $(@get "$__bump_api__ensure_tag_available__parsed" '.pre_inc' 0) + 1 ))"
        __bump_api__ensure_tag_available__parsed="$(@set "$__bump_api__ensure_tag_available__parsed" '.pre_inc' "$__bump_api__ensure_tag_available__next")"
        ;;
      *)
        __bump_api__ensure_tag_available__next="$(( $(@get "$__bump_api__ensure_tag_available__parsed" '.patch' 0) + 1 ))"
        __bump_api__ensure_tag_available__parsed="$(@set "$__bump_api__ensure_tag_available__parsed" '.patch' "$__bump_api__ensure_tag_available__next")"
        ;;
    esac

    __bump_api__ensure_tag_available__version="$(__bump_api__format_version "$__bump_api__ensure_tag_available__parsed")"
  done

  echo "$__bump_api__ensure_tag_available__version"
}

:<<'DOC'
Prints the struct boolean for whether a tag records the version, bare or
v-prefixed.

Usage: if @is_true "$(__bump_api__tag_exists "1.2.3")"; then ... fi
DOC
__bump_api__tag_exists() {
  git tag -l "$1" "v$1" | @succeeds grep -q .
}

:<<'DOC'
Prints the struct boolean for whether the label name $2 is an element of the
JSON label array $1.

Usage: if @is_true "$(__bump_api__has_label "$labels" "meta/release")"; then ... fi
DOC
__bump_api__has_label() {
  @succeeds @defined "$(@find __bump_api__label_eq "$1" "$2")"
}

:<<'DOC'
@find predicate: true when a label element equals the target name.

  $1 element (wrapped)   $2 target label
DOC
__bump_api__label_eq() {
  [ "$(@unwrap "$1")" = "$2" ]
}

:<<'DOC'
Prints the struct boolean for whether any of the label names $2.. is an element
of the JSON label array $1.

Usage: if @is_true "$(__bump_api__has_any_label "$labels" "crit/breaking" "crit/removal")"; then ... fi
DOC
__bump_api__has_any_label() {
  __bump_api__has_any_label__labels="$1"
  shift
  for __bump_api__has_any_label__label in "$@"; do
    if @is_true "$(__bump_api__has_label "$__bump_api__has_any_label__labels" "$__bump_api__has_any_label__label")"; then
      @true
      return
    fi
  done
  @false
}
