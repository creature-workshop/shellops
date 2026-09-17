#!/usr/bin/env bats
# shellcheck disable=SC2119,SC2120  # compile, the helper, runs with and without flags
# ops compile: every type plugin git tracks under PROJ is lowered to its
# plain functions under .ops, where @load_types reads it; --check lowers again
# and fails naming a file that is missing or stale; a named file is lowered
# tracked or not; a plugin of another kind, or one that does not lower, is
# refused and nothing is written for it.

setup() {
  load helpers/setup.bash
  PROJ_DIR="$BATS_RUN_TMPDIR/compile-cli/$BATS_TEST_NUMBER"
  mkdir -p "$PROJ_DIR"
  git -C "$PROJ_DIR" init --quiet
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

@test "compile: lowers every tracked type plugin under PROJ to .ops, and the lowered type loads" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null

  run compile
  assert_success
  assert_output --partial "compiled lib/types/seconds.type.op.sh -> .ops/__compiled__/lib/types/seconds.type.sh"
  assert [ -f "$PROJ_DIR/.ops/__compiled__/lib/types/seconds.type.sh" ]

  PROJ="$PROJ_DIR" @load_types "$PROJ_DIR/lib/types"
  assert_equal "$(@seconds 30)" '30'
  run @seconds 1.5
  assert_failure
}

@test "compile --check: passes when every lowered file is current, and fails naming a stale or a missing one" {
  __src="$(seconds_plugin | tracked_file lib/types/seconds.type.op.sh)"
  compile >/dev/null

  run compile --check
  assert_success
  assert_output --partial "every lowered type is current"

  printf '\n# a change\n' >> "$__src"
  run compile --check
  assert_failure
  assert_output --partial "stale: .ops/__compiled__/lib/types/seconds.type.sh"

  rm "$PROJ_DIR/.ops/__compiled__/lib/types/seconds.type.sh"
  run compile --check
  assert_failure
  assert_output --partial "not compiled: .ops/__compiled__/lib/types/seconds.type.sh"
}

@test "compile: a named file is lowered whether tracked or not, and a file of another kind is refused" {
  mkdir -p "$PROJ_DIR/lib/types"
  seconds_plugin > "$PROJ_DIR/lib/types/seconds.type.op.sh"

  run compile lib/types/seconds.type.op.sh
  assert_success
  assert [ -f "$PROJ_DIR/.ops/__compiled__/lib/types/seconds.type.sh" ]

  run compile lib/bats.runner.op.sh
  assert_failure
  assert_output --partial "ops compile lowers the type kind only: lib/bats.runner.op.sh"
}

@test "compile: a plugin that does not lower is refused naming the role, and nothing is written for it" {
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
  assert [ ! -e "$PROJ_DIR/.ops/__compiled__/lib/types/half.type.sh" ]
}

@test "compile: only the library's plugins are compiled with no files named; a tracked fixture under test is left to its suite" {
  seconds_plugin | tracked_file lib/types/seconds.type.op.sh >/dev/null
  seconds_plugin | tracked_file test/fixtures/types/minutes.type.op.sh >/dev/null

  run compile
  assert_success
  assert [ -f "$PROJ_DIR/.ops/__compiled__/lib/types/seconds.type.sh" ]
  assert [ ! -e "$PROJ_DIR/.ops/__compiled__/test/fixtures/types/minutes.type.sh" ]
}

@test "compile --check: the tree's own lowered types are current" {
  cd "$SHELLOPS_DIR" || exit 1
  run env PROJ="$SHELLOPS_DIR" "$SHELLOPS_DIR/cli/compile" --check
  assert_success
}

@test "the tree's lowered types are POSIX: each parses under sh and every function name is a plain identifier" {
  command -v dash >/dev/null 2>&1 || skip "dash is not installed"
  for __f in "$SHELLOPS_DIR"/.ops/__compiled__/lib/structs/types/*.type.sh; do
    run dash -n "$__f"
    assert_success
    run grep -E '^@[A-Za-z_]+\(\)' "$__f"
    assert_failure
  done
}
