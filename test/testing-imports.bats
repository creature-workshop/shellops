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
    "$SHELLOPS_DIR/lib/cargo/fixtures.sh" \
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
# beside shellops's, and one that names a language but reads nothing.
stranger_language() { printf 'shell\n'; }
stranger_edges() { @arr __stranger_edges__out; println "$__stranger_edges__out"; }
mute_language() { printf 'mute\n'; }

@test "providers: shellops reads shell files, composing over the shell vocabulary; cargo reads manifests" {
  run testing__imports__provider_for shell
  assert_output shellops

  run testing__imports__provider_for cargo
  assert_output cargo

  run testing__imports__provider_languages
  assert_struct '["cargo","shell"]'

  run shell_loaders
  assert_struct '[".","source"]'

  run shellops_loaders
  assert_struct '[".","source","import"]'

  @get at1 "$(shellops_roots)" SHELLOPS_DIR
  assert_equal "$at1" "$SHELLOPS_DIR"
}

@test "providers: a vocabulary names no language and is never registered; loading twice is harmless" {
  run testing__imports__provider_language shell
  assert_output ""

  run testing__imports__provider_registered shell
  assert_output false

  run testing__imports__provider_registered shellops
  assert_output true

  testing__imports__load_provider shell
  testing__imports__load_provider shellops
  run testing__imports__provider_for shell
  assert_output shellops
}

@test "testing__imports__load_providers: a plugin under a copied-in root loads and registers" {
  cp "$TEST_DIR/fixtures/imports/demo.imports.op.sh" "$BATS_TEST_TMPDIR/"

  testing__imports__load_providers "$BATS_TEST_TMPDIR"
  run testing__imports__provider_for demo
  assert_output demo

  run testing__imports__provider_edges demo ""
  assert_struct '[]'
}

@test "testing__imports__register_provider: a second provider for one language fails, naming both" {
  run testing__imports__register_provider stranger
  assert_failure
  assert_output --partial "'shellops' and 'stranger' both read shell files"

  run testing__imports__provider_for shell
  assert_output shellops
}

@test "testing__imports__register_provider: a provider that names a language but answers no @edges fails" {
  run testing__imports__register_provider mute
  assert_failure
  assert_output --partial "provider 'mute' names mute files but answers no @edges"

  run testing__imports__provider_for mute
  assert_output ""
}

@test "testing__imports__shell__scan_targets: reads continuations and wrappers, never quotes, comments or heredocs" {
  @arr at2 . source import
  run testing__imports__shell__scan_targets "$TEST_DIR/fixtures/imports" "$at2" loads.sh
  assert_success
  assert_line --index 0 "$(printf 'loads.sh\tlib/one.sh')"
  assert_line --index 1 "$(printf 'loads.sh\tlib/two.sh')"
  assert_line --index 2 "$(printf 'loads.sh\t$ROOT/lib/three.sh')"
  assert_line --index 3 "$(printf 'loads.sh\t${ROOT}/lib/four.sh')"
  assert_line --index 4 "$(printf 'loads.sh\tlib/five.sh')"
  assert_line --index 5 "$(printf 'loads.sh\tlib/six.sh')"
  assert_equal "${#lines[@]}" 6
}

@test "testing__imports__shell__scan_targets: nothing for no files" {
  @arr at3 . source
  run testing__imports__shell__scan_targets "$TEST_DIR/fixtures/imports" "$at3" ""
  assert_success
  assert_output ""
}

@test "edges.awk: a target under a declared root resolves inside the project, braces or not" {
  run printing @run_awk "$SHELLOPS_DIR/lib/testing/imports/shell/edges.awk" \
    '["a.sh\t$ROOT/lib/b.sh","a.sh\t${ROOT}/lib/c.sh","a.sh\t$ELSEWHERE/lib/b.sh","a.sh\t./a.sh"]' \
    --with '{"ROOT": "/proj"}' \
    --arg proj /proj \
    --load "$SHELLOPS_DIR/lib/testing/testing.awk" \
    --load "$SHELLOPS_DIR/lib/testing/imports/edges.awk"
  assert_success
  assert_struct '[{"from":"a.sh","to":"lib/b.sh"},{"from":"a.sh","to":"lib/c.sh"}]'
}

@test "testing__imports__import_edges: plain paths resolve, undeclared variables drop, and only tracked files count" {
  setup_proj
  mkdir -p "$TEST_PROJ/lib"
  cp "$TEST_DIR/fixtures/imports/loads.sh" "$TEST_PROJ/lib/loads.sh"
  touch "$TEST_PROJ/lib/one.sh" "$TEST_PROJ/lib/two.sh" "$TEST_PROJ/lib/five.sh" "$TEST_PROJ/lib/six.sh"

  # six.sh is on disk but not in the tracked list; three.sh and four.sh are
  # written under a root no provider declares.
  @arr at4 lib/loads.sh lib/one.sh lib/two.sh lib/five.sh README.md
  run testing__imports__import_edges "$at4"
  assert_success
  assert_struct '[{"from":"lib/loads.sh","to":"lib/five.sh"},{"from":"lib/loads.sh","to":"lib/one.sh"},{"from":"lib/loads.sh","to":"lib/two.sh"}]'
}

@test "testing__imports__import_edges: nothing for a tree with no shell files" {
  setup_proj
  make_file README.md

  @arr at5 README.md
  run testing__imports__import_edges "$at5"
  assert_success
  assert_struct '[]'
}

# The import graph of this repository itself. PROJ is pointed at it inside
# the helper, so the export stays out of the tests' own subshells.
repo_edges() {
  export PROJ="$SHELLOPS_DIR"
  @split __repo_edges__split_6 "$(git__tracked_files "$SHELLOPS_DIR")"
  testing__imports__import_edges "$__repo_edges__split_6"
}

@test "testing__imports__import_edges: reads this repo's own imports through SHELLOPS_DIR" {
  edges="$(repo_edges)"

  assert_equal "$(jq 'index({"from":"lib/testing/scorecard/api.sh","to":"lib/git/api.sh"}) != null' <<<"$edges")" true
}

# A workspace of four crates: b and c depend on a through the root's
# declaration, c also names b as a dev dependency by path, d names a in the
# table form, and every crate carries a registry dependency that joins nothing.
make_workspace_proj() {
  setup_proj
  cargo__fixture_workspace "$TEST_PROJ" a b c d
  cargo__fixture_package "$TEST_PROJ/a" a
  cargo__fixture_package "$TEST_PROJ/b" b
  cargo__fixture_package "$TEST_PROJ/c" c
  cargo__fixture_package "$TEST_PROJ/d" d
  cargo__fixture_dependencies "$TEST_PROJ/a" dependencies 'serde = "1"'
  cargo__fixture_dependencies "$TEST_PROJ/b" dependencies 'a = { workspace = true }' 'serde = { workspace = true }'
  cargo__fixture_dependencies "$TEST_PROJ/c" dependencies 'a = { workspace = true, features = ["x"] }'
  cargo__fixture_dependencies "$TEST_PROJ/c" dev-dependencies 'b = { path = "../b" }'
  cargo__fixture_dependencies "$TEST_PROJ/d" dependencies.a 'path = "../a"'
}

@test "testing__imports__import_edges: a crate's path and workspace dependencies are edges to the manifests they name" {
  make_workspace_proj

  @arr at7 Cargo.toml a/Cargo.toml b/Cargo.toml c/Cargo.toml d/Cargo.toml a/src/lib.rs b/src/lib.rs
  run testing__imports__import_edges "$at7"
  assert_success
  assert_struct '[{"from":"b/Cargo.toml","to":"a/Cargo.toml"},{"from":"c/Cargo.toml","to":"a/Cargo.toml"},{"from":"c/Cargo.toml","to":"b/Cargo.toml"},{"from":"d/Cargo.toml","to":"a/Cargo.toml"}]'
}

@test "testing__imports__import_edges: reads this repo's own workspace" {
  edges="$(repo_edges)"

  assert_equal "$(jq 'index({"from":"engine/cli/Cargo.toml","to":"engine/parser/Cargo.toml"}) != null' <<<"$edges")" true
  assert_equal "$(jq 'index({"from":"engine/parser/fuzz/Cargo.toml","to":"engine/parser/Cargo.toml"}) != null' <<<"$edges")" true
}
