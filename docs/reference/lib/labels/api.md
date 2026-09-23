# lib/labels/api.sh (module)

API for label taxonomy: merging org-wide base labels with per-repo extensions.

Produces a combined label set from two sources:
  1. Base definitions (schema/labels.base.json) -- org-wide Forgejo label categories
  2. Repo extensions (manifest.json .labels)   -- per-repo items and net-new categories

Linear-only taxonomy (e.g. blizz/* triage) lives in schema/labels.linear-blizz.json and is
merged only by the Blizz triage action, not by labels__merged_labels() / Forgejo sync.

Repo categories use one of two forms:
  Flat form:  {"cli": "CLI tools", "lib": "Libraries"}
  Full form:  {"color": "#4477aa", "items": {"cli": "CLI tools"}}

Flat form extends an existing base category. Full form is for net-new categories
that need a color. The forms are distinguished by checking whether .items is an object.

Merge rules:
  - Base color is authoritative (repo cannot override it)
  - Items are unioned; repo descriptions win on conflict
  - Net-new categories without a color are rejected

Accessed via manifest__get("labels"), which delegates to labels__merged_labels().

Sync support:
  labels__flatten_labels()  -- converts the merged tree into a flat [{name, color, description}] array
  labels__diff_labels()     -- compares desired (flat) vs actual (Forgejo) and produces create/update/archive lists

## Public functions

### `labels__merged_labels`

Returns the fully merged label set as a JSON object.

When the manifest defines a "testing" config, computed area labels are injected
into the repo labels before merging. Computed areas are unioned with any
manually declared area items (computed wins on conflict).

Usage: labels__merged_labels

### `labels__flatten_labels`

Converts a merged label tree into a flat array of label objects.

Each object has {name, color, description} where name is "category/item".

Usage: labels__flatten_labels "$merged_labels_json"

### `labels__diff_labels`

Compares desired labels against actual Forgejo labels.

Returns a JSON object with three arrays: {create, update, archive}.
  create:  labels in desired but not in actual
  update:  labels in both but with drifted color or description
  archive: labels in actual but not in desired (and not already archived)

Forgejo returns colors without '#'; desired colors include '#'.
Normalization is handled internally.

Usage: labels__diff_labels "$desired_flat" "$actual_forgejo"

## Private functions

- `__labels__inject_computed_areas`
- `__labels__load_base`
- `__labels__load_repo_labels`
- `__labels__validate`
- `__labels__find_missing_colors`
- `__labels__merge`
- `__labels__merge_category`
- `__labels__merge_existing`
- `__labels__add_new`

