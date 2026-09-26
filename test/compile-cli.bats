#!/usr/bin/env bats
# shellcheck disable=SC2119,SC2120  # compile, the helper, runs with and without flags
# ops compile: every type plugin git tracks under PROJ/lib is lowered to its
# plain functions, and every library module's tree, packed into PROJ's
# bundle, .ops/@, which the first shell unpacks to where @load_types reads
# it; --check compiles again and fails naming a path the bundle and the
# fresh compile disagree on; a named file is compiled into the bundle
# tracked or not; a plugin of another kind, or a type that does not lower,
# is refused and nothing is written for it; a run that changes nothing
# writes nothing; --unpacked and SHELLOPS_COMPILE_UNPACKED write the tree
# and leave the bundle, and the hook's cleared variable wins.

setup() {
  load helpers/setup.bash
  PROJ_DIR="$BATS_RUN_TMPDIR/compile-cli/$BATS_TEST_NUMBER"
  mkdir -p "$PROJ_DIR"
  git -C "$PROJ_DIR" init --quiet
  BUNDLE="$PROJ_DIR/.ops/@"
  TREE="$PROJ_DIR/.ops/__unp@cked__"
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

# Prints the paths the fixture project's bundle carries.
bundled_paths() {
  self__bundle__unpack "$BUNDLE" "$BATS_TEST_TMPDIR/bundled"
  self__bundle__files "$BATS_TEST_TMPDIR/bundled"
}

# The seed the project's bundle carries.
bundled_seed() {
  (
    import "$SHELLOPS_DIR/lib/self/bundle.sh"
    self__bundle__unpack "$BUNDLE" "$BATS_TEST_TMPDIR/unpacked" && cat "$BATS_TEST_TMPDIR/unpacked/opx.seed"
  )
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

@test "compile: lowers every tracked type plugin under PROJ into the bundle, writes no tree, and the lowered type loads once the tree is laid down" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null

  run compile
  assert_success
  assert_output --partial "compiled lib/types/seconds.type.op.sh -> lib/types/seconds.type.sh"
  assert_output --partial "packed .ops/@"
  assert [ -f "$BUNDLE" ]
  assert [ ! -e "$TREE" ]
  assert_equal "$(bundled_paths)" "lib/types/seconds.type.sh
opx.seed"

  PROJ="$PROJ_DIR" self__bundle__ensure
  PROJ="$PROJ_DIR" @load_types "$PROJ_DIR/lib/types"
  assert_equal "$(@seconds 30)" '30'
  run @seconds 1.5
  assert_failure
}

@test "compile: a second run over the same plugins writes nothing, and says the bundle is current" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  compile >/dev/null
  cp "$BUNDLE" "$BATS_TEST_TMPDIR/first"
  touch -t 200001010000 "$BUNDLE"

  run compile
  assert_success
  assert_output --partial "the bundle is current"
  refute_output --partial "packed"
  run cmp "$BUNDLE" "$BATS_TEST_TMPDIR/first"
  assert_success
  assert [ ! "$BUNDLE" -nt "$BATS_TEST_TMPDIR/first" ]
  run __self__bundle__expand < "$BUNDLE"
  assert_success
  assert_line --index 0 "mkdir -p 'lib/types'"
}

@test "compile --check: passes when the bundle carries every plugin as it lowers now, and fails naming a stale, a missing and a left-behind path" {
  __src="$(seconds_plugin | tracked_file lib/types/seconds.type.op.sh)"
  compile >/dev/null

  run compile --check
  assert_success
  assert_output --partial "the bundle is current"

  printf '\n# a change\n' >> "$__src"
  run compile --check
  assert_failure
  assert_output --partial "stale: lib/types/seconds.type.sh differs from what lib/types/seconds.type.op.sh compiles to"

  rm "$BUNDLE"
  run compile --check
  assert_failure
  assert_output --partial "not compiled: .ops/@ is missing"
  assert_output --partial "git checkout -- .ops/@"

  compile >/dev/null
  rm "$__src"
  git -C "$PROJ_DIR" rm -q --cached lib/types/seconds.type.op.sh
  run compile --check
  assert_failure
  assert_output --partial "left behind, its source gone: lib/types/seconds.type.sh"

  run compile
  assert_success
  assert_output --partial "packed .ops/@"
  assert [ -e "$BUNDLE" ]
  run compile --check
  assert_success
}

@test "compile: the first compile mints the owner's seed into the bundle, every compile after carries it, and a boot's seed is carried over it" {
  run compile
  assert_success
  assert_output --partial "minted the seed"
  __seed="$(bundled_seed)"
  assert [ -n "$__seed" ]

  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  run compile
  assert_success
  refute_output --partial "minted the seed"
  assert_equal "$(bundled_seed)" "$__seed"

  run compile --check
  assert_success

  printf 'SHELLOPS_DOC_SEED=7\n' > "$PROJ_DIR/.ops/boot"
  run compile
  assert_success
  assert_equal "$(bundled_seed)" 7
}

@test "compile: a named file is lowered into the bundle as it is, tracked or not, beside what the bundle already carries" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  compile >/dev/null
  mkdir -p "$PROJ_DIR/lib/types"
  seconds_plugin | sed 's/seconds/minutes/' > "$PROJ_DIR/lib/types/minutes.type.op.sh"

  run compile lib/types/minutes.type.op.sh
  assert_success
  assert_equal "$(bundled_paths)" "lib/types/minutes.type.sh
lib/types/seconds.type.sh
opx.seed"
}

@test "compile: a plugin of another kind is refused, and a library module writes its tree into the bundle" {
  run compile lib/bats.runner.op.sh
  assert_failure
  assert_output --partial "ops compile lowers the type kind only: lib/bats.runner.op.sh"
  assert_output --partial "compiles with the engine"

  greet_module | tracked_file lib/greet.sh >/dev/null
  run compile lib/greet.sh
  assert_success
  assert_output --partial "compiled lib/greet.sh -> lib/greet.tree.json"
  assert_equal "$(bundled_paths)" "lib/greet.tree.json
opx.seed"
}

@test "compile: a plugin that does not lower is refused naming the role, and the bundle is not written" {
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
  assert [ ! -e "$BUNDLE" ]
}

@test "compile: only the library's plugins are compiled with no files named; a tracked fixture under test is left to its suite" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  seconds_plugin | tracked_file test/fixtures/types/minutes.type.op.sh >/dev/null

  run compile
  assert_success
  assert_equal "$(bundled_paths)" "lib/types/seconds.type.sh
opx.seed"
}

@test "compile --unpacked and SHELLOPS_COMPILE_UNPACKED: write the tree and leave the bundle as it is; the variable cleared, the bundle is written" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null

  run compile --unpacked
  assert_success
  assert_output --partial "wrote .ops/__unp@cked__; the bundle is as it was"
  assert [ -f "$TREE/lib/types/seconds.type.sh" ]
  assert [ ! -e "$BUNDLE" ]

  rm -rf "$TREE"
  SHELLOPS_COMPILE_UNPACKED=1 run compile
  assert_success
  assert [ -f "$TREE/lib/types/seconds.type.sh" ]
  assert [ ! -e "$BUNDLE" ]

  cd "$PROJ_DIR" || exit 1
  SHELLOPS_COMPILE_UNPACKED=1 run env SHELLOPS_COMPILE_UNPACKED= PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/compile"
  assert_success
  assert [ -f "$BUNDLE" ]
}

@test "compile: a module's tree rides the bundle, --check names a stale or missing tree, and a tree whose module is gone leaves the bundle to its seed" {
  greet_module | tracked_file lib/greet.sh >/dev/null

  run compile
  assert_success
  assert_output --partial "compiled lib/greet.sh -> lib/greet.tree.json"
  assert_equal "$(bundled_paths)" "lib/greet.tree.json
opx.seed"
  self__bundle__unpack "$BUNDLE" "$BATS_TEST_TMPDIR/greet-tree"
  assert_equal "$(jq -r '.payload[] | select(.role=="function") | .name' "$BATS_TEST_TMPDIR/greet-tree/lib/greet.tree.json")" hello

  printf '\nbye() {\n  :\n}\n' >> "$PROJ_DIR/lib/greet.sh"
  run compile --check
  assert_failure
  assert_output --partial "stale: lib/greet.tree.json"

  greet_module | tracked_file lib/later.sh >/dev/null
  run compile --check
  assert_failure
  assert_output --partial "not compiled: lib/later.tree.json"

  compile >/dev/null
  rm "$PROJ_DIR/lib/greet.sh" "$PROJ_DIR/lib/later.sh"
  git -C "$PROJ_DIR" rm -q --cached lib/greet.sh lib/later.sh
  run compile --check
  assert_failure
  assert_output --partial "left behind, its source gone: lib/greet.tree.json"

  run compile
  assert_success
  assert_equal "$(bundled_paths)" "opx.seed"
}

@test "compile --check: the tree's own bundle is current" {
  cd "$SHELLOPS_DIR" || exit 1
  run env PROJ="$SHELLOPS_DIR" "$SHELLOPS_DIR/cli/compile" --check
  assert_success
}

@test "the tree's lowered types are POSIX: each parses under sh and every function name is a plain identifier" {
  command -v dash >/dev/null 2>&1 || skip "dash is not installed"
  self__bundle__ensure
  for __f in "$SHELLOPS_DIR"/.ops/__unp@cked__/lib/structs/types/*.type.sh; do
    run dash -n "$__f"
    assert_success
    run grep -E '^@[A-Za-z_]+\(\)' "$__f"
    assert_failure
  done
}
