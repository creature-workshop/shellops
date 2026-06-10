#!/bin/sh

:<<'DOC'
API for filesystem-driven area label generation.

Scans a repo's source directory tree and produces area definitions that feed
into the label taxonomy. Optionally merges with manual overrides from
manifest.json's "areas.overrides" block.

Designed to replace hand-maintained labels.area items with auto-discovered
directory-based areas, while still supporting virtual areas (overrides that
don't map to a physical directory).
DOC

import "$SHELLOPS_DIR/lib/string/api.sh"

__areas_api__EMPTY_AREAS='{}'

:<<'DOC'
Loads the areas config from manifest.json. Returns the JSON object or "null".

Usage: load_areas_config
DOC
load_areas_config() {
  __load_areas_config__manifest="$(cat "$PROJ/manifest.json")"
  __load_areas_config__config="$(@get "$__load_areas_config__manifest" '.areas' 'null')"
  @compact "$__load_areas_config__config"
}

:<<'DOC'
Returns true (0) if the manifest has an areas config block.

Usage: has_areas_config
DOC
has_areas_config() {
  @defined "$(load_areas_config)"
}

# ── Scanning ──────────────────────────────────────────────────────────

:<<'DOC'
Scans directories under a source path up to the given depth.

Returns a JSON object keyed by area name (directory basename) with default
metadata: {"paths": ["<relative_path>"], "tests": []}.

Usage: scan_areas "$source" "$depth"
DOC
scan_areas() {
  if ! __areas_api__is_scan_enabled "$1" "$2"; then
    echo "$__areas_api__EMPTY_AREAS"
    return
  fi

  __scan_areas__base_dir="$(__areas_api__resolve_source "$1")"
  __areas_api__scan_at_depth "$__scan_areas__base_dir" "$2"
}

__areas_api__is_scan_enabled() {
  if [ -z "$1" ] || [ "$1" = "null" ]; then
    return 1
  fi

  case "$2" in
    *[!0-9]*|'') return 1 ;;
  esac

  if [ "$2" -lt 1 ]; then
    return 1
  fi

  [ -d "$(__areas_api__resolve_source "$1")" ]
}

__areas_api__resolve_source() {
  case "$1" in
    /*) echo "$1" ;;
    *)  echo "$PROJ/$1" ;;
  esac
}

__areas_api__scan_at_depth() {
  __areas_api__scan_at_depth__dir_paths="$(__areas_api__dir_paths_at_depth "$1" "$2")"
  @reduce __areas_api__add_scanned_area "$__areas_api__scan_at_depth__dir_paths" '{}' "$__areas_api__scan_at_depth__dir_paths"
}

__areas_api__dir_paths_at_depth() {
  __areas_api__dir_paths_at_depth__paths="$(__areas_api__walk_dirs "$1" "$2" 0 | sort)"
  @split "$__areas_api__dir_paths_at_depth__paths"
}

__areas_api__walk_dirs() {
  __areas_api__walk_dirs__dir_path="$1"
  __areas_api__walk_dirs__target_depth="$2"
  __areas_api__walk_dirs__current_depth="$3"

  if [ "$__areas_api__walk_dirs__current_depth" -eq "$__areas_api__walk_dirs__target_depth" ]; then
    if ! __areas_api__has_scannable_file "$__areas_api__walk_dirs__dir_path"; then
      return
    fi

    echo "$__areas_api__walk_dirs__dir_path"
    return
  fi

  @foreach __areas_api__walk_child_dir \
    "$(__areas_api__child_dirs "$__areas_api__walk_dirs__dir_path")" \
    "$__areas_api__walk_dirs__target_depth" \
    "$((__areas_api__walk_dirs__current_depth + 1))"
}

__areas_api__walk_child_dir() {
  __areas_api__walk_child_dir__child_dir="$(@unwrap "$1")"
  if __areas_api__should_skip_dir "$__areas_api__walk_child_dir__child_dir"; then
    return 0
  fi

  __areas_api__walk_dirs "$__areas_api__walk_child_dir__child_dir" "$2" "$3"
}

__areas_api__has_scannable_file() {
  __areas_api__has_scannable_file__file="$(@find __areas_api__file_is_scannable "$(__areas_api__child_files "$1")")"
  if @defined "$__areas_api__has_scannable_file__file"; then
    return 0
  fi

  __areas_api__has_scannable_file__dir="$(@find __areas_api__dir_contains_scannable_file "$(__areas_api__child_dirs "$1")")"
  @defined "$__areas_api__has_scannable_file__dir"
}

__areas_api__file_is_scannable() {
  ! __areas_api__should_skip_file "$(@unwrap "$1")"
}

__areas_api__dir_contains_scannable_file() {
  __areas_api__dir_contains_scannable_file__child_dir="$(@unwrap "$1")"
  if __areas_api__should_skip_dir "$__areas_api__dir_contains_scannable_file__child_dir"; then
    return 1
  fi

  __areas_api__has_scannable_file "$__areas_api__dir_contains_scannable_file__child_dir"
}

__areas_api__child_dirs() {
  __areas_api__child_paths "$1" d
}

__areas_api__child_files() {
  __areas_api__child_paths "$1" f
}

__areas_api__child_paths() {
  __areas_api__child_paths__paths="$(find "$1" -mindepth 1 -maxdepth 1 -type "$2" -print | sort)"
  @split "$__areas_api__child_paths__paths"
}

__areas_api__should_skip_dir() {
  case "$(basename "$1")" in
    .*) return 0 ;;
  esac

  __areas_api__is_git_ignored_dir "$1"
}

__areas_api__should_skip_file() {
  case "$(basename "$1")" in
    .*) return 0 ;;
  esac

  __areas_api__is_git_ignored_path "$1"
}

__areas_api__is_git_ignored_dir() {
  case "$1" in
    "$PROJ"/*) ;;
    *) return 1 ;;
  esac

  __areas_api__is_git_ignored_dir__rel_path="$(__areas_api__relative_path "$1" "$PROJ")"
  __areas_api__is_git_ignored_path "$1" ||
  git -C "$PROJ" check-ignore -q -- "$__areas_api__is_git_ignored_dir__rel_path/" 2>/dev/null
}

__areas_api__is_git_ignored_path() {
  case "$1" in
    "$PROJ"/*) ;;
    *) return 1 ;;
  esac

  __areas_api__is_git_ignored_path__rel_path="$(__areas_api__relative_path "$1" "$PROJ")"
  git -C "$PROJ" check-ignore -q -- "$__areas_api__is_git_ignored_path__rel_path" 2>/dev/null
}

__areas_api__add_scanned_area() {
  __areas_api__add_scanned_area__dir_path="$(@unwrap "$2")"
  __areas_api__add_scanned_area__name="$(__areas_api__area_name "$__areas_api__add_scanned_area__dir_path" "$3")"
  __areas_api__add_scanned_area__rel_path="$(__areas_api__relative_path "$__areas_api__add_scanned_area__dir_path" "$PROJ")"

  __areas_api__add_scanned_area__area_entry="$(@set '{}' \
    '.paths' "[\"$__areas_api__add_scanned_area__rel_path\"]" \
    '.tests' '[]')"

  @set "$1" ".\"$__areas_api__add_scanned_area__name\"" "$__areas_api__add_scanned_area__area_entry"
}

__areas_api__area_name() {
  __areas_api__area_name__rel_path="$(__areas_api__relative_path "$1" "$PROJ")"
  __areas_api__area_name__part_count="$(__areas_api__path_part_count "$__areas_api__area_name__rel_path")"

  __areas_api__area_name__suffix_len=1
  while [ "$__areas_api__area_name__suffix_len" -le "$__areas_api__area_name__part_count" ]; do
    __areas_api__area_name__candidate="$(__areas_api__path_suffix_name "$__areas_api__area_name__rel_path" "$__areas_api__area_name__suffix_len")"
    if __areas_api__is_unique_area_name "$__areas_api__area_name__candidate" "$__areas_api__area_name__suffix_len" "$2"; then
      echo "$__areas_api__area_name__candidate"
      return
    fi
    __areas_api__area_name__suffix_len=$((__areas_api__area_name__suffix_len + 1))
  done

  string_replace "$__areas_api__area_name__rel_path" "/" "-"
}

__areas_api__path_part_count() {
  # Split on '/' via the positional parameters in a subshell so the IFS and
  # globbing changes stay contained.
  (
    IFS='/'
    set -f
    # shellcheck disable=SC2086
    set -- $1
    echo "$#"
  )
}

__areas_api__path_suffix_name() {
  # Keep the last <suffix_len> path components and join them with '-'
  # (IFS-driven "$*" join in a subshell).
  (
    suffix_len="$2"
    IFS='/'
    set -f
    # shellcheck disable=SC2086
    set -- $1
    shift $(( $# - suffix_len ))
    IFS='-'
    printf '%s\n' "$*"
  )
}

__areas_api__is_unique_area_name() {
  __areas_api__is_unique_area_name__match_count="$(@reduce __areas_api__count_area_name_match "$3" 0 "$1" "$2")"

  [ "$__areas_api__is_unique_area_name__match_count" -eq 1 ]
}

__areas_api__count_area_name_match() {
  __areas_api__count_area_name_match__dir_path="$(@unwrap "$2")"
  __areas_api__count_area_name_match__rel_path="$(__areas_api__relative_path "$__areas_api__count_area_name_match__dir_path" "$PROJ")"
  __areas_api__count_area_name_match__other="$(__areas_api__path_suffix_name "$__areas_api__count_area_name_match__rel_path" "$4")"

  if [ "$3" = "$__areas_api__count_area_name_match__other" ]; then
    echo $(($1 + 1))
    return
  fi

  echo "$1"
}

__areas_api__relative_path() {
  __areas_api__relative_path__rel="${1#"$2"/}"
  __areas_api__relative_path__rel="${__areas_api__relative_path__rel#./}"
  echo "$__areas_api__relative_path__rel"
}

# ── Override merging ──────────────────────────────────────────────────

:<<'DOC'
Combines scanned areas with manual overrides from the manifest.

Rules:
  - Override matches scanned area -> replace paths and tests
  - Override has no matching scanned area -> add as virtual area
  - Scanned area with no override -> keep defaults

Usage: merge_area_overrides "$scanned" "$overrides"
DOC
merge_area_overrides() {
  if ! @defined "$2" || [ "$2" = "{}" ]; then
    echo "$1"
    return
  fi

  __merge_area_overrides__entries="$(@entries "$2")"
  @reduce __areas_api__apply_override "$__merge_area_overrides__entries" "$1"
}

__areas_api__apply_override() {
  __areas_api__apply_override__name="$(@get "$2" '.key')"
  __areas_api__apply_override__value="$(@get "$2" '.value')"

  __areas_api__apply_override__paths="$(@get "$__areas_api__apply_override__value" '.paths' '[]')"
  __areas_api__apply_override__tests="$(@get "$__areas_api__apply_override__value" '.tests' '[]')"

  __areas_api__apply_override__area_entry="$(@set '{}' '.paths' "$__areas_api__apply_override__paths" '.tests' "$__areas_api__apply_override__tests")"
  @set "$1" ".\"$__areas_api__apply_override__name\"" "$__areas_api__apply_override__area_entry"
}

# ── Orchestration ─────────────────────────────────────────────────────

:<<'DOC'
Computes the canonical area set from a manifest areas config.

Reads source/depth/overrides, runs the scan, merges overrides, and returns
the final area definitions.

Usage: compute_areas "$areas_config"
DOC
compute_areas() {
  __compute_areas__source="$(@get "$1" '.source')"
  __compute_areas__depth="$(@get "$1" '.depth')"
  __compute_areas__overrides="$(@get "$1" '.overrides' 'null')"

  if ! __areas_api__is_scan_enabled "$__compute_areas__source" "$__compute_areas__depth"; then
    echo "$__areas_api__EMPTY_AREAS"
    return
  fi

  __compute_areas__scanned="$(scan_areas "$__compute_areas__source" "$__compute_areas__depth")" || return 1
  merge_area_overrides "$__compute_areas__scanned" "$__compute_areas__overrides"
}

:<<'DOC'
Converts a canonical area set into the flat {"name": "description"} format
that merged_labels() expects for injection into the area category.

Description is auto-generated from the area's paths.

Usage: areas_to_label_items "$canonical_areas"
DOC
areas_to_label_items() {
  __areas_to_label_items__entries="$(@entries "$1")"
  @reduce __areas_api__area_to_label_item "$__areas_to_label_items__entries" '{}'
}

__areas_api__area_to_label_item() {
  __areas_api__area_to_label_item__name="$(@get "$2" '.key')"
  __areas_api__area_to_label_item__paths="$(@get "$2" '.value.paths')"
  __areas_api__area_to_label_item__description="$(@join "$__areas_api__area_to_label_item__paths" ", ")"

  @set "$1" ".\"$__areas_api__area_to_label_item__name\"" "Source: $__areas_api__area_to_label_item__description"
}
