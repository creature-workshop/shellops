#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  untraced import "$SHELLOPS_DIR/lib/labels/api.sh"

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

teardown() {
  rm -rf "$TEST_PROJ"
}

write_manifest() {
  echo "$1" > "$TEST_PROJ/manifest.json"
}

@test "labels__flatten_labels: converts single category to flat array" {
  local merged='{"crit":{"color":"#aa2222","items":{"breaking":"Breaking changes"}}}'

  run labels__flatten_labels "$merged"
  assert_success

  local count name color desc
  count="$(count_at "$output")"
  assert_equal "$count" "1"

  name="$(text_at "$output" '.[0].name')"
  assert_equal "$name" "crit/breaking"

  color="$(text_at "$output" '.[0].color')"
  assert_equal "$color" "#aa2222"

  desc="$(text_at "$output" '.[0].description')"
  assert_equal "$desc" "Breaking changes"
}

@test "labels__flatten_labels: handles multiple items per category" {
  local merged='{"type":{"color":"#447755","items":{"feature":"New functionality","fix":"Bug fix"}}}'

  run labels__flatten_labels "$merged"
  assert_success

  local count
  count="$(count_at "$output")"
  assert_equal "$count" "2"

  local names
  names="$(sorted_join "$(plucked "$output" .name)" ,)"
  assert_equal "$names" "type/feature,type/fix"
}

@test "labels__flatten_labels: handles multiple categories" {
  local merged='{"crit":{"color":"#aa2222","items":{"breaking":"B"}},"type":{"color":"#447755","items":{"fix":"F"}}}'

  run labels__flatten_labels "$merged"
  assert_success

  local count
  count="$(count_at "$output")"
  assert_equal "$count" "2"

  local names
  names="$(sorted_join "$(plucked "$output" .name)" ,)"
  assert_equal "$names" "crit/breaking,type/fix"
}

@test "labels__flatten_labels: skips categories with empty items" {
  local merged='{"area":{"color":"#4477aa","items":{}}}'

  run labels__flatten_labels "$merged"
  assert_success

  local count
  count="$(count_at "$output")"
  assert_equal "$count" "0"
}

@test "labels__flatten_labels: all items in a category share the category color" {
  local merged='{"quality":{"color":"#446655","items":{"perf":"Perf","security":"Sec","test":"Test"}}}'

  run labels__flatten_labels "$merged"
  assert_success

  local colors
  colors="$(sorted_join "$(plucked "$output" .color)" , unique)"
  assert_equal "$colors" "#446655"
}

@test "labels__diff_labels: labels in desired but not actual go to create" {
  local desired='[{"name":"crit/breaking","color":"#aa2222","description":"Breaking"}]'
  local actual='[]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local create_count
  create_count="$(count_at "$output" .create)"
  assert_equal "$create_count" "1"

  local name
  name="$(text_at "$output" '.create[0].name')"
  assert_equal "$name" "crit/breaking"
}

@test "labels__diff_labels: matching labels produce no diff" {
  local desired='[{"name":"crit/breaking","color":"#aa2222","description":"Breaking"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Breaking"}]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local total
  total="$(( $(count_at "$output" .create) + $(count_at "$output" .update) + $(count_at "$output" .archive) ))"
  assert_equal "$total" "0"
}

@test "labels__diff_labels: color drift triggers update" {
  local desired='[{"name":"crit/breaking","color":"#bb3333","description":"Breaking"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Breaking"}]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local update_count
  update_count="$(count_at "$output" .update)"
  assert_equal "$update_count" "1"

  local update_id
  update_id="$(json_at "$output" '.update[0].id')"
  assert_equal "$update_id" "1"
}

@test "labels__diff_labels: description drift triggers update" {
  local desired='[{"name":"crit/breaking","color":"#aa2222","description":"New desc"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Old desc"}]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local update_count
  update_count="$(count_at "$output" .update)"
  assert_equal "$update_count" "1"
}

@test "labels__diff_labels: color comparison is case-insensitive" {
  local desired='[{"name":"crit/breaking","color":"#AA2222","description":"Breaking"}]'
  local actual='[{"id":1,"name":"crit/breaking","color":"aa2222","description":"Breaking"}]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local total
  total="$(( $(count_at "$output" .create) + $(count_at "$output" .update) + $(count_at "$output" .archive) ))"
  assert_equal "$total" "0"
}

@test "labels__diff_labels: labels in actual but not desired go to archive" {
  local desired='[]'
  local actual='[{"id":1,"name":"old/stale","color":"aabbcc","description":"Stale"}]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local archive_count
  archive_count="$(count_at "$output" .archive)"
  assert_equal "$archive_count" "1"

  local name
  name="$(text_at "$output" '.archive[0].name')"
  assert_equal "$name" "old/stale"
}

@test "labels__diff_labels: already-archived labels are excluded from archive list" {
  local desired='[]'
  local actual='[{"id":1,"name":"old/stale","color":"aabbcc","description":"Stale","is_archived":true}]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local archive_count
  archive_count="$(count_at "$output" .archive)"
  assert_equal "$archive_count" "0"
}

@test "labels__diff_labels: handles create, update, and archive in one diff" {
  local desired='[
    {"name":"crit/breaking","color":"#aa2222","description":"Breaking"},
    {"name":"type/feature","color":"#447755","description":"Updated desc"}
  ]'
  local actual='[
    {"id":1,"name":"type/feature","color":"447755","description":"Old desc"},
    {"id":2,"name":"old/gone","color":"aabbcc","description":"Gone"}
  ]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local create_count update_count archive_count
  create_count="$(count_at "$output" .create)"
  update_count="$(count_at "$output" .update)"
  archive_count="$(count_at "$output" .archive)"

  assert_equal "$create_count" "1"
  assert_equal "$update_count" "1"
  assert_equal "$archive_count" "1"

  local created updated archived
  created="$(text_at "$output" '.create[0].name')"
  updated="$(text_at "$output" '.update[0].name')"
  archived="$(text_at "$output" '.archive[0].name')"

  assert_equal "$created" "crit/breaking"
  assert_equal "$updated" "type/feature"
  assert_equal "$archived" "old/gone"
}

@test "labels__diff_labels: empty desired and empty actual produces empty diff" {
  run labels__diff_labels '[]' '[]'
  assert_success

  local total
  total="$(( $(count_at "$output" .create) + $(count_at "$output" .update) + $(count_at "$output" .archive) ))"
  assert_equal "$total" "0"
}

@test "labels__diff_labels: update entries carry the actual label id" {
  local desired='[{"name":"type/fix","color":"#447755","description":"New"}]'
  local actual='[{"id":42,"name":"type/fix","color":"447755","description":"Old"}]'

  run labels__diff_labels "$desired" "$actual"
  assert_success

  local update_id
  update_id="$(json_at "$output" '.update[0].id')"
  assert_equal "$update_id" "42"
}

@test "labels__with_renames: a label to archive under an old name and to create under its new name is one rename" {
  __labels__RENAMES_FILE="$BATS_TEST_TMPDIR/renames.json"
  echo '{"meta/release":"release/stable"}' > "$__labels__RENAMES_FILE"
  local diff='{"create":[{"name":"release/stable","color":"#555566","description":"D"},{"name":"type/new","color":"#447755","description":"N"}],"update":[],"archive":[{"id":7,"name":"meta/release"},{"id":8,"name":"old/gone"}]}'

  labels__with_renames out "$diff"

  assert_equal "$(count_at "$out" '.rename')" "1"
  assert_equal "$(text_at "$out" '.rename[0].id')" "7"
  assert_equal "$(text_at "$out" '.rename[0].from')" "meta/release"
  assert_equal "$(text_at "$out" '.rename[0].name')" "release/stable"
  assert_equal "$(text_at "$out" '.rename[0].color')" "#555566"
  assert_equal "$(text_at "$out" '.rename[0].description')" "D"
  assert_equal "$(sorted_join "$(plucked "$(text_at "$out" '.create')" .name)" ,)" "type/new"
  assert_equal "$(sorted_join "$(plucked "$(text_at "$out" '.archive')" .name)" ,)" "old/gone"
}

@test "labels__with_renames: a forge that already has the new name gets no rename, and the old label is still archived" {
  __labels__RENAMES_FILE="$BATS_TEST_TMPDIR/renames.json"
  echo '{"meta/release":"release/stable"}' > "$__labels__RENAMES_FILE"
  local diff='{"create":[],"update":[],"archive":[{"id":7,"name":"meta/release"}]}'

  labels__with_renames out "$diff"

  assert_equal "$(count_at "$out" '.rename')" "0"
  assert_equal "$(text_at "$out" '.archive[0].name')" "meta/release"
}

@test "labels__with_renames: a forge without the old name creates the new label" {
  __labels__RENAMES_FILE="$BATS_TEST_TMPDIR/renames.json"
  echo '{"meta/release":"release/stable"}' > "$__labels__RENAMES_FILE"
  local diff='{"create":[{"name":"release/stable","color":"#555566","description":"D"}],"update":[],"archive":[]}'

  labels__with_renames out "$diff"

  assert_equal "$(count_at "$out" '.rename')" "0"
  assert_equal "$(text_at "$out" '.create[0].name')" "release/stable"
}

@test "labels__with_renames: shellops' own renames turn meta/ labels into release/ labels" {
  local diff='{"create":[{"name":"release/promote","color":"#555566","description":"P"},{"name":"release/stable","color":"#555566","description":"S"}],"update":[],"archive":[{"id":5,"name":"meta/promote"},{"id":6,"name":"meta/release"}]}'

  labels__with_renames out "$diff"

  assert_equal "$(sorted_join "$(plucked "$(text_at "$out" '.rename')" .from)" ,)" "meta/promote,meta/release"
  assert_equal "$(count_at "$out" '.create')" "0"
  assert_equal "$(count_at "$out" '.archive')" "0"
}

@test "labels__with_renames: shellops' own renames turn quality/, ops/ and lifecycle/refactor labels into type/ labels" {
  local diff='{"create":[{"name":"type/test","color":"#447755","description":"T"},{"name":"type/cicd","color":"#447755","description":"C"},{"name":"type/refactor","color":"#447755","description":"R"}],"update":[],"archive":[{"id":5,"name":"quality/test"},{"id":6,"name":"ops/cicd"},{"id":7,"name":"lifecycle/refactor"}]}'

  labels__with_renames out "$diff"

  assert_equal "$(sorted_join "$(plucked "$(text_at "$out" '.rename')" .from)" ,)" "lifecycle/refactor,ops/cicd,quality/test"
  assert_equal "$(count_at "$out" '.create')" "0"
  assert_equal "$(count_at "$out" '.archive')" "0"
}

@test "labels__with_renames: shellops' own renames file is read, and a diff with nothing renamed keeps its lists" {
  local diff='{"create":[{"name":"type/new","color":"#447755","description":"N"}],"update":[{"id":3,"name":"type/fix","color":"#447755","description":"F"}],"archive":[{"id":8,"name":"old/gone"}]}'

  labels__with_renames out "$diff"

  assert_equal "$(count_at "$out" '.rename')" "0"
  assert_equal "$(text_at "$out" '.create[0].name')" "type/new"
  assert_equal "$(text_at "$out" '.update[0].id')" "3"
  assert_equal "$(text_at "$out" '.archive[0].id')" "8"
}

