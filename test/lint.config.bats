#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/lint/config.sh"
}

@test "lint_config_load: reads and validates the repo lint.json" {
  run lint_config_load "$SHELLOPS_DIR/lint.json"
  assert_success
  assert_equal "$(@get "$output" '.indent.width')" 2
}

@test "lint_config_load: reads \$PROJ/lint.json when given no path" {
  __proj="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$__proj"
  echo '{"indent":{"width":4}}' > "$__proj/lint.json"

  PROJ="$__proj" run lint_config_load
  assert_success
  assert_equal "$(@get "$output" '.indent.width')" 4
}

@test "lint_config_load: a repo without lint.json gets the defaults" {
  PROJ="$BATS_TEST_TMPDIR" run lint_config_load
  assert_success
  assert_output "{}"
}

@test "lint_config_load: rejects a config that violates the schema" {
  echo '{"indent":{"width":"two"}}' > "$BATS_TEST_TMPDIR/bad.json"

  run lint_config_load "$BATS_TEST_TMPDIR/bad.json"
  assert_failure
}

@test "lint_config_load: rejects an unknown key" {
  echo '{"excludes":["planning"]}' > "$BATS_TEST_TMPDIR/bad.json"

  run lint_config_load "$BATS_TEST_TMPDIR/bad.json"
  assert_failure
}

@test "config readers: width, tabs, test trees, excludes and added_only come from the config" {
  __config='{"indent":{"width":4,"tabs":true},"tests":["spec"],"exclude":["planning","my dir"],"added_only":["raw-jq"]}'

  run lint_config_indent_width "$__config"
  assert_output "4"

  run lint_config_allow_tabs "$__config"
  assert_output "true"

  run lint_config_test_trees "$__config"
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0]')" "spec"

  run lint_config_excludes "$__config"
  assert_equal "$(@len "$output")" 2
  assert_equal "$(@get "$output" '.[1]')" "my dir"

  run lint_config_added_only_checks "$__config"
  assert_equal "$(@get "$output" '.[0]')" "raw-jq"
}

@test "config readers: defaults apply when keys are absent" {
  run lint_config_indent_width '{}'
  assert_output "2"

  run lint_config_allow_tabs '{}'
  assert_output "false"

  run lint_config_test_trees '{}'
  assert_equal "$(@len "$output")" 2
  assert_equal "$(@get "$output" '.[0]')" "test"

  run lint_config_excludes '{}'
  assert_equal "$(@len "$output")" 0

  run lint_config_added_only_checks '{}'
  assert_equal "$(@len "$output")" 0
}
