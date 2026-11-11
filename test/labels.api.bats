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

@test "labels__merged_labels: returns base unchanged when manifest has no labels" {
  write_manifest '{"org":"test","repo":"test"}'

  run labels__merged_labels
  assert_success

  local area_items
  area_items="$(count_at "$output" .area.items)"
  assert_equal "$area_items" "1"

  local has_new
  has_new="$(jq -r '.area.items | has("new")' <<< "$output")"
  assert_equal "$has_new" "true"

  local crit_color
  crit_color="$(text_at "$output" .crit.color)"
  assert_equal "$crit_color" "#aa2222"
}

@test "labels__merged_labels: returns all base categories" {
  write_manifest '{"org":"test","repo":"test"}'

  run labels__merged_labels
  assert_success

  local labels="$output"
  local count
  count="$(jq 'keys | length' <<< "$labels")"
  assert_equal "$count" "11"

  run jq -e 'has("testing")' <<< "$labels"
  assert_success

  run jq -e 'has("blizz") | not' <<< "$labels"
  assert_success
}

@test "labels__merged_labels: includes version transition meta labels by default" {
  write_manifest '{"org":"test","repo":"test"}'

  run labels__merged_labels
  assert_success

  local meta_labels
  meta_labels="$(jq -r '.meta.items | keys | sort | join(",")' <<< "$output")"
  assert_equal "$meta_labels" "experimental,promote,release,skip-changelog"
}

@test "labels__merged_labels: flat form adds items to existing base category" {
  write_manifest '{"labels":{"area":{"cli":"CLI subcommands","lib":"Shared libraries"}}}'

  run labels__merged_labels
  assert_success

  local cli_desc
  cli_desc="$(text_at "$output" .area.items.cli)"
  assert_equal "$cli_desc" "CLI subcommands"

  local lib_desc
  lib_desc="$(text_at "$output" .area.items.lib)"
  assert_equal "$lib_desc" "Shared libraries"
}

@test "labels__merged_labels: flat form preserves base color" {
  write_manifest '{"labels":{"area":{"cli":"CLI subcommands"}}}'

  run labels__merged_labels
  assert_success

  local color
  color="$(text_at "$output" .area.color)"
  assert_equal "$color" "#4477aa"
}

@test "labels__merged_labels: flat form repo description wins on conflict" {
  write_manifest '{"labels":{"quality":{"test":"Repo-specific test description"}}}'

  run labels__merged_labels
  assert_success

  local desc
  desc="$(text_at "$output" .quality.items.test)"
  assert_equal "$desc" "Repo-specific test description"
}

@test "labels__merged_labels: flat form unions items with base" {
  write_manifest '{"labels":{"quality":{"coverage":"Test coverage metrics"}}}'

  run labels__merged_labels
  assert_success

  local perf_desc
  perf_desc="$(text_at "$output" .quality.items.perf)"
  assert_equal "$perf_desc" "Performance improvement"

  local coverage_desc
  coverage_desc="$(text_at "$output" .quality.items.coverage)"
  assert_equal "$coverage_desc" "Test coverage metrics"
}

@test "labels__merged_labels: full form adds net-new category with color" {
  write_manifest '{"labels":{"platform":{"color":"#33aa88","items":{"linux":"Linux support","macos":"macOS support"}}}}'

  run labels__merged_labels
  assert_success

  local color
  color="$(text_at "$output" .platform.color)"
  assert_equal "$color" "#33aa88"

  local linux_desc
  linux_desc="$(text_at "$output" .platform.items.linux)"
  assert_equal "$linux_desc" "Linux support"
}

@test "labels__merged_labels: full form on existing base category uses base color" {
  write_manifest '{"labels":{"crit":{"color":"#000000","items":{"security":"Critical security issue"}}}}'

  run labels__merged_labels
  assert_success

  local color
  color="$(text_at "$output" .crit.color)"
  assert_equal "$color" "#aa2222"

  local sec_desc
  sec_desc="$(text_at "$output" .crit.items.security)"
  assert_equal "$sec_desc" "Critical security issue"
}

@test "labels__merged_labels: handles flat and full form in same manifest" {
  write_manifest '{"labels":{"area":{"cli":"CLI"},"platform":{"color":"#33aa88","items":{"linux":"Linux"}}}}'

  run labels__merged_labels
  assert_success

  local area_cli
  area_cli="$(text_at "$output" .area.items.cli)"
  assert_equal "$area_cli" "CLI"

  local plat_color
  plat_color="$(text_at "$output" .platform.color)"
  assert_equal "$plat_color" "#33aa88"
}

@test "labels__merged_labels: errors on net-new category without color" {
  write_manifest '{"labels":{"bogus":{"oops":"no color defined"}}}'

  run labels__merged_labels
  assert_failure
  assert_output --partial "not in base and missing color"
  assert_output --partial "bogus"
}

@test "labels__merged_labels: errors when base file is missing" {
  write_manifest '{"labels":{"area":{"cli":"CLI"}}}'

  __labels__BASE_FILE="/nonexistent/labels.base.json"

  run labels__merged_labels
  assert_failure
  assert_output --partial "Base label file not found"
}

@test "labels__merged_labels: injects computed areas from explicit testing config" {
  write_manifest '{"testing":{"areas":{"parser":{"source":"src/parser"},"lexer":{"source":"src/lexer"}}},"labels":{}}'

  run labels__merged_labels
  assert_success

  local parser_desc
  parser_desc="$(text_at "$output" .area.items.parser)"
  [[ "$parser_desc" == *"src/parser"* ]]
}

@test "labels__merged_labels: computed areas union with manual area items" {
  write_manifest '{"testing":{"areas":{"parser":{"source":"src/parser"}}},"labels":{"area":{"docs":"Documentation"}}}'

  run labels__merged_labels
  assert_success

  local docs_desc
  docs_desc="$(text_at "$output" .area.items.docs)"
  assert_equal "$docs_desc" "Documentation"

  local parser_desc
  parser_desc="$(text_at "$output" .area.items.parser)"
  [[ "$parser_desc" == *"src/parser"* ]]
}

@test "labels__merged_labels: computed areas win on conflict with manual items" {
  write_manifest '{"testing":{"areas":{"parser":{"source":"src/parser"}}},"labels":{"area":{"parser":"Old description"}}}'

  run labels__merged_labels
  assert_success

  local parser_desc
  parser_desc="$(text_at "$output" .area.items.parser)"
  [[ "$parser_desc" == *"src/parser"* ]]
}

@test "labels__merged_labels: no areas config preserves existing behavior" {
  write_manifest '{"labels":{"area":{"cli":"CLI tools"}}}'

  run labels__merged_labels
  assert_success

  local cli_desc
  cli_desc="$(text_at "$output" .area.items.cli)"
  assert_equal "$cli_desc" "CLI tools"

  # cli (from manifest) plus the universal "new" seeded by the base schema
  local area_count
  area_count="$(count_at "$output" .area.items)"
  assert_equal "$area_count" "2"

  local has_new
  has_new="$(jq -r '.area.items | has("new")' <<< "$output")"
  assert_equal "$has_new" "true"
}

@test "labels__merged_labels: areas config preserves area base color" {
  write_manifest '{"testing":{"areas":{"parser":{"source":"src/parser"}}}}'

  run labels__merged_labels
  assert_success

  local color
  color="$(text_at "$output" .area.color)"
  assert_equal "$color" "#4477aa"
}

@test "labels__merged_labels: virtual areas (source null) get a virtual description" {
  write_manifest '{"testing":{"areas":{"dispatchers":{"source":"shell/ops"},"parser":{"source":null}}}}'

  run labels__merged_labels
  assert_success

  local disp_desc
  disp_desc="$(text_at "$output" .area.items.dispatchers)"
  [[ "$disp_desc" == *"shell/ops"* ]]

  local parser_desc
  parser_desc="$(text_at "$output" .area.items.parser)"
  assert_equal "$parser_desc" "Virtual area (no source path)"
}
