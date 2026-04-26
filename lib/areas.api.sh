#!/usr/bin/env bash

:<<'DOC'
API for filesystem-driven area label generation.

Scans a repo's source directory tree and produces area definitions that feed
into the label taxonomy. Optionally merges with manual overrides from
manifest.json's "areas.overrides" block.

Designed to replace hand-maintained labels.area items with auto-discovered
directory-based areas, while still supporting virtual areas (overrides that
don't map to a physical directory).
DOC

:<<'DOC'
Loads the areas config from manifest.json. Returns the JSON object or "null".

Usage: load_areas_config
DOC
function load_areas_config() {
  jq -c '.areas // null' < "$PROJ/manifest.json"
}

:<<'DOC'
Returns true (0) if the manifest has an areas config block.

Usage: has_areas_config
DOC
function has_areas_config() {
  local config
  config="$(load_areas_config)"
  jq_defined "$config"
}

# ── Scanning ──────────────────────────────────────────────────────────

:<<'DOC'
Scans directories under a source path up to the given depth.

Returns a JSON object keyed by area name (directory basename) with default
metadata: {"paths": ["<relative_path>"], "tests": []}.

Usage: scan_areas "$source" "$depth"
DOC
function scan_areas() {
  local source="$1" depth="$2"
  local base_dir

  base_dir="$(__areas_api__resolve_source "$source")"
  if [[ ! -d "$base_dir" ]]; then
    error "areas.source directory not found: $source (resolved to $base_dir)"
    return 1
  fi

  __areas_api__scan_at_depth "$base_dir" "$source" "$depth"
}

function __areas_api__resolve_source() {
  local source="$1"

  if [[ "$source" = /* ]]; then
    echo "$source"
  else
    echo "$PROJ/$source"
  fi
}

function __areas_api__scan_at_depth() {
  local base_dir="$1" depth="$3"
  local dir_paths

  dir_paths="$(__areas_api__dir_paths_at_depth "$base_dir" "$depth")"
  jq_reduce __areas_api__add_scanned_area "$dir_paths" '{}'
}

function __areas_api__dir_paths_at_depth() {
  local base_dir="$1" depth="$2"

  find "$base_dir" -mindepth "$depth" -maxdepth "$depth" -type d |
    sort |
    jq -R -s -c 'split("\n") | map(select(length > 0))'
}

function __areas_api__add_scanned_area() {
  local acc="$1" dir_path_json="$2"
  local dir_path name rel_path area_entry

  dir_path="$(jq_unwrap "$dir_path_json")"
  name="$(basename "$dir_path")"
  rel_path="$(__areas_api__relative_path "$dir_path" "$PROJ")"

  area_entry="$(jq_set '{}' \
    '.paths' "[\"$rel_path\"]" \
    '.tests' '[]')"

  jq_set "$acc" ".\"$name\"" "$area_entry"
}

function __areas_api__relative_path() {
  local full="$1" base="$2"
  local rel="${full#"$base"/}"
  rel="${rel#./}"
  echo "$rel"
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
function merge_area_overrides() {
  local scanned="$1" overrides="$2"

  if ! jq_defined "$overrides" || [[ "$overrides" == "{}" ]]; then
    echo "$scanned"
    return
  fi

  local entries
  entries="$(jq_entries "$overrides")"
  jq_reduce __areas_api__apply_override "$entries" "$scanned"
}

function __areas_api__apply_override() {
  local acc="$1" entry="$2"
  local name override_value

  name="$(jq_get "$entry" '.key')"
  override_value="$(jq_get "$entry" '.value')"

  local paths tests
  paths="$(jq_get "$override_value" '.paths' '[]')"
  tests="$(jq_get "$override_value" '.tests' '[]')"

  local area_entry
  area_entry="$(jq_set '{}' '.paths' "$paths" '.tests' "$tests")"
  jq_set "$acc" ".\"$name\"" "$area_entry"
}

# ── Orchestration ─────────────────────────────────────────────────────

:<<'DOC'
Computes the canonical area set from a manifest areas config.

Reads source/depth/overrides, runs the scan, merges overrides, and returns
the final area definitions.

Usage: compute_areas "$areas_config"
DOC
function compute_areas() {
  local config="$1"
  local source depth overrides scanned

  source="$(jq_get "$config" '.source')"
  depth="$(jq_get "$config" '.depth')"
  overrides="$(jq_get "$config" '.overrides' 'null')"

  scanned="$(scan_areas "$source" "$depth")" || return 1
  merge_area_overrides "$scanned" "$overrides"
}

:<<'DOC'
Converts a canonical area set into the flat {"name": "description"} format
that merged_labels() expects for injection into the area category.

Description is auto-generated from the area's paths.

Usage: areas_to_label_items "$canonical_areas"
DOC
function areas_to_label_items() {
  local areas="$1"
  local entries

  entries="$(jq_entries "$areas")"
  jq_reduce __areas_api__area_to_label_item "$entries" '{}'
}

function __areas_api__area_to_label_item() {
  local acc="$1" entry="$2"
  local name paths description

  name="$(jq_get "$entry" '.key')"
  paths="$(jq_get "$entry" '.value.paths')"
  description="$(jq_join "$paths" ", ")"

  jq_set "$acc" ".\"$name\"" "Source: $description"
}
