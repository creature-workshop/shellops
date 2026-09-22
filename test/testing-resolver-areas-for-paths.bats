#!/usr/bin/env bats

# Mapping changed files to the areas that cover them
# (lib/testing/resolver.sh, testing__areas_for_paths).

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

@test "areas_for_paths: single area matched by directory prefix" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed='["lib/foo.sh"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib"]'
}

@test "areas_for_paths: matches when an area path equals the file exactly" {
  local areas='{"makefile":{"paths":["Makefile"]}}'
  local changed='["Makefile"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["makefile"]'
}

@test "areas_for_paths: most specific nested area wins over a catch-all" {
  local areas='{"all":{"paths":["lib"]},"structs":{"paths":["lib/structs"]}}'
  local changed='["lib/structs/api.sh"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["structs"]'
}

@test "areas_for_paths: a nested area wins by its dotted name over its parent" {
  local areas='{"engine":{"paths":["engine"]},"engine.parser":{"paths":["engine/parser"]}}'
  local changed='["engine/parser/lex.sh"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["engine.parser"]'
}

@test "areas_for_paths: unions and sorts area names across files" {
  local areas='{"lib":{"paths":["lib"]},"cli":{"paths":["cli"]}}'
  local changed='["cli/run.sh","lib/foo.sh"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["cli","lib"]'
}

@test "areas_for_paths: ignores files that match no area" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed='["docs/readme.md","lib/foo.sh"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib"]'
}

@test "areas_for_paths: matches any of an area's multiple paths" {
  local areas='{"dispatch":{"paths":["shell/ops","shell/action"]}}'
  local changed='["shell/action/run.sh"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["dispatch"]'
}

@test "areas_for_paths: a changed test file maps to the area whose tests list it" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'
  local changed='["test/dispatch.bats"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib.testing"]'
}

@test "areas_for_paths: a test listed by several areas maps to all of them" {
  local areas='{"a":{"paths":["lib/a"],"tests":{"unit":["test/shared.bats"]}},"b":{"paths":["lib/b"],"tests":{"unit":["test/shared.bats"]}}}'
  local changed='["test/shared.bats"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["a","b"]'
}

@test "areas_for_paths: a test no area lists contributes nothing" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'
  local changed='["test/orphan.bats"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '[]'
}

@test "areas_for_paths: a test maps to its precise sub-area, not the full_suite parent" {
  local areas='{"lib":{"paths":["lib"],"full_suite":true,"tests":{}},"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'
  local changed='["test/dispatch.bats"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib.testing"]'
}

@test "areas_for_paths: a test a full_suite area lists maps to that area" {
  local areas='{"big":{"paths":["lib/big"],"full_suite":true,"tests":{"unit":["test/big.bats"]}}}'
  local changed='["test/big.bats"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["big"]'
}

@test "areas_for_paths: a test shared by a full_suite and a precise area maps to both" {
  local areas='{"big":{"paths":["lib/big"],"full_suite":true,"tests":{"unit":["test/shared.bats"]}},"small":{"paths":["lib/small"],"tests":{"unit":["test/shared.bats"]}}}'
  local changed='["test/shared.bats"]'

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["big","small"]'
}
