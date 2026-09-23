#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/vitest/vitest.runner.op.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# Creates a scoped project root and points $PROJ at it. Kept in a helper (not a
# @test body) so shellcheck does not flag the export/reads as lost-in-subshell.
setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

# Installs a fake vitest under $TEST_PROJ/$1/node_modules/.bin that echoes its
# argv and working directory, then exits with $2 (default 0). The run roles
# resolve the project dir's own binary first, so the stub is what they find.
write_vitest_stub() {
  local dir="${1:-.}" exit_code="${2:-0}"

  mkdir -p "$TEST_PROJ/$dir/node_modules/.bin"
  printf '#!/bin/sh\necho "vitest-stub $*"\npwd\nexit %s\n' "$exit_code" \
    > "$TEST_PROJ/$dir/node_modules/.bin/vitest"
  chmod +x "$TEST_PROJ/$dir/node_modules/.bin/vitest"
}

# Installs a fake vitest at $TEST_PROJ/node_modules/.bin whose `list` prints
# the given lines, one file per line, the way `vitest list --filesOnly` does.
write_vitest_list_stub() {
  mkdir -p "$TEST_PROJ/node_modules/.bin"
  {
    printf '#!/bin/sh\n'
    for file in "$@"; do
      printf 'echo "%s"\n' "$file"
    done
  } > "$TEST_PROJ/node_modules/.bin/vitest"
  chmod +x "$TEST_PROJ/node_modules/.bin/vitest"
}

@test "register: the vitest adapter self-registers on import" {
  assert_equal "$(testing__adapter_registered "vitest")" true
}

@test "register: re-importing the adapter does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/vitest/vitest.runner.op.sh"

  run testing__adapter_ids
  assert_success
  assert_output '["vitest"]'
}

@test "run_selected: runs the project binary with the given files, from \$PROJ" {
  setup_proj
  write_vitest_stub

  run vitest_run_selected "{}" "src/lib/gl/uniforms.test.ts"
  assert_success
  assert_output --partial "vitest-stub run src/lib/gl/uniforms.test.ts"
  assert_output --partial "$TEST_PROJ"
}

@test "run_selected: passes through the binary's failure" {
  setup_proj
  write_vitest_stub . 1

  run vitest_run_selected "{}" "src/broken.test.ts"
  assert_failure
}

@test "run_selected: honors the suite's project_dir" {
  setup_proj
  write_vitest_stub apps/web

  run vitest_run_selected "$(@obj '.project_dir' "apps/web")" "src/some.test.ts"
  assert_success
  assert_output --partial "vitest-stub run src/some.test.ts"
  assert_output --partial "$TEST_PROJ/apps/web"
}

@test "run_selected: fails when no test files are given" {
  setup_proj

  run vitest_run_selected "{}"
  assert_failure
  assert_output --partial "no test files"
}

@test "run_selected: fails cleanly when no vitest binary exists" {
  setup_proj
  function command() { return 1; }
  export -f command

  run vitest_run_selected "{}" "src/some.test.ts"
  assert_failure
  assert_output --partial "no vitest binary"
}

@test "run_all: runs the whole suite through the project binary, from \$PROJ" {
  setup_proj
  write_vitest_stub

  run vitest_run_all "{}"
  assert_success
  assert_output --partial "vitest-stub run"
  assert_output --partial "$TEST_PROJ"
}

@test "run_all: fails cleanly when no vitest binary exists" {
  setup_proj
  function command() { return 1; }
  export -f command

  run vitest_run_all "{}"
  assert_failure
  assert_output --partial "no vitest binary"
}

@test "discover_all: keys vitest's own file list by the areas covering it" {
  setup_proj
  write_vitest_list_stub \
    "src/app/sky.config.test.ts" \
    "src/lib/gl/uniforms.test.ts" \
    "tools/scratch.test.ts"

  run vitest_discover_all native \
    '{"app": ["src/app"], "panorama": ["src/lib/gl"]}' "[]" "[]"
  assert_success
  assert_output '{"app":["src/app/sky.config.test.ts"],"panorama":["src/lib/gl/uniforms.test.ts"]}'
}

@test "discover_all: answers only the native strategy" {
  setup_proj
  write_vitest_list_stub "src/app/sky.config.test.ts"

  run vitest_discover_all sibling '{"app": ["src/app"]}' "[]" "[]"
  assert_success
  assert_output "{}"
}

@test "discover_all: fails loudly when vitest is missing" {
  setup_proj
  function command() { return 1; }
  export -f command

  run vitest_discover_all native '{"app": ["src/app"]}' "[]" "[]"
  assert_failure
  assert_output --partial "no vitest binary"
}

@test "discover: resolves one area through the same rule" {
  setup_proj
  write_vitest_list_stub \
    "src/app/sky.config.test.ts" \
    "tools/scratch.test.ts"

  run vitest_discover native '["src/app"]' "[]" "[]"
  assert_success
  assert_output '["src/app/sky.config.test.ts"]'
}

@test "suite_schema: pins the runner const and allows only project_dir" {
  local frag
  frag="$(vitest_suite_schema)"
  assert_equal "$(@get "$frag" '.properties.runner.const')" "vitest"
  assert_equal "$(@get "$frag" '.additionalProperties')" "false"
  assert_equal "$(@get "$frag" '.properties.project_dir.type')" "string"
  # What counts as a test file is vitest's own answer, so the fragment
  # carries no glob/root/exclude surface to drift from it.
  assert_equal "$(@get "$frag" '.properties.glob' 'absent')" "absent"
  assert_equal "$(@get "$frag" '.properties.root' 'absent')" "absent"
  assert_equal "$(@get "$frag" '.properties.exclude' 'absent')" "absent"
}

@test "suite_defaults: a bare vitest suite delegates discovery to vitest" {
  local d
  d="$(vitest_suite_defaults)"
  assert_equal "$(@get "$d" '.runner')" "vitest"
  assert_equal "$(@get "$d" '.project_dir')" "."
  assert_equal "$(printf '%s' "$d" | jq -c '.discovery')" '["native"]'
  assert_equal "$(@get "$d" '.glob' 'absent')" "absent"
}

@test "strategies: vitest opts into its own native strategy" {
  assert_equal "$(printf '%s' "$(vitest_strategies)" | jq -c '.')" '["native"]'
}
