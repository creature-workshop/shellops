#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# Covers the playwright runner: registration, the `playwright test` command
# each run method builds from the project's own binary, the config the suite
# names, and the schema and defaults the suite config composes from.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/playwright/playwright.runner.op.sh"
  testing__load_runner playwright
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# Creates a scoped project root and points $PROJ at it.
setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

# Installs a fake playwright under $TEST_PROJ/$1/node_modules/.bin that echoes
# its argv and working directory, then exits with $2 (default 0).
write_playwright_stub() {
  local dir="${1:-.}" exit_code="${2:-0}"

  mkdir -p "$TEST_PROJ/$dir/node_modules/.bin"
  printf '#!/bin/sh\necho "playwright-stub $*"\npwd\nexit %s\n' "$exit_code" \
    > "$TEST_PROJ/$dir/node_modules/.bin/playwright"
  chmod +x "$TEST_PROJ/$dir/node_modules/.bin/playwright"
}

@test "register: the playwright plugin loads under its id, with no registration of its own" {
  assert_equal "$(testing__adapter_registered playwright)" true
}

@test "register: loading the plugin again does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/playwright/playwright.runner.op.sh"
  testing__load_runner playwright

  run testing__adapter_ids
  assert_success
  assert_struct '["playwright"]'
}

@test "run_selected: runs the project binary over the given files, from \$PROJ" {
  setup_proj
  write_playwright_stub

  run playwright_run_selected "$(playwright_suite_defaults)" desktop/src/pane/pane.ct.jsx
  assert_success
  assert_line "playwright-stub test desktop/src/pane/pane.ct.jsx"
  assert_line "$TEST_PROJ"
}

@test "run_selected: passes the suite's config and project_dir through" {
  setup_proj
  write_playwright_stub apps/web
  @set cfg "$(playwright_suite_defaults)" '.project_dir' "apps/web"
  @set cfg "$cfg" '.config' "config/playwright-ct.config.js"

  run playwright_run_selected "$cfg" src/pane.ct.jsx
  assert_success
  assert_line "playwright-stub test --config config/playwright-ct.config.js src/pane.ct.jsx"
  assert_line "$TEST_PROJ/apps/web"
}

@test "run_selected: passes through the binary's failure" {
  setup_proj
  write_playwright_stub . 1

  run playwright_run_selected "$(playwright_suite_defaults)" src/broken.ct.jsx
  assert_failure
}

@test "run_selected: fails when no test files are given" {
  setup_proj

  run playwright_run_selected "$(playwright_suite_defaults)"
  assert_failure
  assert_output --partial "no test files"
}

@test "run_selected: fails cleanly when no playwright binary exists" {
  setup_proj
  function command() { return 1; }
  export -f command

  run playwright_run_selected "$(playwright_suite_defaults)" src/some.ct.jsx
  assert_failure
  assert_output --partial "no playwright binary"
}

@test "run_all: runs the whole suite through the project binary with the suite's config" {
  setup_proj
  write_playwright_stub
  @set cfg "$(playwright_suite_defaults)" '.config' "pw.config.js"

  run playwright_run_all "$cfg"
  assert_success
  assert_line "playwright-stub test --config pw.config.js"
}

@test "suite_schema: pins the runner const and names the config field" {
  local frag
  frag="$(playwright_suite_schema)"
  @get runner_const "$frag" '.properties.runner.const'
  assert_equal "$runner_const" "playwright"
  @get additional_properties "$frag" '.additionalProperties'
  assert_equal "$additional_properties" "false"
  @get type "$frag" '.properties.config.type'
  assert_equal "$type" "string"
  @get project_dir_type "$frag" '.properties.project_dir.type'
  assert_equal "$project_dir_type" "string"
}

@test "suite_defaults: spec files beside the code, the project's own config" {
  local d
  d="$(playwright_suite_defaults)"
  @get runner "$d" '.runner'
  assert_equal "$runner" "playwright"
  @get glob "$d" '.glob'
  assert_equal "$glob" "*.spec.ts"
  @get config "$d" '.config'
  assert_equal "$config" ""
  assert_equal "$(json_at "$d" .discovery)" '["sibling","filename"]'
}

@test "strategies: playwright opts into the resolver's sibling and filename strategies" {
  assert_equal "$(json_of "$(playwright_strategies)")" '["sibling","filename"]'
}
