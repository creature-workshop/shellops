#!/usr/bin/env bash

:<<'DOC'
API for label taxonomy: merging org-wide base labels with per-repo extensions.

Produces a combined label set from two sources:
  1. Base definitions (schema/labels.base.json) -- org-wide categories with colors
  2. Repo extensions (manifest.json .labels)   -- per-repo items and net-new categories

Repo categories use one of two forms:
  Flat form:  {"cli": "CLI tools", "lib": "Libraries"}
  Full form:  {"color": "#4477aa", "items": {"cli": "CLI tools"}}

Flat form extends an existing base category. Full form is for net-new categories
that need a color. The forms are distinguished by checking whether .items is an object.

Merge rules:
  - Base color is authoritative (repo cannot override it)
  - Items are unioned; repo descriptions win on conflict
  - Net-new categories without a color are rejected

Accessed via manifest_get("labels"), which delegates to merged_labels().
DOC

__labels_api__BASE_FILE="$SHELLOPS_DIR/schema/labels.base.json"

:<<'DOC'
Returns the fully merged label set as a JSON object.

Usage: merged_labels
DOC
function merged_labels() {
  local base repo_labels

  base="$(__labels_api__load_base)" || return 1
  repo_labels="$(__labels_api__load_repo_labels)"

  __labels_api__validate "$base" "$repo_labels" || return 1
  __labels_api__merge "$base" "$repo_labels"
}

# ── Data loading ─────────────────────────────────────────────────────

function __labels_api__load_base() {
  if [[ ! -f "$__labels_api__BASE_FILE" ]]; then
    error "Base label file not found: $__labels_api__BASE_FILE"
    return 1
  fi
  cat "$__labels_api__BASE_FILE"
}

function __labels_api__load_repo_labels() {
  local manifest
  manifest="$(cat "$PROJ/manifest.json")"
  jq_get "$manifest" '.labels' '{}'
}

# ── Validation ───────────────────────────────────────────────────────

function __labels_api__validate() {
  local base="$1" repo_labels="$2"
  local entries missing count

  entries="$(jq_dump "$repo_labels" '[to_entries[]]')"
  missing="$(jq_reduce __labels_api__find_missing_colors "$entries" '[]' "$base")"
  count="$(jq_len "$missing")"

  if ((count > 0)); then
    error "Label categories not in base and missing color: $(jq_join "$missing" ", ")"
    return 1
  fi
}

function __labels_api__find_missing_colors() {
  local acc="$1" entry="$2" base="$3"
  local key base_cat

  key="$(jq_get "$entry" '.key')"
  base_cat="$(jq_get "$base" ".\"$key\"")"

  if jq_defined "$base_cat"; then
    echo "$acc"
    return
  fi

  local value
  value="$(jq_get "$entry" '.value')"

  if [[
    "$(jq_typeof "$value" '.items')" != "object" ||
    "$(jq_typeof "$value" '.color')" != "string"
  ]]; then
    jq_push "$acc" "\"$key\""
    return
  fi

  echo "$acc"
}

# ── Merge ────────────────────────────────────────────────────────────

function __labels_api__merge() {
  local base="$1" repo_labels="$2"
  local entries

  entries="$(jq_dump "$repo_labels" '[to_entries[]]')"
  jq_reduce __labels_api__merge_category "$entries" "$base"
}

:<<'DOC'
jq_reduce callback. Normalizes each repo category (flat vs full form),
then either merges items into an existing base category or adds a net-new one.
DOC
function __labels_api__merge_category() {
  local acc="$1" entry="$2"
  local key value items color

  key="$(jq_get "$entry" '.key')"
  value="$(jq_get "$entry" '.value')"

  if [[ "$(jq_typeof "$value" '.items')" == "object" ]]; then
    items="$(jq_get "$value" '.items')"
    color="$(jq_get "$value" '.color')"
  else
    items="$value"
    color=""
  fi

  local existing
  existing="$(jq_get "$acc" ".\"$key\"")"

  if jq_defined "$existing"; then
    __labels_api__merge_existing "$acc" "$key" "$existing" "$items"
  else
    __labels_api__add_new "$acc" "$key" "$color" "$items"
  fi
}

function __labels_api__merge_existing() {
  local acc="$1" key="$2" existing="$3" items="$4"
  local existing_items merged_items

  existing_items="$(jq_get "$existing" '.items')"
  merged_items="$(jq_merge "$existing_items" "$items")"

  jq_set "$acc" ".\"$key\".items" "$merged_items"
}

function __labels_api__add_new() {
  local acc="$1" key="$2" color="$3" items="$4"
  local new_cat

  new_cat="$(jq_set '{}' '.color' "$color" '.items' "$items")"
  jq_set "$acc" ".\"$key\"" "$new_cat"
}
