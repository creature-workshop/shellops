#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/areas/api.sh"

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
# load_areas_config
# ==========================================================================

@test "load_areas_config: returns null when testing not defined" {
  write_manifest '{"org":"test"}'

  run load_areas_config
  assert_success
  assert_output "null"
}

@test "load_areas_config: returns testing config when defined" {
  write_manifest '{"testing":{"areas":{"engine":{"source":"engine"}}}}'

  run load_areas_config
  assert_success

  local source
  source="$(jq -r '.areas.engine.source' <<< "$output")"
  assert_equal "$source" "engine"
}

# ==========================================================================
# load_areas_config: testmap file resolution
# ==========================================================================

@test "load_areas_config: a .testing string resolves a testmap file by path" {
  write_manifest '{"testing":"testmap.json"}'
  echo '{"areas":{"engine":{"source":"engine"}}}' > "$TEST_PROJ/testmap.json"

  run load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas.engine.source' <<< "$output")" "engine"
}

@test "load_areas_config: the .testing string path is honored verbatim, not hardcoded" {
  write_manifest '{"testing":"custom-map.json"}'
  echo '{"areas":{"lib":{"source":"lib"}}}' > "$TEST_PROJ/custom-map.json"

  run load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas.lib.source' <<< "$output")" "lib"
}

@test "load_areas_config: a sibling testmap.json is used when .testing is absent" {
  write_manifest '{"org":"test"}'
  echo '{"areas":{"engine":{"source":"engine"}}}' > "$TEST_PROJ/testmap.json"

  run load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas.engine.source' <<< "$output")" "engine"
}

@test "load_areas_config: an inline .testing object wins over a sibling testmap.json" {
  write_manifest '{"testing":{"areas":{"inline":{"source":"lib"}}}}'
  echo '{"areas":{"sibling":{"source":"engine"}}}' > "$TEST_PROJ/testmap.json"

  run load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas | keys[0]' <<< "$output")" "inline"
}

@test "load_areas_config: a missing testmap path logs an error and resolves to none" {
  write_manifest '{"testing":"nope.json"}'

  run load_areas_config
  assert_success
  assert_output --partial "testmap file not found"

  run has_areas_config
  assert_failure
}

# ==========================================================================
# has_areas_config
# ==========================================================================

@test "has_areas_config: false when no testing block" {
  write_manifest '{"org":"test"}'

  run has_areas_config
  assert_failure
}

@test "has_areas_config: true when testing block exists" {
  write_manifest '{"testing":{"areas":{"engine":{"source":"engine"}}}}'

  run has_areas_config
  assert_success
}

# ==========================================================================
# compute_areas: empty / degenerate configs
# ==========================================================================

@test "compute_areas: returns empty object when areas absent" {
  run compute_areas '{}'
  assert_success
  assert_output "{}"
}

@test "compute_areas: returns empty object when areas is empty" {
  run compute_areas '{"areas":{}}'
  assert_success
  assert_output "{}"
}

# ==========================================================================
# compute_areas: single area (paths is [its own source])
# ==========================================================================

@test "compute_areas: single area carries paths, empty tests, default full_suite" {
  local config='{"areas":{"engine":{"source":"engine"}}}'

  run compute_areas "$config"
  assert_success

  local paths
  paths="$(jq -r '.engine.paths | join(",")' <<< "$output")"
  assert_equal "$paths" "engine"

  local tests
  tests="$(jq '.engine.tests | length' <<< "$output")"
  assert_equal "$tests" "0"

  local full_suite
  full_suite="$(jq -r '.engine.full_suite' <<< "$output")"
  assert_equal "$full_suite" "false"
}

@test "compute_areas: area paths is exactly its own source" {
  local config='{"areas":{"engine":{"source":"engine"},"runtime":{"source":"lib/runtime"}}}'

  run compute_areas "$config"
  assert_success

  local engine_path runtime_path
  engine_path="$(jq -r '.engine.paths | join(",")' <<< "$output")"
  runtime_path="$(jq -r '.runtime.paths | join(",")' <<< "$output")"
  assert_equal "$engine_path" "engine"
  assert_equal "$runtime_path" "lib/runtime"
}

@test "compute_areas: explicit tests map is passed through" {
  local config='{"areas":{"engine":{"source":"engine","tests":{"unit":["test/engine.bats"]}}}}'

  run compute_areas "$config"
  assert_success

  local tests
  tests="$(jq -r '.engine.tests.unit | join(",")' <<< "$output")"
  assert_equal "$tests" "test/engine.bats"
}

@test "compute_areas: omits coverage key when no gate is declared anywhere" {
  local config='{"areas":{"engine":{"source":"engine"}}}'

  run compute_areas "$config"
  assert_success

  local has_coverage
  has_coverage="$(jq -r '.engine | has("coverage")' <<< "$output")"
  assert_equal "$has_coverage" "false"
}

# ==========================================================================
# compute_areas: nested tree flattens to dotted names
# ==========================================================================

@test "compute_areas: nested tree flattens to dotted names" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"},"ast":{"source":"engine/ast"}}}}}'

  run compute_areas "$config"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "engine,engine.ast,engine.parser"
}

@test "compute_areas: multi-level tree flattens to a.b.c dotted names" {
  local config='{"areas":{"a":{"source":"lib/a","areas":{"b":{"source":"lib/a/b","areas":{"c":{"source":"lib/a/b/c"}}}}}}}'

  run compute_areas "$config"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "a,a.b,a.b.c"
}

@test "compute_areas: each nested area paths is its own source" {
  local config='{"areas":{"a":{"source":"lib/a","areas":{"b":{"source":"lib/a/b","areas":{"c":{"source":"lib/a/b/c"}}}}}}}'

  run compute_areas "$config"
  assert_success

  local a_path b_path c_path
  a_path="$(jq -r '.a.paths | join(",")' <<< "$output")"
  b_path="$(jq -r '."a.b".paths | join(",")' <<< "$output")"
  c_path="$(jq -r '."a.b.c".paths | join(",")' <<< "$output")"
  assert_equal "$a_path" "lib/a"
  assert_equal "$b_path" "lib/a/b"
  assert_equal "$c_path" "lib/a/b/c"
}

# ==========================================================================
# compute_areas: string-shorthand areas ("name": "path")
# ==========================================================================

@test "compute_areas: a string-shorthand child expands to its source path" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"ast":"engine/ast"}}}}'

  run compute_areas "$config"
  assert_success

  local path
  path="$(jq -r '."engine.ast".paths | join(",")' <<< "$output")"
  assert_equal "$path" "engine/ast"
}

@test "compute_areas: shorthand and object forms yield identical output" {
  local shorthand object
  shorthand="$(compute_areas '{"areas":{"engine":{"source":"engine","areas":{"ast":"engine/ast","cache":"engine/cache"}}}}')"
  object="$(compute_areas '{"areas":{"engine":{"source":"engine","areas":{"ast":{"source":"engine/ast"},"cache":{"source":"engine/cache"}}}}}')"

  assert_equal "$(jq -cS . <<< "$shorthand")" "$(jq -cS . <<< "$object")"
}

@test "compute_areas: a shorthand child sits beside a full-object sibling (mixed)" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"ast":"engine/ast","parser":{"source":"engine/parser","tests":{"unit":["test/p.bats"]}}}}}}'

  run compute_areas "$config"
  assert_success

  assert_equal "$(jq -r '."engine.ast".paths | join(",")' <<< "$output")" "engine/ast"
  assert_equal "$(jq -r '."engine.parser".paths | join(",")' <<< "$output")" "engine/parser"
  assert_equal "$(jq -r '."engine.parser".tests.unit | join(",")' <<< "$output")" "test/p.bats"
}

@test "compute_areas: a shorthand child inherits full_suite and coverage" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"engine":{"source":"engine","full_suite":true,"areas":{"ast":"engine/ast"}}}}'

  run compute_areas "$config"
  assert_success

  assert_equal "$(jq -r '."engine.ast".full_suite' <<< "$output")" "true"
  assert_equal "$(jq -cS '."engine.ast".coverage' <<< "$output")" '{"min":90,"mode":"line"}'
}

@test "compute_areas: shorthand nests at every level (a.b.c)" {
  local config='{"areas":{"a":{"source":"lib/a","areas":{"b":{"source":"lib/a/b","areas":{"c":"lib/a/b/c"}}}}}}'

  run compute_areas "$config"
  assert_success

  assert_equal "$(jq -r 'keys | sort | join(",")' <<< "$output")" "a,a.b,a.b.c"
  assert_equal "$(jq -r '."a.b.c".paths | join(",")' <<< "$output")" "lib/a/b/c"
}

# ==========================================================================
# compute_areas: full_suite inheritance
# ==========================================================================

@test "compute_areas: full_suite cascades from parent to children" {
  local config='{"areas":{"engine":{"source":"engine","full_suite":true,"areas":{"parser":{"source":"engine/parser"}}}}}'

  run compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -r '.engine.full_suite' <<< "$output")"
  child="$(jq -r '."engine.parser".full_suite' <<< "$output")"
  assert_equal "$parent" "true"
  assert_equal "$child" "true"
}

@test "compute_areas: child full_suite:false overrides inherited true" {
  local config='{"areas":{"engine":{"source":"engine","full_suite":true,"areas":{"ast":{"source":"engine/ast","full_suite":false}}}}}'

  run compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -r '.engine.full_suite' <<< "$output")"
  child="$(jq -r '."engine.ast".full_suite' <<< "$output")"
  assert_equal "$parent" "true"
  assert_equal "$child" "false"
}

@test "compute_areas: full_suite cascade survives multiple levels" {
  local config='{"areas":{"a":{"source":"lib/a","full_suite":true,"areas":{"b":{"source":"lib/a/b","areas":{"c":{"source":"lib/a/b/c","full_suite":false}}}}}}}'

  run compute_areas "$config"
  assert_success

  local a b c
  a="$(jq -r '.a.full_suite' <<< "$output")"
  b="$(jq -r '."a.b".full_suite' <<< "$output")"
  c="$(jq -r '."a.b.c".full_suite' <<< "$output")"
  assert_equal "$a" "true"
  assert_equal "$b" "true"
  assert_equal "$c" "false"
}

@test "compute_areas: full_suite defaults to false when never declared" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"}}}}}'

  run compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -r '.engine.full_suite' <<< "$output")"
  child="$(jq -r '."engine.parser".full_suite' <<< "$output")"
  assert_equal "$parent" "false"
  assert_equal "$child" "false"
}

# ==========================================================================
# compute_areas: coverage inheritance (per-field merge)
# ==========================================================================

@test "compute_areas: default coverage gate is inherited by all areas" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"}}}}}'

  run compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -cS '.engine.coverage' <<< "$output")"
  child="$(jq -cS '."engine.parser".coverage' <<< "$output")"
  assert_equal "$parent" '{"min":90,"mode":"line"}'
  assert_equal "$child" '{"min":90,"mode":"line"}'
}

@test "compute_areas: child min override keeps inherited mode (per-field merge)" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"engine":{"source":"engine","areas":{"ast":{"source":"engine/ast","coverage":{"min":95}}}}}}'

  run compute_areas "$config"
  assert_success

  local cov
  cov="$(jq -cS '."engine.ast".coverage' <<< "$output")"
  assert_equal "$cov" '{"min":95,"mode":"line"}'
}

@test "compute_areas: area coverage override keeps inherited mode" {
  local config='{"coverage":{"min":90,"mode":"branch"},"areas":{"engine":{"source":"engine","coverage":{"min":99}}}}'

  run compute_areas "$config"
  assert_success

  local cov
  cov="$(jq -cS '.engine.coverage' <<< "$output")"
  assert_equal "$cov" '{"min":99,"mode":"branch"}'
}

@test "compute_areas: child-declared coverage applies without an inherited default" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"ast":{"source":"engine/ast","coverage":{"min":80,"mode":"branch"}}}}}}'

  run compute_areas "$config"
  assert_success

  local parent_has_cov child_cov
  parent_has_cov="$(jq -r '.engine | has("coverage")' <<< "$output")"
  child_cov="$(jq -cS '."engine.ast".coverage' <<< "$output")"
  assert_equal "$parent_has_cov" "false"
  assert_equal "$child_cov" '{"min":80,"mode":"branch"}'
}

# ==========================================================================
# compute_areas: virtual areas (source: null)
# ==========================================================================

@test "compute_areas: virtual area has empty paths" {
  local config='{"areas":{"dispatchers":{"source":null}}}'

  run compute_areas "$config"
  assert_success

  local len
  len="$(jq '.dispatchers.paths | length' <<< "$output")"
  assert_equal "$len" "0"
}

@test "compute_areas: virtual parent passes inheritance to children and keeps empty paths" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"group":{"source":null,"full_suite":true,"areas":{"child":{"source":"lib/child"}}}}}'

  run compute_areas "$config"
  assert_success

  local parent_paths_len child_path
  parent_paths_len="$(jq '.group.paths | length' <<< "$output")"
  child_path="$(jq -r '."group.child".paths | join(",")' <<< "$output")"
  assert_equal "$parent_paths_len" "0"
  assert_equal "$child_path" "lib/child"

  local parent_fs child_fs
  parent_fs="$(jq -r '.group.full_suite' <<< "$output")"
  child_fs="$(jq -r '."group.child".full_suite' <<< "$output")"
  assert_equal "$parent_fs" "true"
  assert_equal "$child_fs" "true"

  local child_cov
  child_cov="$(jq -cS '."group.child".coverage' <<< "$output")"
  assert_equal "$child_cov" '{"min":90,"mode":"line"}'
}

# ==========================================================================
# areas_to_label_items
# ==========================================================================

@test "areas_to_label_items: converts areas to flat label item map" {
  local areas='{"cli":{"paths":["cli"],"tests":{}},"lib":{"paths":["lib"],"tests":{}}}'

  run areas_to_label_items "$areas"
  assert_success

  local cli_desc
  cli_desc="$(jq -r '.cli' <<< "$output")"
  assert_equal "$cli_desc" "Source: cli"
}

@test "areas_to_label_items: keys are dotted area names" {
  local areas='{"engine":{"paths":["engine"],"tests":{}},"engine.parser":{"paths":["engine/parser"],"tests":{}}}'

  run areas_to_label_items "$areas"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "engine,engine.parser"

  local parser_desc
  parser_desc="$(jq -r '."engine.parser"' <<< "$output")"
  assert_equal "$parser_desc" "Source: engine/parser"
}

@test "areas_to_label_items: virtual area (empty paths) is marked as such" {
  local areas='{"dispatchers":{"paths":[],"tests":{}}}'

  run areas_to_label_items "$areas"
  assert_success

  local desc
  desc="$(jq -r '.dispatchers' <<< "$output")"
  assert_equal "$desc" "Virtual area (no source path)"
}

# ==========================================================================
# compute_areas -> areas_to_label_items: end-to-end dotted labels
# ==========================================================================

@test "compute_areas to areas_to_label_items: dotted names with sources and virtual marker" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"}}},"dispatchers":{"source":null}}}'

  local areas
  areas="$(compute_areas "$config")"

  run areas_to_label_items "$areas"
  assert_success

  local engine_desc parser_desc dispatch_desc
  engine_desc="$(jq -r '.engine' <<< "$output")"
  parser_desc="$(jq -r '."engine.parser"' <<< "$output")"
  dispatch_desc="$(jq -r '.dispatchers' <<< "$output")"
  assert_equal "$engine_desc" "Source: engine"
  assert_equal "$parser_desc" "Source: engine/parser"
  assert_equal "$dispatch_desc" "Virtual area (no source path)"
}

# ==========================================================================
# areas_config_path
# ==========================================================================

@test "areas_config_path: an inline .testing object resolves to manifest.json" {
  write_manifest '{"testing":{"areas":{"lib":{"source":"lib"}}}}'

  run areas_config_path
  assert_success
  assert_output "manifest.json"
}

@test "areas_config_path: a .testing string resolves to that path" {
  write_manifest '{"testing":"config/testmap.json"}'

  run areas_config_path
  assert_success
  assert_output "config/testmap.json"
}

@test "areas_config_path: a sibling testmap.json resolves to testmap.json" {
  write_manifest '{"org":"test"}'
  echo '{"areas":{}}' > "$TEST_PROJ/testmap.json"

  run areas_config_path
  assert_success
  assert_output "testmap.json"
}

@test "areas_config_path: no testing config resolves to empty" {
  write_manifest '{"org":"test"}'

  run areas_config_path
  assert_success
  assert_output ""
}
