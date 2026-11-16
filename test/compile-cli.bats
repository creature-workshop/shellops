#!/usr/bin/env bats
# shellcheck disable=SC2119,SC2120  # compile, the helper, runs with and without arguments
# ops compile: every type plugin git tracks under PROJ/lib is lowered to its
# plain functions, and every library module's tree, into PROJ's compiled
# tree, .ops/__compiled__, linked into the cache under the sources' key,
# where @load_types reads it; a second run compiles afresh into the same
# key's entry and the cache keeps one; a named file is compiled into the
# tree tracked or not; a plugin of another kind, or a type that does not
# lower, is refused and no tree is written for it; a fixture under test is
# left to its suite; and a module that is gone leaves no tree behind.

setup() {
  load helpers/setup.bash
  PROJ_DIR="$BATS_RUN_TMPDIR/compile-cli/$BATS_TEST_NUMBER"
  mkdir -p "$PROJ_DIR"
  git -C "$PROJ_DIR" init --quiet
  TREE="$PROJ_DIR/.ops/__compiled__"
  CACHE="$PROJ_DIR/.ops/cache/compiled"
}

# Writes stdin to <name> under PROJ_DIR, tracked, and prints the path.
tracked_file() {
  __tracked_file__path="$PROJ_DIR/${1}"
  mkdir -p "$(dirname "$__tracked_file__path")"
  cat > "$__tracked_file__path"
  git -C "$PROJ_DIR" add "$1"
  printf '%s' "$__tracked_file__path"
}

# Runs cli/compile from the fixture project with PROJ pointed at it.
compile() {
  cd "$PROJ_DIR" && PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/compile" "$@"
}

# Prints the paths the fixture project's tree carries, in LC_ALL=C order.
tree_paths() {
  (cd "$TREE" && find . -type f) | sed 's|^\./||' | LC_ALL=C sort
}

greet_module() {
  cat <<'FIX'
#!/bin/sh

hello() {
  printf 'hello %s\n' "$1"
}
FIX
}

seconds_plugin() {
  cat <<'FIX'
#!/bin/sh

@type.seconds() {
  @is() {
    int_is "$1"
  }

  @from() {
    @is "$1" || return 1
    printf '%s\n' "$1"
  }
}
FIX
}

@test "compile: lowers every tracked type plugin under PROJ into the tree, linked into the cache by the sources' key, and the lowered type loads" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null

  run compile
  assert_success
  assert_output --partial "compiled lib/types/seconds.type.op.sh -> lib/types/seconds.type.sh"
  assert_output --partial "wrote .ops/__compiled__"
  assert [ -L "$TREE" ]
  assert_equal "$(tree_paths)" "lib/types/seconds.type.sh"
  assert_equal "$(find "$CACHE" -mindepth 1 -maxdepth 1 | wc -l)" 1

  PROJ="$PROJ_DIR" @load_types "$PROJ_DIR/lib/types"
  assert_equal "$(@seconds 30)" '30'
  run @seconds 1.5
  assert_failure
}

@test "compile: a second run over the same plugins compiles afresh into the same entry, and the cache still holds one" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  compile >/dev/null
  __entry="$(readlink "$TREE")"
  touch "$TREE/stale"

  run compile
  assert_success
  assert_output --partial "compiled lib/types/seconds.type.op.sh"
  assert_equal "$(readlink "$TREE")" "$__entry"
  assert [ ! -e "$TREE/stale" ]
  assert_equal "$(find "$CACHE" -mindepth 1 -maxdepth 1 | wc -l)" 1
}

@test "compile: a named file is lowered into the tree as it stands, tracked or not, beside what the tree already carries" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  compile >/dev/null
  mkdir -p "$PROJ_DIR/lib/types"
  seconds_plugin | sed 's/seconds/minutes/' > "$PROJ_DIR/lib/types/minutes.type.op.sh"

  run compile lib/types/minutes.type.op.sh
  assert_success
  assert_output --partial "compiled lib/types/minutes.type.op.sh -> lib/types/minutes.type.sh"
  assert_equal "$(tree_paths)" "lib/types/minutes.type.sh
lib/types/seconds.type.sh"
}

@test "compile: a plugin of another kind is refused, and a library module writes its tree" {
  run compile lib/bats.runner.op.sh
  assert_failure
  assert_output --partial "ops compile lowers the type kind only: lib/bats.runner.op.sh"
  assert_output --partial "compiles with the engine"

  greet_module | tracked_file lib/greet.sh >/dev/null
  run compile lib/greet.sh
  assert_success
  assert_output --partial "compiled lib/greet.sh -> lib/greet.tree.json"
  assert_equal "$(tree_paths)" "lib/greet.tree.json"
}

@test "compile: a plugin that does not lower is refused naming the method, and no tree is written" {
  tracked_file lib/types/half.type.op.sh >/dev/null <<'FIX'
#!/bin/sh

@type.half() {
  @is() {
    :
  }
}
FIX

  run compile
  assert_failure
  assert_output --partial "kind type, plugin half: does not define @from"
  assert [ ! -e "$TREE" ]
  assert [ ! -e "$CACHE" ]
}

@test "compile: only the library's plugins are compiled with no files named; a tracked fixture under test is left to its suite" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  seconds_plugin | tracked_file test/fixtures/types/minutes.type.op.sh >/dev/null

  run compile
  assert_success
  assert_equal "$(tree_paths)" "lib/types/seconds.type.sh"
}

@test "compile: a module's tree rides the tree, and a module that is gone leaves PROJ with no tree" {
  greet_module | tracked_file lib/greet.sh >/dev/null

  run compile
  assert_success
  assert_output --partial "compiled lib/greet.sh -> lib/greet.tree.json"
  assert_equal "$(tree_paths)" "lib/greet.tree.json"
  @filter functions "$(json_at "$(cat "$TREE/lib/greet.tree.json")" .payload)" silt__text_is .role function
  assert_equal "$(joined_at "$(plucked "$functions" .name)" . " ")" hello

  rm "$PROJ_DIR/lib/greet.sh"
  git -C "$PROJ_DIR" rm -q --cached lib/greet.sh
  run compile
  assert_success
  assert_output --partial "nothing under lib/ to compile"
  assert [ ! -e "$TREE" ]
}
