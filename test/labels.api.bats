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

create_source_area() {
  local name="$1"

  mkdir -p "$TEST_PROJ/src/$name"
  touch "$TEST_PROJ/src/$name/$name.sh"
}

# ==========================================================================
# merged_labels: backwards compatibility
# ==========================================================================

@test "merged_labels: returns base unchanged when manifest has no labels" {
  write_manifest '{"org":"test","repo":"test"}'

  run merged_labels
  assert_success

  local area_items
  area_items="$(jq '.area.items | length' <<< "$output")"
  assert_equal "$area_items" "1"

  local has_new
  has_new="$(jq -r '.area.items | has("new")' <<< "$output")"
  assert_equal "$has_new" "true"

  local crit_color
  crit_color="$(jq -r '.crit.color' <<< "$output")"
  assert_equal "$crit_color" "#aa2222"
}

@test "merged_labels: returns all base categories" {
  write_manifest '{"org":"test","repo":"test"}'

  run merged_labels
  assert_success

  local count
  count="$(jq 'keys | length' <<< "$output")"
  assert_equal "$count" "7"

  run jq -e 'has("blizz") | not' <<< "$output"
  assert_success
}

@test "merged_labels: includes version transition meta labels by default" {
  write_manifest '{"org":"test","repo":"test"}'

  run merged_labels
  assert_success

  local meta_labels
  meta_labels="$(jq -r '.meta.items | keys | sort | join(",")' <<< "$output")"
  assert_equal "$meta_labels" "experimental,promote,release,skip-changelog"
}

# ==========================================================================
# merged_labels: flat form (extending base categories)
# ==========================================================================

@test "merged_labels: flat form adds items to existing base category" {
  write_manifest '{"labels":{"area":{"cli":"CLI subcommands","lib":"Shared libraries"}}}'

  run merged_labels
  assert_success

  local cli_desc
  cli_desc="$(jq -r '.area.items.cli' <<< "$output")"
  assert_equal "$cli_desc" "CLI subcommands"

  local lib_desc
  lib_desc="$(jq -r '.area.items.lib' <<< "$output")"
  assert_equal "$lib_desc" "Shared libraries"
}

@test "merged_labels: flat form preserves base color" {
  write_manifest '{"labels":{"area":{"cli":"CLI subcommands"}}}'

  run merged_labels
  assert_success

  local color
  color="$(jq -r '.area.color' <<< "$output")"
  assert_equal "$color" "#4477aa"
}

@test "merged_labels: flat form repo description wins on conflict" {
  write_manifest '{"labels":{"quality":{"test":"Repo-specific test description"}}}'

  run merged_labels
  assert_success

  local desc
  desc="$(jq -r '.quality.items.test' <<< "$output")"
  assert_equal "$desc" "Repo-specific test description"
}

@test "merged_labels: flat form unions items with base" {
  write_manifest '{"labels":{"quality":{"coverage":"Test coverage metrics"}}}'

  run merged_labels
  assert_success

  local perf_desc
  perf_desc="$(jq -r '.quality.items.perf' <<< "$output")"
  assert_equal "$perf_desc" "Performance improvement"

  local coverage_desc
  coverage_desc="$(jq -r '.quality.items.coverage' <<< "$output")"
  assert_equal "$coverage_desc" "Test coverage metrics"
}

# ==========================================================================
# merged_labels: full form (net-new categories)
# ==========================================================================

@test "merged_labels: full form adds net-new category with color" {
  write_manifest '{"labels":{"platform":{"color":"#33aa88","items":{"linux":"Linux support","macos":"macOS support"}}}}'

  run merged_labels
  assert_success

  local color
  color="$(jq -r '.platform.color' <<< "$output")"
  assert_equal "$color" "#33aa88"

  local linux_desc
  linux_desc="$(jq -r '.platform.items.linux' <<< "$output")"
  assert_equal "$linux_desc" "Linux support"
}

@test "merged_labels: full form on existing base category uses base color" {
  write_manifest '{"labels":{"crit":{"color":"#000000","items":{"security":"Critical security issue"}}}}'

  run merged_labels
  assert_success

  local color
  color="$(jq -r '.crit.color' <<< "$output")"
  assert_equal "$color" "#aa2222"

  local sec_desc
  sec_desc="$(jq -r '.crit.items.security' <<< "$output")"
  assert_equal "$sec_desc" "Critical security issue"
}

# ==========================================================================
# merged_labels: mixed forms
# ==========================================================================

@test "merged_labels: handles flat and full form in same manifest" {
  write_manifest '{"labels":{"area":{"cli":"CLI"},"platform":{"color":"#33aa88","items":{"linux":"Linux"}}}}'

  run merged_labels
  assert_success

  local area_cli
  area_cli="$(jq -r '.area.items.cli' <<< "$output")"
  assert_equal "$area_cli" "CLI"

  local plat_color
  plat_color="$(jq -r '.platform.color' <<< "$output")"
  assert_equal "$plat_color" "#33aa88"
}

# ==========================================================================
# merged_labels: error cases
# ==========================================================================

@test "merged_labels: errors on net-new category without color" {
  write_manifest '{"labels":{"bogus":{"oops":"no color defined"}}}'

  run merged_labels
  assert_failure
  assert_output --partial "not in base and missing color"
  assert_output --partial "bogus"
}

@test "merged_labels: errors when base file is missing" {
  write_manifest '{"labels":{"area":{"cli":"CLI"}}}'

  __labels_api__BASE_FILE="/nonexistent/labels.base.json"

  run merged_labels
  assert_failure
  assert_output --partial "Base label file not found"
}

# ==========================================================================
# merged_labels: computed areas integration (OPS-66)
# ==========================================================================

@test "merged_labels: injects computed areas from filesystem when areas config present" {
  create_source_area parser
  create_source_area lexer
  write_manifest '{"areas":{"source":"src","depth":1},"labels":{}}'

  run merged_labels
  assert_success

  local parser_desc
  parser_desc="$(jq -r '.area.items.parser' <<< "$output")"
  [[ "$parser_desc" == *"src/parser"* ]]
}

@test "merged_labels: computed areas union with manual area items" {
  create_source_area parser
  write_manifest '{"areas":{"source":"src","depth":1},"labels":{"area":{"docs":"Documentation"}}}'

  run merged_labels
  assert_success

  local docs_desc
  docs_desc="$(jq -r '.area.items.docs' <<< "$output")"
  assert_equal "$docs_desc" "Documentation"

  local parser_desc
  parser_desc="$(jq -r '.area.items.parser' <<< "$output")"
  [[ "$parser_desc" == *"src/parser"* ]]
}

@test "merged_labels: computed areas win on conflict with manual items" {
  create_source_area parser
  write_manifest '{"areas":{"source":"src","depth":1},"labels":{"area":{"parser":"Old description"}}}'

  run merged_labels
  assert_success

  local parser_desc
  parser_desc="$(jq -r '.area.items.parser' <<< "$output")"
  [[ "$parser_desc" == *"src/parser"* ]]
}

@test "merged_labels: no areas config preserves existing behavior" {
  write_manifest '{"labels":{"area":{"cli":"CLI tools"}}}'

  run merged_labels
  assert_success

  local cli_desc
  cli_desc="$(jq -r '.area.items.cli' <<< "$output")"
  assert_equal "$cli_desc" "CLI tools"

  # cli (from manifest) plus the universal "new" seeded by the base schema
  local area_count
  area_count="$(jq '.area.items | length' <<< "$output")"
  assert_equal "$area_count" "2"

  local has_new
  has_new="$(jq -r '.area.items | has("new")' <<< "$output")"
  assert_equal "$has_new" "true"
}

@test "merged_labels: areas config preserves area base color" {
  create_source_area parser
  write_manifest '{"areas":{"source":"src","depth":1}}'

  run merged_labels
  assert_success

  local color
  color="$(jq -r '.area.color' <<< "$output")"
  assert_equal "$color" "#4477aa"
}

@test "merged_labels: areas with overrides adds virtual areas" {
  create_source_area parser
  write_manifest '{"areas":{"source":"src","depth":1,"overrides":{"dispatchers":{"paths":["shell/ops"],"tests":[]}}}}'

  run merged_labels
  assert_success

  local disp_desc
  disp_desc="$(jq -r '.area.items.dispatchers' <<< "$output")"
  [[ "$disp_desc" == *"shell/ops"* ]]

  local parser_desc
  parser_desc="$(jq -r '.area.items.parser' <<< "$output")"
  [[ "$parser_desc" == *"src/parser"* ]]
}
