#!/usr/bin/env bats
# shellcheck disable=SC2016  # asserted arg names are the contract's $1 $@, unexpanded
# lib/compile: a source under lib/ is a type plugin, a plugin of another
# kind, or a module; a type plugin's compiled path is its own with .op.sh as
# .sh, relative to the tree, and reads back to its source; a module's tree
# is its module node with a node per root function and per documented root
# assignment, packed into the bundle; a work tree stages from the bundle
# when files are named and from nothing otherwise; a tree with nothing in
# it packs to no bundle; and the check names each path the bundle and a
# fresh tree disagree on, and how.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh" "$SHELLOPS_DIR/lib/compile/api.sh"
  PROJ="$BATS_TEST_TMPDIR/proj"
  BUNDLED="$BATS_TEST_TMPDIR/bundled"
  WORK="$BATS_TEST_TMPDIR/work"
  mkdir -p "$PROJ/lib"
  cd "$PROJ" || exit 1
}

# Writes stdin to <path> under <tree>.
tree_file() {
  mkdir -p "$(dirname "$1/$2")"
  cat > "$1/$2"
}

@test "compile__source_kind, compile__compiled_path and compile__source_of: a type plugin lowers to .type.sh at its own path, and reads back to its plugin" {
  assert_equal "$(compile__source_kind lib/structs/types/int.type.op.sh)" "$__compile__KIND_TYPE"
  assert_equal "$(compile__source_kind lib/x.runner.op.sh)" "$__compile__KIND_PLUGIN"
  assert_equal "$(compile__source_kind lib/git/api.sh)" "$__compile__KIND_MODULE"

  assert_equal "$(compile__compiled_path lib/structs/types/int.type.op.sh)" "lib/structs/types/int.type.sh"
  assert_equal "$(compile__compiled_path lib/git/api.sh)" "lib/git/api.sh"
  assert_equal "$(compile__source_of lib/structs/types/int.type.sh)" "lib/structs/types/int.type.op.sh"
  assert_equal "$(compile__source_of lib/git/api.tree.json)" "lib/git/api.sh"
}

@test "compile__stage: with files, the bundle's tree with those lowered over it; with none, an empty tree the tracked plugins lower into" {
  printf 'kept\n' | tree_file "$BATS_TEST_TMPDIR/seed" lib/types/kept.type.sh
  mkdir -p "$PROJ/.ops"
  self__bundle__bake "$BATS_TEST_TMPDIR/seed" "$PROJ/.ops/@"

  compile__stage "$WORK" ""
  assert_equal "$(self__bundle__files "$WORK")" ""

  rm -rf "$WORK"
  printf 'hello() { :; }\n' | tree_file "$PROJ" lib/greet.sh
  run compile__stage "$WORK" "lib/greet.sh"
  assert_success
  assert [ -f "$WORK/lib/types/kept.type.sh" ]
  assert [ -f "$WORK/lib/greet.tree.json" ]
}

@test "compile__seed: mints a seed when neither the boot nor the bundle carries one, carries the bundle's, and the boot's over both" {
  mkdir -p "$BUNDLED"
  run compile__seed "$WORK" "$BUNDLED"
  assert_success
  assert_output --partial "minted the seed"
  compile__seed "$WORK" "$BUNDLED" 2>/dev/null
  assert [ -n "$(cat "$WORK/opx.seed")" ]

  printf '42\n' > "$BUNDLED/opx.seed"
  run compile__seed "$WORK" "$BUNDLED"
  assert_success
  refute_output --partial "minted"
  assert_equal "$(cat "$WORK/opx.seed")" 42

  mkdir -p "$PROJ/.ops"
  printf 'SHELLOPS_DOC_SEED=7\n' > "$PROJ/.ops/boot"
  run compile__seed "$WORK" "$BUNDLED"
  assert_success
  refute_output --partial "minted"
  assert_equal "$(cat "$WORK/opx.seed")" 7
}

@test "compile__pack: a tree with nothing in it removes the bundle, saying so, and packs nothing" {
  mkdir -p "$PROJ/.ops" "$WORK"
  printf '# ops bundle 1\n' > "$PROJ/.ops/@"

  run compile__pack "$WORK"
  assert_success
  assert_output --partial "removed .ops/@: no type plugin is left to carry"
  assert [ ! -e "$PROJ/.ops/@" ]
}

@test "compile__check: names a path not compiled, one left behind, and one stale with its source, and passes when the trees agree" {
  mkdir -p "$PROJ/.ops"
  printf '# ops bundle 1\n' > "$PROJ/.ops/@"
  printf 'same\n' | tree_file "$BUNDLED" lib/types/same.type.sh
  printf 'same\n' | tree_file "$WORK" lib/types/same.type.sh
  printf 'old\n' | tree_file "$BUNDLED" lib/types/stale.type.sh
  printf 'new\n' | tree_file "$WORK" lib/types/stale.type.sh
  printf 'gone\n' | tree_file "$BUNDLED" lib/types/gone.type.sh
  printf 'fresh\n' | tree_file "$WORK" lib/types/fresh.type.sh

  run compile__check "$BUNDLED" "$WORK"
  assert_failure
  assert_line --partial "not compiled: lib/types/fresh.type.sh"
  assert_line --partial "left behind, its source gone: lib/types/gone.type.sh"
  assert_line --partial "stale: lib/types/stale.type.sh differs from what lib/types/stale.type.op.sh compiles to"
  refute_output --partial "same.type.sh"

  rm "$BUNDLED/lib/types/gone.type.sh" "$WORK/lib/types/fresh.type.sh"
  printf 'new\n' > "$BUNDLED/lib/types/stale.type.sh"
  run compile__check "$BUNDLED" "$WORK"
  assert_success
}

@test "compile__tree_text: a module's tree carries its doc and reach, a node per root function with its doc, line and visibility, and a documented constant" {
  cp "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.sh" lib/greet.sh
  run compile__tree_text lib/greet.sh
  assert_success
  assert_output "$(cat "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.json")"

  assert_equal "$(compile__tree_text lib/greet.sh | jq -r '.payload[] | select(.role=="reach") | .payload')" module
  assert_equal "$(compile__tree_text lib/greet.sh | jq -r '[.payload[] | select(.role=="function") | .name] | join(" ")')" "greet __greet__lower undocumented"
  assert_equal "$(compile__tree_text lib/greet.sh | jq -r '.payload[] | select(.name=="greet") | .payload[] | select(.role=="contract") | .payload[0].payload')" public
  assert_equal "$(compile__tree_text lib/greet.sh | jq -r '.payload[] | select(.name=="undocumented") | [.payload[].role] | join(" ")')" "line contract"
  assert_equal "$(compile__tree_text lib/greet.sh | jq -r '.payload[] | select(.role=="constant") | .name')" __greet__WORD
}

@test "compile__tree_text: the contract's args come from the doc's args section, one per parameter line, a deeper-indented line continuing the meaning above it" {
  cp "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.sh" lib/greet.sh
  __args="$(compile__tree_text lib/greet.sh | jq -c '.payload[] | select(.name=="greet") | .payload[] | select(.role=="contract") | .payload[] | select(.role=="args") | .payload')"
  assert_equal "$(printf '%s' "$__args" | jq -r '[.[].name] | join(" ")')" '$1 $@'
  assert_equal "$(printf '%s' "$__args" | jq -r '.[0].payload[0].payload')" "The name to greet, which may run on to a second line"

  cp "$SHELLOPS_DIR/lib/time/api.sh" lib/time.sh
  assert_equal "$(compile__tree_text lib/time.sh | jq -r '.payload[] | select(.name=="time__backoff") | .payload[] | select(.role=="contract") | .payload[] | select(.role=="args") | .payload | map(.name) | join(" ")')" '$1 $2'
  assert_equal "$(compile__tree_text lib/time.sh | jq -r '.payload[] | select(.name=="__time__ampm") | .payload[] | select(.role=="contract") | [.payload[].role] | join(" ")')" visibility
}

@test "compile__tree_path and compile__has_tree: a module's tree sits beside its compiled copy, and a type plugin has none" {
  assert_equal "$(compile__tree_path lib/git/api.sh)" "lib/git/api.tree.json"
  assert_equal "$(compile__has_tree lib/git/api.sh)" true
  assert_equal "$(compile__has_tree lib/structs/types/int.type.op.sh)" false
  assert_equal "$(compile__has_tree lib/cli.template.sh)" false
}
