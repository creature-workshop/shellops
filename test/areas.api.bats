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

@test "areas__load_areas_config: returns null when testing not defined" {
  write_manifest '{"org":"test"}'

  run areas__load_areas_config
  assert_success
  assert_output "null"
}

@test "areas__load_areas_config: returns testing config when defined" {
  write_manifest '{"testing":{"areas":{"engine":{"source":"engine"}}}}'

  run areas__load_areas_config
  assert_success

  local source
  source="$(jq -r '.areas.engine.source' <<< "$output")"
  assert_equal "$source" "engine"
}

@test "areas__load_areas_config: a .testing string resolves a testmap file by path" {
  write_manifest '{"testing":"testmap.json"}'
  echo '{"areas":{"engine":{"source":"engine"}}}' > "$TEST_PROJ/testmap.json"

  run areas__load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas.engine.source' <<< "$output")" "engine"
}

@test "areas__load_areas_config: the .testing string path is honored verbatim, not hardcoded" {
  write_manifest '{"testing":"custom-map.json"}'
  echo '{"areas":{"lib":{"source":"lib"}}}' > "$TEST_PROJ/custom-map.json"

  run areas__load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas.lib.source' <<< "$output")" "lib"
}

@test "areas__load_areas_config: a sibling testmap.json is used when .testing is absent" {
  write_manifest '{"org":"test"}'
  echo '{"areas":{"engine":{"source":"engine"}}}' > "$TEST_PROJ/testmap.json"

  run areas__load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas.engine.source' <<< "$output")" "engine"
}

@test "areas__load_areas_config: an inline .testing object wins over a sibling testmap.json" {
  write_manifest '{"testing":{"areas":{"inline":{"source":"lib"}}}}'
  echo '{"areas":{"sibling":{"source":"engine"}}}' > "$TEST_PROJ/testmap.json"

  run areas__load_areas_config
  assert_success
  assert_equal "$(jq -r '.areas | keys[0]' <<< "$output")" "inline"
}

@test "areas__load_areas_config: a missing testmap path logs an error and resolves to none" {
  write_manifest '{"testing":"nope.json"}'

  run areas__load_areas_config
  assert_success
  assert_output --partial "testmap file not found"

  assert_equal "$(areas__has_areas_config)" false
}

@test "areas__has_areas_config: false when no testing block" {
  write_manifest '{"org":"test"}'

  assert_equal "$(areas__has_areas_config)" false
}

@test "areas__has_areas_config: true when testing block exists" {
  write_manifest '{"testing":{"areas":{"engine":{"source":"engine"}}}}'

  assert_equal "$(areas__has_areas_config)" true
}

@test "areas__compute_areas: returns empty object when areas absent" {
  run areas__compute_areas '{}'
  assert_success
  assert_struct "{}"
}

@test "areas__compute_areas: returns empty object when areas is empty" {
  run areas__compute_areas '{"areas":{}}'
  assert_success
  assert_struct "{}"
}

@test "areas__compute_areas: single area carries paths, empty tests, default full_suite" {
  local config='{"areas":{"engine":{"source":"engine"}}}'

  run areas__compute_areas "$config"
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

@test "areas__compute_areas: area paths is exactly its own source" {
  local config='{"areas":{"engine":{"source":"engine"},"runtime":{"source":"lib/runtime"}}}'

  run areas__compute_areas "$config"
  assert_success

  local engine_path runtime_path
  engine_path="$(jq -r '.engine.paths | join(",")' <<< "$output")"
  runtime_path="$(jq -r '.runtime.paths | join(",")' <<< "$output")"
  assert_equal "$engine_path" "engine"
  assert_equal "$runtime_path" "lib/runtime"
}

@test "areas__compute_areas: explicit tests map is passed through" {
  local config='{"areas":{"engine":{"source":"engine","tests":{"unit":["test/engine.bats"]}}}}'

  run areas__compute_areas "$config"
  assert_success

  local tests
  tests="$(jq -r '.engine.tests.unit | join(",")' <<< "$output")"
  assert_equal "$tests" "test/engine.bats"
}

@test "areas__compute_areas: omits coverage key when no gate is declared anywhere" {
  local config='{"areas":{"engine":{"source":"engine"}}}'

  run areas__compute_areas "$config"
  assert_success

  local has_coverage
  has_coverage="$(jq -r '.engine | has("coverage")' <<< "$output")"
  assert_equal "$has_coverage" "false"
}

@test "areas__compute_areas: nested tree flattens to dotted names" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"},"ast":{"source":"engine/ast"}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "engine,engine.ast,engine.parser"
}

@test "areas__compute_areas: multi-level tree flattens to a.b.c dotted names" {
  local config='{"areas":{"a":{"source":"lib/a","areas":{"b":{"source":"lib/a/b","areas":{"c":{"source":"lib/a/b/c"}}}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "a,a.b,a.b.c"
}

@test "areas__compute_areas: each nested area paths is its own source" {
  local config='{"areas":{"a":{"source":"lib/a","areas":{"b":{"source":"lib/a/b","areas":{"c":{"source":"lib/a/b/c"}}}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local a_path b_path c_path
  a_path="$(jq -r '.a.paths | join(",")' <<< "$output")"
  b_path="$(jq -r '."a.b".paths | join(",")' <<< "$output")"
  c_path="$(jq -r '."a.b.c".paths | join(",")' <<< "$output")"
  assert_equal "$a_path" "lib/a"
  assert_equal "$b_path" "lib/a/b"
  assert_equal "$c_path" "lib/a/b/c"
}

@test "areas__compute_areas: a string-shorthand child expands to its source path" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"ast":"engine/ast"}}}}'

  run areas__compute_areas "$config"
  assert_success

  local path
  path="$(jq -r '."engine.ast".paths | join(",")' <<< "$output")"
  assert_equal "$path" "engine/ast"
}

@test "areas__compute_areas: shorthand and object forms yield identical output" {
  local shorthand object
  shorthand="$(areas__compute_areas '{"areas":{"engine":{"source":"engine","areas":{"ast":"engine/ast","cache":"engine/cache"}}}}')"
  object="$(areas__compute_areas '{"areas":{"engine":{"source":"engine","areas":{"ast":{"source":"engine/ast"},"cache":{"source":"engine/cache"}}}}}')"

  assert_equal "$(jq -cS . <<< "$shorthand")" "$(jq -cS . <<< "$object")"
}

@test "areas__compute_areas: a shorthand child sits beside a full-object sibling (mixed)" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"ast":"engine/ast","parser":{"source":"engine/parser","tests":{"unit":["test/p.bats"]}}}}}}'

  run areas__compute_areas "$config"
  assert_success

  assert_equal "$(jq -r '."engine.ast".paths | join(",")' <<< "$output")" "engine/ast"
  assert_equal "$(jq -r '."engine.parser".paths | join(",")' <<< "$output")" "engine/parser"
  assert_equal "$(jq -r '."engine.parser".tests.unit | join(",")' <<< "$output")" "test/p.bats"
}

@test "areas__compute_areas: a shorthand child inherits full_suite and coverage" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"engine":{"source":"engine","full_suite":true,"areas":{"ast":"engine/ast"}}}}'

  run areas__compute_areas "$config"
  assert_success

  assert_equal "$(jq -r '."engine.ast".full_suite' <<< "$output")" "true"
  assert_equal "$(jq -cS '."engine.ast".coverage' <<< "$output")" '{"min":90,"mode":"line"}'
}

@test "areas__compute_areas: shorthand nests at every level (a.b.c)" {
  local config='{"areas":{"a":{"source":"lib/a","areas":{"b":{"source":"lib/a/b","areas":{"c":"lib/a/b/c"}}}}}}'

  run areas__compute_areas "$config"
  assert_success

  assert_equal "$(jq -r 'keys | sort | join(",")' <<< "$output")" "a,a.b,a.b.c"
  assert_equal "$(jq -r '."a.b.c".paths | join(",")' <<< "$output")" "lib/a/b/c"
}

@test "areas__compute_areas: full_suite cascades from parent to children" {
  local config='{"areas":{"engine":{"source":"engine","full_suite":true,"areas":{"parser":{"source":"engine/parser"}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -r '.engine.full_suite' <<< "$output")"
  child="$(jq -r '."engine.parser".full_suite' <<< "$output")"
  assert_equal "$parent" "true"
  assert_equal "$child" "true"
}

@test "areas__compute_areas: child full_suite:false overrides inherited true" {
  local config='{"areas":{"engine":{"source":"engine","full_suite":true,"areas":{"ast":{"source":"engine/ast","full_suite":false}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -r '.engine.full_suite' <<< "$output")"
  child="$(jq -r '."engine.ast".full_suite' <<< "$output")"
  assert_equal "$parent" "true"
  assert_equal "$child" "false"
}

@test "areas__compute_areas: full_suite cascade survives multiple levels" {
  local config='{"areas":{"a":{"source":"lib/a","full_suite":true,"areas":{"b":{"source":"lib/a/b","areas":{"c":{"source":"lib/a/b/c","full_suite":false}}}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local a b c
  a="$(jq -r '.a.full_suite' <<< "$output")"
  b="$(jq -r '."a.b".full_suite' <<< "$output")"
  c="$(jq -r '."a.b.c".full_suite' <<< "$output")"
  assert_equal "$a" "true"
  assert_equal "$b" "true"
  assert_equal "$c" "false"
}

@test "areas__compute_areas: full_suite defaults to false when never declared" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -r '.engine.full_suite' <<< "$output")"
  child="$(jq -r '."engine.parser".full_suite' <<< "$output")"
  assert_equal "$parent" "false"
  assert_equal "$child" "false"
}

@test "areas__compute_areas: default coverage gate is inherited by all areas" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local parent child
  parent="$(jq -cS '.engine.coverage' <<< "$output")"
  child="$(jq -cS '."engine.parser".coverage' <<< "$output")"
  assert_equal "$(json_of "$parent")" '{"min":90,"mode":"line"}'
  assert_equal "$(json_of "$child")" '{"min":90,"mode":"line"}'
}

@test "areas__compute_areas: child min override keeps inherited mode (per-field merge)" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"engine":{"source":"engine","areas":{"ast":{"source":"engine/ast","coverage":{"min":95}}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local cov
  cov="$(jq -cS '."engine.ast".coverage' <<< "$output")"
  assert_equal "$(json_of "$cov")" '{"min":95,"mode":"line"}'
}

@test "areas__compute_areas: area coverage override keeps inherited mode" {
  local config='{"coverage":{"min":90,"mode":"branch"},"areas":{"engine":{"source":"engine","coverage":{"min":99}}}}'

  run areas__compute_areas "$config"
  assert_success

  local cov
  cov="$(jq -cS '.engine.coverage' <<< "$output")"
  assert_equal "$(json_of "$cov")" '{"min":99,"mode":"branch"}'
}

@test "areas__compute_areas: child-declared coverage applies without an inherited default" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"ast":{"source":"engine/ast","coverage":{"min":80,"mode":"branch"}}}}}}'

  run areas__compute_areas "$config"
  assert_success

  local parent_has_cov child_cov
  parent_has_cov="$(jq -r '.engine | has("coverage")' <<< "$output")"
  child_cov="$(jq -cS '."engine.ast".coverage' <<< "$output")"
  assert_equal "$parent_has_cov" "false"
  assert_equal "$(json_of "$child_cov")" '{"min":80,"mode":"branch"}'
}

@test "areas__compute_areas: virtual area has empty paths" {
  local config='{"areas":{"dispatchers":{"source":null}}}'

  run areas__compute_areas "$config"
  assert_success

  local len
  len="$(jq '.dispatchers.paths | length' <<< "$output")"
  assert_equal "$len" "0"
}

@test "areas__compute_areas: virtual parent passes inheritance to children and keeps empty paths" {
  local config='{"coverage":{"min":90,"mode":"line"},"areas":{"group":{"source":null,"full_suite":true,"areas":{"child":{"source":"lib/child"}}}}}'

  run areas__compute_areas "$config"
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
  assert_equal "$(json_of "$child_cov")" '{"min":90,"mode":"line"}'
}

@test "areas__to_label_items: converts areas to flat label item map" {
  local areas='{"cli":{"paths":["cli"],"tests":{}},"lib":{"paths":["lib"],"tests":{}}}'

  run areas__to_label_items "$areas"
  assert_success

  local cli_desc
  cli_desc="$(jq -r '.cli' <<< "$output")"
  assert_equal "$cli_desc" "Source: cli"
}

@test "areas__to_label_items: keys are dotted area names" {
  local areas='{"engine":{"paths":["engine"],"tests":{}},"engine.parser":{"paths":["engine/parser"],"tests":{}}}'

  run areas__to_label_items "$areas"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "engine,engine.parser"

  local parser_desc
  parser_desc="$(jq -r '."engine.parser"' <<< "$output")"
  assert_equal "$parser_desc" "Source: engine/parser"
}

@test "areas__to_label_items: virtual area (empty paths) is marked as such" {
  local areas='{"dispatchers":{"paths":[],"tests":{}}}'

  run areas__to_label_items "$areas"
  assert_success

  local desc
  desc="$(jq -r '.dispatchers' <<< "$output")"
  assert_equal "$desc" "Virtual area (no source path)"
}

@test "areas__compute_areas to areas__to_label_items: dotted names with sources and virtual marker" {
  local config='{"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser"}}},"dispatchers":{"source":null}}}'

  local areas
  areas="$(areas__compute_areas "$config")"

  run areas__to_label_items "$areas"
  assert_success

  local engine_desc parser_desc dispatch_desc
  engine_desc="$(jq -r '.engine' <<< "$output")"
  parser_desc="$(jq -r '."engine.parser"' <<< "$output")"
  dispatch_desc="$(jq -r '.dispatchers' <<< "$output")"
  assert_equal "$engine_desc" "Source: engine"
  assert_equal "$parser_desc" "Source: engine/parser"
  assert_equal "$dispatch_desc" "Virtual area (no source path)"
}

@test "areas__config_path: an inline .testing object resolves to manifest.json" {
  write_manifest '{"testing":{"areas":{"lib":{"source":"lib"}}}}'

  run areas__config_path
  assert_success
  assert_output "manifest.json"
}

@test "areas__config_path: a .testing string resolves to that path" {
  write_manifest '{"testing":"config/testmap.json"}'

  run areas__config_path
  assert_success
  assert_output "config/testmap.json"
}

@test "areas__config_path: a sibling testmap.json resolves to testmap.json" {
  write_manifest '{"org":"test"}'
  echo '{"areas":{}}' > "$TEST_PROJ/testmap.json"

  run areas__config_path
  assert_success
  assert_output "testmap.json"
}

@test "areas__config_path: no testing config resolves to empty" {
  write_manifest '{"org":"test"}'

  run areas__config_path
  assert_success
  assert_output ""
}

@test "areas__compute_areas: an area declaring an empty tests block is inert; one declaring none is not" {
  local config='{"areas":{"docs":{"source":"docs","tests":{}},"lib":{"source":"lib"},"cli":{"source":"cli","tests":{"unit":["test/cli.bats"]}}}}'

  run areas__compute_areas "$config"
  assert_success
  assert_equal "$(jq -c 'map_values(.inert)' <<< "$output")" '{"docs":true,"lib":false,"cli":false}'
}

@test "areas__compute_areas: a child inherits inert from the nearest ancestor that declares tests, unless it declares its own" {
  local config='{"areas":{"grp":{"source":null,"tests":{},"areas":{"kid":{"source":"g/k"},"tested":{"source":"g/t","tests":{"unit":["t.bats"]}}}},"code":{"source":"c","areas":{"deep":{"source":"c/d"}}}}}'

  run areas__compute_areas "$config"
  assert_success
  assert_equal "$(jq -c 'map_values(.inert)' <<< "$output")" '{"grp":true,"grp.kid":true,"grp.tested":false,"code":false,"code.deep":false}'
}
