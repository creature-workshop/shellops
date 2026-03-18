#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

teardown() {
  rm -rf "$TEST_PROJ"
}

write_manifest() {
  echo "$1" > "$TEST_PROJ/manifest.json"
}

# ==========================================================================
# flatten_labels: basic flattening
# ==========================================================================

@test "flatten_labels: converts single category to flat array" {
  local merged='{"crit":{"color":"#aa2222","items":{"breaking":"Breaking changes"}}}'

  run flatten_labels "$merged"
  assert_success

  local count name color desc
  count="$(jq 'length' <<< "$output")"
  assert_equal "$count" "1"

  name="$(jq -r '.[0].name' <<< "$output")"
  assert_equal "$name" "crit/breaking"

  color="$(jq -r '.[0].color' <<< "$output")"
  assert_equal "$color" "#aa2222"

  desc="$(jq -r '.[0].description' <<< "$output")"
  assert_equal "$desc" "Breaking changes"
}

@test "flatten_labels: handles multiple items per category" {
  local merged='{"type":{"color":"#447755","items":{"feature":"New functionality","fix":"Bug fix"}}}'

  run flatten_labels "$merged"
  assert_success

  local count
  count="$(jq 'length' <<< "$output")"
  assert_equal "$count" "2"

  local names
  names="$(jq -r '[.[].name] | sort | join(",")' <<< "$output")"
  assert_equal "$names" "type/feature,type/fix"
}

@test "flatten_labels: handles multiple categories" {
  local merged='{"crit":{"color":"#aa2222","items":{"breaking":"B"}},"type":{"color":"#447755","items":{"fix":"F"}}}'

  run flatten_labels "$merged"
  assert_success

  local count
  count="$(jq 'length' <<< "$output")"
  assert_equal "$count" "2"

  local names
  names="$(jq -r '[.[].name] | sort | join(",")' <<< "$output")"
  assert_equal "$names" "crit/breaking,type/fix"
}

@test "flatten_labels: skips categories with empty items" {
  local merged='{"area":{"color":"#4477aa","items":{}}}'

  run flatten_labels "$merged"
  assert_success

  local count
  count="$(jq 'length' <<< "$output")"
  assert_equal "$count" "0"
}

@test "flatten_labels: all items in a category share the category color" {
  local merged='{"quality":{"color":"#446655","items":{"perf":"Perf","security":"Sec","test":"Test"}}}'

  run flatten_labels "$merged"
  assert_success

  local colors
  colors="$(jq -r '[.[].color] | unique | join(",")' <<< "$output")"
  assert_equal "$colors" "#446655"
}

# ==========================================================================
# diff_labels: create
# ==========================================================================

@test "diff_labels: labels in desired but not actual go to create" {
  local desired='[{"name":"crit/breaking","color":"#aa2222","description":"Breaking"}]'
  local actual='[]'

  run diff_labels "$desired" "$actual"
  assert_success

  local create_count
  create_count="$(jq '.create | length' <<< "$output")"
  assert_equal "$create_count" "1"

  local name
  name="$(jq -r '.create[0].name' <<< "$output")"
  assert_equal "$name" "crit/breaking"
}

@test "diff_labels: matching labels produce no diff" {
  local desired='[{"name":"crit/breaking","color":"#aa2222","description":"Breaking"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Breaking"}]'

  run diff_labels "$desired" "$actual"
  assert_success

  local total
  total="$(jq '.create + .update + .archive | length' <<< "$output")"
  assert_equal "$total" "0"
}

# ==========================================================================
# diff_labels: update
# ==========================================================================

@test "diff_labels: color drift triggers update" {
  local desired='[{"name":"crit/breaking","color":"#bb3333","description":"Breaking"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Breaking"}]'

  run diff_labels "$desired" "$actual"
  assert_success

  local update_count
  update_count="$(jq '.update | length' <<< "$output")"
  assert_equal "$update_count" "1"

  local update_id
  update_id="$(jq '.update[0].id' <<< "$output")"
  assert_equal "$update_id" "1"
}

@test "diff_labels: description drift triggers update" {
  local desired='[{"name":"crit/breaking","color":"#aa2222","description":"New desc"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Old desc"}]'

  run diff_labels "$desired" "$actual"
  assert_success

  local update_count
  update_count="$(jq '.update | length' <<< "$output")"
  assert_equal "$update_count" "1"
}

@test "diff_labels: color comparison is case-insensitive" {
  local desired='[{"name":"crit/breaking","color":"#AA2222","description":"Breaking"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Breaking"}]'

  run diff_labels "$desired" "$actual"
  assert_success

  local total
  total="$(jq '.create + .update + .archive | length' <<< "$output")"
  assert_equal "$total" "0"
}

# ==========================================================================
# diff_labels: archive
# ==========================================================================

@test "diff_labels: labels in actual but not desired go to archive" {
  local desired='[]'
  local actual='[{"id":1,"name":"old/stale","color":"aabbcc","description":"Stale"}]'

  run diff_labels "$desired" "$actual"
  assert_success

  local archive_count
  archive_count="$(jq '.archive | length' <<< "$output")"
  assert_equal "$archive_count" "1"

  local name
  name="$(jq -r '.archive[0].name' <<< "$output")"
  assert_equal "$name" "old/stale"
}

@test "diff_labels: already-archived labels are excluded from archive list" {
  local desired='[]'
  local actual='[{"id":1,"name":"old/stale","color":"aabbcc","description":"Stale","is_archived":true}]'

  run diff_labels "$desired" "$actual"
  assert_success

  local archive_count
  archive_count="$(jq '.archive | length' <<< "$output")"
  assert_equal "$archive_count" "0"
}

# ==========================================================================
# diff_labels: mixed scenarios
# ==========================================================================

@test "diff_labels: handles create, update, and archive in one diff" {
  local desired='[
    {"name":"crit/breaking","color":"#aa2222","description":"Breaking"},
    {"name":"type/feature","color":"#447755","description":"Updated desc"}
  ]'
  local actual='[
    {"id":1,"name":"type/feature","color":"447755","description":"Old desc"},
    {"id":2,"name":"old/gone","color":"aabbcc","description":"Gone"}
  ]'

  run diff_labels "$desired" "$actual"
  assert_success

  local create_count update_count archive_count
  create_count="$(jq '.create | length' <<< "$output")"
  update_count="$(jq '.update | length' <<< "$output")"
  archive_count="$(jq '.archive | length' <<< "$output")"

  assert_equal "$create_count" "1"
  assert_equal "$update_count" "1"
  assert_equal "$archive_count" "1"

  local created updated archived
  created="$(jq -r '.create[0].name' <<< "$output")"
  updated="$(jq -r '.update[0].name' <<< "$output")"
  archived="$(jq -r '.archive[0].name' <<< "$output")"

  assert_equal "$created" "crit/breaking"
  assert_equal "$updated" "type/feature"
  assert_equal "$archived" "old/gone"
}

@test "diff_labels: empty desired and empty actual produces empty diff" {
  run diff_labels '[]' '[]'
  assert_success

  local total
  total="$(jq '.create + .update + .archive | length' <<< "$output")"
  assert_equal "$total" "0"
}

@test "diff_labels: update entries carry the actual label id" {
  local desired='[{"name":"type/fix","color":"#447755","description":"New"}]'
  local actual='[{"id":42,"name":"type/fix","color":"447755","description":"Old"}]'

  run diff_labels "$desired" "$actual"
  assert_success

  local update_id
  update_id="$(jq '.update[0].id' <<< "$output")"
  assert_equal "$update_id" "42"
}
