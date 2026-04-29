#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/areas.api.sh"

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"

  setup_fixture_dirs
}

teardown() {
  rm -rf "$TEST_PROJ"
}

setup_fixture_dirs() {
  mkdir -p "$TEST_PROJ/src/parser"
  mkdir -p "$TEST_PROJ/src/lexer"
  mkdir -p "$TEST_PROJ/src/codegen"
  mkdir -p "$TEST_PROJ/lib"
  mkdir -p "$TEST_PROJ/cli"
  touch "$TEST_PROJ/src/parser/parser.sh"
  touch "$TEST_PROJ/src/lexer/lexer.sh"
  touch "$TEST_PROJ/src/codegen/codegen.sh"
  touch "$TEST_PROJ/lib/lib.sh"
  touch "$TEST_PROJ/cli/cli.sh"
}

write_manifest() {
  echo "$1" > "$TEST_PROJ/manifest.json"
}

write_gitignore() {
  git -C "$TEST_PROJ" init --quiet
  printf '%s\n' "$@" > "$TEST_PROJ/.gitignore"
}

# ==========================================================================
# load_areas_config
# ==========================================================================

@test "load_areas_config: returns null when areas not defined" {
  write_manifest '{"org":"test"}'

  run load_areas_config
  assert_success
  assert_output "null"
}

@test "load_areas_config: returns areas config when defined" {
  write_manifest '{"areas":{"source":"src","depth":1}}'

  run load_areas_config
  assert_success

  local source
  source="$(jq -r '.source' <<< "$output")"
  assert_equal "$source" "src"
}

# ==========================================================================
# has_areas_config
# ==========================================================================

@test "has_areas_config: false when no areas block" {
  write_manifest '{"org":"test"}'

  run has_areas_config
  assert_failure
}

@test "has_areas_config: true when areas block exists" {
  write_manifest '{"areas":{"source":"src","depth":1}}'

  run has_areas_config
  assert_success
}

# ==========================================================================
# scan_areas: depth 1
# ==========================================================================

@test "scan_areas: scans top-level directories at depth 1" {
  run scan_areas "." 1
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "cli,lib,src"
}

@test "scan_areas: each area has paths and tests" {
  run scan_areas "." 1
  assert_success

  local cli_paths
  cli_paths="$(jq -r '.cli.paths[0]' <<< "$output")"
  assert_equal "$cli_paths" "cli"

  local cli_tests
  cli_tests="$(jq '.cli.tests | length' <<< "$output")"
  assert_equal "$cli_tests" "0"
}

# ==========================================================================
# scan_areas: depth 2 with source prefix
# ==========================================================================

@test "scan_areas: scans nested directories at depth 2 under source" {
  run scan_areas "src" 1
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "codegen,lexer,parser"
}

@test "scan_areas: paths are relative to PROJ" {
  run scan_areas "src" 1
  assert_success

  local parser_path
  parser_path="$(jq -r '.parser.paths[0]' <<< "$output")"
  assert_equal "$parser_path" "src/parser"
}

# ==========================================================================
# scan_areas: ignored directories
# ==========================================================================

@test "scan_areas: ignores hidden and gitignored directories at the scan depth" {
  mkdir -p "$TEST_PROJ/.github/workflows"
  mkdir -p "$TEST_PROJ/node_modules/pkg"
  mkdir -p "$TEST_PROJ/vendor/pkg"
  mkdir -p "$TEST_PROJ/target/debug"
  write_gitignore "node_modules/" "vendor/" "target/"

  run scan_areas "." 1
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "cli,lib,src"
}

@test "scan_areas: prunes hidden and gitignored directories below the scan root" {
  mkdir -p "$TEST_PROJ/src/parser/core"
  mkdir -p "$TEST_PROJ/src/parser/.hidden/secret"
  mkdir -p "$TEST_PROJ/src/parser/node_modules/generated"
  touch "$TEST_PROJ/src/parser/core/core.sh"
  touch "$TEST_PROJ/src/parser/.hidden/secret/secret.sh"
  touch "$TEST_PROJ/src/parser/node_modules/generated/generated.sh"
  write_gitignore "node_modules/"

  run scan_areas "src" 2
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "core"
}

@test "scan_areas: does not follow symlinked directories" {
  ln -s "$TEST_PROJ/src/parser" "$TEST_PROJ/linked-parser"

  run scan_areas "." 1
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "cli,lib,src"
}

@test "scan_areas: skips directories with no non-ignored files" {
  mkdir -p "$TEST_PROJ/src/empty"
  mkdir -p "$TEST_PROJ/src/ignored-only/node_modules/pkg"
  mkdir -p "$TEST_PROJ/src/log-only"
  touch "$TEST_PROJ/src/ignored-only/node_modules/pkg/pkg.js"
  touch "$TEST_PROJ/src/log-only/debug.log"
  write_gitignore "node_modules/" "*.log"

  run scan_areas "src" 1
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "codegen,lexer,parser"
}

@test "scan_areas: disambiguates duplicate basenames with dashed path suffixes" {
  mkdir -p "$TEST_PROJ/packages/server/api"
  mkdir -p "$TEST_PROJ/packages/web/api"
  touch "$TEST_PROJ/packages/server/api/server.sh"
  touch "$TEST_PROJ/packages/web/api/web.sh"

  run scan_areas "packages" 2
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "server-api,web-api"

  local server_path web_path
  server_path="$(jq -r '."server-api".paths[0]' <<< "$output")"
  web_path="$(jq -r '."web-api".paths[0]' <<< "$output")"
  assert_equal "$server_path" "packages/server/api"
  assert_equal "$web_path" "packages/web/api"
}

# ==========================================================================
# scan_areas: empty opt-out cases
# ==========================================================================

@test "scan_areas: returns empty object for missing source directory" {
  run scan_areas "nonexistent" 1
  assert_success
  assert_output "{}"
}

@test "scan_areas: returns empty object when depth is not set" {
  run scan_areas "src" ""
  assert_success
  assert_output "{}"
}

# ==========================================================================
# merge_area_overrides: no overrides
# ==========================================================================

@test "merge_area_overrides: returns scanned unchanged when overrides are null" {
  local scanned='{"cli":{"paths":["cli"],"tests":[]}}'

  run merge_area_overrides "$scanned" "null"
  assert_success

  local keys
  keys="$(jq -r 'keys | join(",")' <<< "$output")"
  assert_equal "$keys" "cli"
}

@test "merge_area_overrides: returns scanned unchanged when overrides are empty" {
  local scanned='{"cli":{"paths":["cli"],"tests":[]}}'

  run merge_area_overrides "$scanned" "{}"
  assert_success

  local keys
  keys="$(jq -r 'keys | join(",")' <<< "$output")"
  assert_equal "$keys" "cli"
}

# ==========================================================================
# merge_area_overrides: replacing scanned areas
# ==========================================================================

@test "merge_area_overrides: override replaces paths and tests of scanned area" {
  local scanned='{"cli":{"paths":["cli"],"tests":[]}}'
  local overrides='{"cli":{"paths":["src/cli","bin/cli"],"tests":["test/cli/**"]}}'

  run merge_area_overrides "$scanned" "$overrides"
  assert_success

  local paths
  paths="$(jq -r '.cli.paths | join(",")' <<< "$output")"
  assert_equal "$paths" "src/cli,bin/cli"

  local tests
  tests="$(jq -r '.cli.tests | join(",")' <<< "$output")"
  assert_equal "$tests" "test/cli/**"
}

# ==========================================================================
# merge_area_overrides: virtual areas
# ==========================================================================

@test "merge_area_overrides: adds virtual area not in scanned set" {
  local scanned='{"cli":{"paths":["cli"],"tests":[]}}'
  local overrides='{"dispatchers":{"paths":["shell/ops","shell/action"],"tests":["test/dispatch/**"]}}'

  run merge_area_overrides "$scanned" "$overrides"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "cli,dispatchers"

  local dispatch_paths
  dispatch_paths="$(jq -r '.dispatchers.paths | join(",")' <<< "$output")"
  assert_equal "$dispatch_paths" "shell/ops,shell/action"
}

# ==========================================================================
# compute_areas: end-to-end
# ==========================================================================

@test "compute_areas: scans and merges overrides from config" {
  local config='{"source":"src","depth":1,"overrides":{"dispatchers":{"paths":["shell/ops"],"tests":[]}}}'

  run compute_areas "$config"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "codegen,dispatchers,lexer,parser"
}

@test "compute_areas: works without overrides" {
  local config='{"source":"src","depth":1}'

  run compute_areas "$config"
  assert_success

  local keys
  keys="$(jq -r 'keys | sort | join(",")' <<< "$output")"
  assert_equal "$keys" "codegen,lexer,parser"
}

@test "compute_areas: returns empty object when source does not exist" {
  local config='{"source":"nonexistent","depth":1,"overrides":{"virtual":{"paths":["virtual"],"tests":[]}}}'

  run compute_areas "$config"
  assert_success
  assert_output "{}"
}

@test "compute_areas: returns empty object when depth is not set" {
  local config='{"source":"src","overrides":{"virtual":{"paths":["virtual"],"tests":[]}}}'

  run compute_areas "$config"
  assert_success
  assert_output "{}"
}

# ==========================================================================
# changeset_areas_from_paths
# ==========================================================================

@test "changeset_areas_from_paths: maps source files to scanned areas" {
  local config='{"source":"src","depth":1}'
  local changed_paths
  changed_paths="$(jq_arr "src/parser/parser.sh" "src/lexer/lexer.sh")"

  run changeset_areas_from_paths "$config" "$changed_paths"
  assert_success

  local areas
  areas="$(jq -r 'join(",")' <<< "$output")"
  assert_equal "$areas" "lexer,parser"
}

@test "changeset_areas_from_paths: deduplicates repeated area matches" {
  local config='{"source":"src","depth":1}'
  local changed_paths
  changed_paths="$(jq_arr "src/parser/parser.sh" "src/parser/extra.sh")"

  run changeset_areas_from_paths "$config" "$changed_paths"
  assert_success

  local areas
  areas="$(jq -r 'join(",")' <<< "$output")"
  assert_equal "$areas" "parser"
}

@test "changeset_areas_from_paths: ignores files outside areas source" {
  local config='{"source":"src","depth":1}'
  local changed_paths
  changed_paths="$(jq_arr "lib/lib.sh" "cli/cli.sh")"

  run changeset_areas_from_paths "$config" "$changed_paths"
  assert_success
  assert_output "[]"
}

@test "changeset_areas_from_paths: matches override globs inside source" {
  local config='{"source":"src","depth":1,"overrides":{"generated":{"paths":["src/generated/**"],"tests":[]}}}'
  local changed_paths
  changed_paths="$(jq_arr "src/generated/client.sh")"

  run changeset_areas_from_paths "$config" "$changed_paths"
  assert_success

  local areas
  areas="$(jq -r 'join(",")' <<< "$output")"
  assert_equal "$areas" "generated"
}

@test "changeset_areas_from_paths: ignores override globs outside source" {
  local config='{"source":"src","depth":1,"overrides":{"cli":{"paths":["cli/**"],"tests":[]}}}'
  local changed_paths
  changed_paths="$(jq_arr "cli/cli.sh")"

  run changeset_areas_from_paths "$config" "$changed_paths"
  assert_success
  assert_output "[]"
}

# ==========================================================================
# changeset_areas
# ==========================================================================

@test "changeset_areas: diffs git refs and maps changed paths" {
  write_manifest '{"areas":{"source":"src","depth":1}}'
  git -C "$TEST_PROJ" init --quiet
  git -C "$TEST_PROJ" checkout -b main --quiet
  git -C "$TEST_PROJ" add .
  git -C "$TEST_PROJ" -c user.name=Test -c user.email=test@example.com commit --quiet -m initial
  git -C "$TEST_PROJ" checkout -b feature --quiet
  echo "# changed" >> "$TEST_PROJ/src/parser/parser.sh"
  echo "# changed" >> "$TEST_PROJ/lib/lib.sh"
  git -C "$TEST_PROJ" add .
  git -C "$TEST_PROJ" -c user.name=Test -c user.email=test@example.com commit --quiet -m changed

  run changeset_areas "main" "HEAD"
  assert_success

  local areas
  areas="$(jq -r 'join(",")' <<< "$output")"
  assert_equal "$areas" "parser"
}

# ==========================================================================
# areas_to_label_items
# ==========================================================================

@test "areas_to_label_items: converts areas to flat label item map" {
  local areas='{"cli":{"paths":["cli"],"tests":[]},"lib":{"paths":["lib"],"tests":[]}}'

  run areas_to_label_items "$areas"
  assert_success

  local cli_desc
  cli_desc="$(jq -r '.cli' <<< "$output")"
  assert_equal "$cli_desc" "Source: cli"
}

@test "areas_to_label_items: multi-path areas show all paths" {
  local areas='{"dispatchers":{"paths":["shell/ops","shell/action"],"tests":[]}}'

  run areas_to_label_items "$areas"
  assert_success

  local desc
  desc="$(jq -r '.dispatchers' <<< "$output")"
  assert_equal "$desc" "Source: shell/ops, shell/action"
}
