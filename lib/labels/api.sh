#!/bin/sh

:<<'DOC'
API for label taxonomy: merging org-wide base labels with per-repo extensions.

Produces a combined label set from two sources:
  1. Base definitions (schema/labels.base.json) -- org-wide Forgejo label categories
  2. Repo extensions (manifest.json .labels)   -- per-repo items and net-new categories

Linear-only taxonomy (e.g. blizz/* triage) lives in schema/labels.linear-blizz.json and is
merged only by the Blizz triage action, not by merged_labels() / Forgejo sync.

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

Sync support:
  flatten_labels()  -- converts the merged tree into a flat [{name, color, description}] array
  diff_labels()     -- compares desired (flat) vs actual (Forgejo) and produces create/update/archive lists
DOC

import "$SHELLOPS_DIR/lib/areas/api.sh"

__labels_api__BASE_FILE="$SHELLOPS_DIR/schema/labels.base.json"

:<<'DOC'
Returns the fully merged label set as a JSON object.

When the manifest defines a "testing" config, computed area labels are injected
into the repo labels before merging. Computed areas are unioned with any
manually declared area items (computed wins on conflict).

Usage: merged_labels
DOC
merged_labels() {
  __merged_labels__base="$(__labels_api__load_base)" || return 1
  __merged_labels__repo_labels="$(__labels_api__load_repo_labels)"
  __merged_labels__repo_labels="$(__labels_api__inject_computed_areas "$__merged_labels__repo_labels")"

  __labels_api__validate "$__merged_labels__base" "$__merged_labels__repo_labels" || return 1
  __labels_api__merge "$__merged_labels__base" "$__merged_labels__repo_labels"
}

__labels_api__inject_computed_areas() {
  __labels_api__inject_computed_areas__repo_labels="$1"

  if ! has_areas_config; then
    echo "$__labels_api__inject_computed_areas__repo_labels"
    return
  fi

  __labels_api__inject_computed_areas__config="$(load_areas_config)"
  __labels_api__inject_computed_areas__canonical_areas="$(compute_areas "$__labels_api__inject_computed_areas__config")" || {
    echo "$__labels_api__inject_computed_areas__repo_labels"
    return
  }
  __labels_api__inject_computed_areas__label_items="$(areas_to_label_items "$__labels_api__inject_computed_areas__canonical_areas")"

  __labels_api__inject_computed_areas__existing_area="$(@get "$__labels_api__inject_computed_areas__repo_labels" '.area' "$(@obj)")"
  __labels_api__inject_computed_areas__merged_area="$(@merge "$__labels_api__inject_computed_areas__existing_area" "$__labels_api__inject_computed_areas__label_items")"

  @set "$__labels_api__inject_computed_areas__repo_labels" '.area' "$__labels_api__inject_computed_areas__merged_area"
}

# ── Data loading ─────────────────────────────────────────────────────

__labels_api__load_base() {
  if [ ! -f "$__labels_api__BASE_FILE" ]; then
    error "Base label file not found: $__labels_api__BASE_FILE"
    return 1
  fi
  cat "$__labels_api__BASE_FILE"
}

__labels_api__load_repo_labels() {
  __labels_api__load_repo_labels__manifest="$(cat "$PROJ/manifest.json")"
  @get "$__labels_api__load_repo_labels__manifest" '.labels' "$(@obj)"
}

# ── Validation ───────────────────────────────────────────────────────

__labels_api__validate() {
  __labels_api__validate__base="$1"
  __labels_api__validate__repo_labels="$2"

  __labels_api__validate__entries="$(@entries "$__labels_api__validate__repo_labels")"
  __labels_api__validate__missing="$(@reduce __labels_api__find_missing_colors "$__labels_api__validate__entries" "$(@arr)" "$__labels_api__validate__base")"
  __labels_api__validate__count="$(@len "$__labels_api__validate__missing")"

  if [ "$__labels_api__validate__count" -gt 0 ]; then
    error "Label categories not in base and missing color: $(@join "$__labels_api__validate__missing" ", ")"
    return 1
  fi
}

__labels_api__find_missing_colors() {
  __labels_api__find_missing_colors__acc="$1"
  __labels_api__find_missing_colors__entry="$2"
  __labels_api__find_missing_colors__base="$3"

  __labels_api__find_missing_colors__key="$(@get "$__labels_api__find_missing_colors__entry" '.key')"
  __labels_api__find_missing_colors__base_cat="$(@get "$__labels_api__find_missing_colors__base" ".\"$__labels_api__find_missing_colors__key\"")"

  if @defined "$__labels_api__find_missing_colors__base_cat"; then
    echo "$__labels_api__find_missing_colors__acc"
    return
  fi

  __labels_api__find_missing_colors__value="$(@get "$__labels_api__find_missing_colors__entry" '.value')"

  if [ "$(@typeof "$__labels_api__find_missing_colors__value" '.items')" != "object" ] ||
  [ "$(@typeof "$__labels_api__find_missing_colors__value" '.color')" != "string" ]; then
    @push "$__labels_api__find_missing_colors__acc" "\"$__labels_api__find_missing_colors__key\""
    return
  fi

  echo "$__labels_api__find_missing_colors__acc"
}

# ── Merge ────────────────────────────────────────────────────────────

__labels_api__merge() {
  __labels_api__merge__base="$1"
  __labels_api__merge__repo_labels="$2"

  __labels_api__merge__entries="$(@entries "$__labels_api__merge__repo_labels")"
  @reduce __labels_api__merge_category "$__labels_api__merge__entries" "$__labels_api__merge__base"
}

:<<'DOC'
@reduce callback. Normalizes each repo category (flat vs full form),
then either merges items into an existing base category or adds a net-new one.
DOC
__labels_api__merge_category() {
  __labels_api__merge_category__acc="$1"
  __labels_api__merge_category__entry="$2"

  __labels_api__merge_category__key="$(@get "$__labels_api__merge_category__entry" '.key')"
  __labels_api__merge_category__value="$(@get "$__labels_api__merge_category__entry" '.value')"

  if [ "$(@typeof "$__labels_api__merge_category__value" '.items')" = "object" ]; then
    __labels_api__merge_category__items="$(@get "$__labels_api__merge_category__value" '.items')"
    __labels_api__merge_category__color="$(@get "$__labels_api__merge_category__value" '.color')"
  else
    __labels_api__merge_category__items="$__labels_api__merge_category__value"
    __labels_api__merge_category__color=""
  fi

  __labels_api__merge_category__existing="$(@get "$__labels_api__merge_category__acc" ".\"$__labels_api__merge_category__key\"")"

  if @defined "$__labels_api__merge_category__existing"; then
    __labels_api__merge_existing "$__labels_api__merge_category__acc" "$__labels_api__merge_category__key" "$__labels_api__merge_category__existing" "$__labels_api__merge_category__items"
  else
    __labels_api__add_new "$__labels_api__merge_category__acc" "$__labels_api__merge_category__key" "$__labels_api__merge_category__color" "$__labels_api__merge_category__items"
  fi
}

__labels_api__merge_existing() {
  __labels_api__merge_existing__acc="$1"
  __labels_api__merge_existing__key="$2"
  __labels_api__merge_existing__existing="$3"
  __labels_api__merge_existing__items="$4"

  __labels_api__merge_existing__existing_items="$(@get "$__labels_api__merge_existing__existing" '.items')"
  __labels_api__merge_existing__merged_items="$(@merge "$__labels_api__merge_existing__existing_items" "$__labels_api__merge_existing__items")"

  @set "$__labels_api__merge_existing__acc" ".\"$__labels_api__merge_existing__key\".items" "$__labels_api__merge_existing__merged_items"
}

__labels_api__add_new() {
  __labels_api__add_new__acc="$1"
  __labels_api__add_new__key="$2"
  __labels_api__add_new__color="$3"
  __labels_api__add_new__items="$4"

  __labels_api__add_new__new_cat="$(@obj '.color' "$__labels_api__add_new__color" '.items' "$__labels_api__add_new__items")"
  @set "$__labels_api__add_new__acc" ".\"$__labels_api__add_new__key\"" "$__labels_api__add_new__new_cat"
}

# ── Flattening ───────────────────────────────────────────────────────

:<<'DOC'
Converts a merged label tree into a flat array of label objects.

Each object has {name, color, description} where name is "category/item".

Usage: flatten_labels "$merged_labels_json"
DOC
flatten_labels() {
  __flatten_labels__merged="$1"
  @jq "$SHELLOPS_DIR/lib/labels/flatten_labels.jq" "$__flatten_labels__merged"
}

# ── Diffing ──────────────────────────────────────────────────────────

:<<'DOC'
Compares desired labels against actual Forgejo labels.

Returns a JSON object with three arrays: {create, update, archive}.
  create:  labels in desired but not in actual
  update:  labels in both but with drifted color or description
  archive: labels in actual but not in desired (and not already archived)

Forgejo returns colors without '#'; desired colors include '#'.
Normalization is handled internally.

Usage: diff_labels "$desired_flat" "$actual_forgejo"
DOC
diff_labels() {
  __diff_labels__desired="$1"
  __diff_labels__actual="$2"

  @jq "$SHELLOPS_DIR/lib/labels/diff_labels.jq" "$__diff_labels__desired" \
    --argjson actual "$__diff_labels__actual"
}
