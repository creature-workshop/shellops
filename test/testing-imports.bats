#!/usr/bin/env bats

# The import graph (lib/testing/imports/api.sh): the provider a language's
# files are read by, the scanner that reads them, and the edges the reads
# resolve to.
#
# The scanner's lines are data: a `$ROOT` spelled inside single quotes is
# meant to reach the resolver unexpanded.
# shellcheck disable=SC2016

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import \
    "$SHELLOPS_DIR/lib/git/api.sh" \
    "$SHELLOPS_DIR/lib/testing/imports/api.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# A second provider for shell files, standing in for a plugin someone drops
# beside shellops's.
stranger_language() { printf 'shell\n'; }
stranger_loaders() { @arr require; }

@test "providers: shellops reads shell files, composing over the shell vocabulary" {
  run imports_provider_for shell
  assert_output shellops

  run imports_provider_languages
  assert_output '["shell"]'

  run shell_loaders
  assert_output '[".","source"]'

  run imports_provider_loaders shellops
  assert_output '[".","source","import"]'

  run imports_provider_roots shell
  assert_output '{}'
  assert_equal "$(@get "$(imports_provider_roots shellops)" SHELLOPS_DIR)" "$SHELLOPS_DIR"
}

@test "providers: a vocabulary names no language and is never registered; loading twice is harmless" {
  run imports_provider_language shell
  assert_output ""

  run imports_provider_registered shell
  assert_output false

  run imports_provider_registered shellops
  assert_output true

  imports_load_provider shell
  imports_load_provider shellops
  run imports_provider_for shell
  assert_output shellops
}

@test "imports_load_providers: a plugin under a copied-in root loads and registers" {
  cp "$TEST_DIR/fixtures/imports/demo.imports.op.sh" "$BATS_TEST_TMPDIR/"

  imports_load_providers "$BATS_TEST_TMPDIR"
  run imports_provider_for demo
  assert_output demo

  run imports_provider_loaders demo
  assert_output '["require"]'
}

@test "imports_register_provider: a second provider for one language fails, naming both" {
  run imports_register_provider stranger
  assert_failure
  assert_output --partial "'shellops' and 'stranger' both read shell files"

  run imports_provider_for shell
  assert_output shellops
}

@test "imports_scan_targets: reads continuations and wrappers, never quotes, comments or heredocs" {
  run imports_scan_targets "$TEST_DIR/fixtures/imports" "$(@arr . source import)" loads.sh
  assert_success
  assert_line --index 0 "$(printf 'loads.sh\tlib/one.sh')"
  assert_line --index 1 "$(printf 'loads.sh\tlib/two.sh')"
  assert_line --index 2 "$(printf 'loads.sh\t$ROOT/lib/three.sh')"
  assert_line --index 3 "$(printf 'loads.sh\t${ROOT}/lib/four.sh')"
  assert_line --index 4 "$(printf 'loads.sh\tlib/five.sh')"
  assert_line --index 5 "$(printf 'loads.sh\tlib/six.sh')"
  assert_equal "${#lines[@]}" 6
}

@test "imports_scan_targets: nothing for no files" {
  run imports_scan_targets "$TEST_DIR/fixtures/imports" "$(@arr . source)" ""
  assert_success
  assert_output ""
}

@test "edges.jq: a target under a declared root resolves inside the project, braces or not" {
  run @jq "$SHELLOPS_DIR/lib/testing/imports/edges.jq" \
    '["a.sh\t$ROOT/lib/b.sh","a.sh\t${ROOT}/lib/c.sh","a.sh\t$ELSEWHERE/lib/b.sh","a.sh\t./a.sh"]' \
    --argjson roots '{"ROOT": "/proj"}' \
    --arg proj /proj \
    --argjson files '["a.sh","lib/b.sh","lib/c.sh"]'
  assert_success
  assert_output '[{"from":"a.sh","to":"lib/b.sh"},{"from":"a.sh","to":"lib/c.sh"}]'
}

@test "testing_import_edges: plain paths resolve, undeclared variables drop, and only tracked files count" {
  setup_proj
  mkdir -p "$TEST_PROJ/lib"
  cp "$TEST_DIR/fixtures/imports/loads.sh" "$TEST_PROJ/lib/loads.sh"
  touch "$TEST_PROJ/lib/one.sh" "$TEST_PROJ/lib/two.sh" "$TEST_PROJ/lib/five.sh" "$TEST_PROJ/lib/six.sh"

  # six.sh is on disk but not in the tracked list; three.sh and four.sh are
  # written under a root no provider declares.
  run testing_import_edges "$(@arr lib/loads.sh lib/one.sh lib/two.sh lib/five.sh README.md)"
  assert_success
  assert_output '[{"from":"lib/loads.sh","to":"lib/five.sh"},{"from":"lib/loads.sh","to":"lib/one.sh"},{"from":"lib/loads.sh","to":"lib/two.sh"}]'
}

@test "testing_import_edges: nothing for a tree with no shell files" {
  setup_proj
  make_file README.md

  run testing_import_edges "$(@arr README.md)"
  assert_success
  assert_output '[]'
}

@test "testing_import_edges: reads this repo's own imports through SHELLOPS_DIR" {
  export PROJ="$SHELLOPS_DIR"
  edges="$(testing_import_edges "$(@split "$(git_tracked_files "$SHELLOPS_DIR")")")"

  assert_equal "$(jq 'index({"from":"lib/testing/scorecard/api.sh","to":"lib/git/api.sh"}) != null' <<<"$edges")" true
}
