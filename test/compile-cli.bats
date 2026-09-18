#!/usr/bin/env bats
# shellcheck disable=SC2119,SC2120,SC2016  # compile, the helper, runs with and without flags; a shim's $PROJ is literal text
# ops compile: every type plugin git tracks under PROJ/lib is lowered to its
# plain functions under .ops/__compiled__, where @load_types reads it, and every
# other library module gets a shim there, which import resolves through;
# --check compiles again and fails naming a copy that is missing, stale or
# left behind; a named file is compiled tracked or not; a plugin of another
# kind, or one that does not lower, is refused and nothing is written for it;
# --shims is required and says what an unmarked shim is.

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

# Runs cli/compile from the fixture project with PROJ pointed at it, under
# --shims=warn unless the case says otherwise (the last --shims wins).
compile() {
  cd "$PROJ_DIR" && PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/compile" --shims=warn "$@"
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
  assert_output --partial "every compiled copy is current"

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

@test "compile: a library module gets a shim its owner sources it through, a plugin of another kind gets nothing, and import resolves the module through the shim" {
  greet_module | tracked_file lib/greet.sh >/dev/null
  printf '#!/bin/sh\n@runner.x() { :; }\n' | tracked_file lib/x.runner.op.sh >/dev/null

  run compile
  assert_success
  assert [ -f "$PROJ_DIR/.ops/__compiled__/lib/greet.sh" ]
  assert [ ! -e "$PROJ_DIR/.ops/__compiled__/lib/x.runner.op.sh" ]
  run grep -c '^\. "$PROJ/lib/greet.sh"$' "$PROJ_DIR/.ops/__compiled__/lib/greet.sh"
  assert_output "1"

  PROJ="$PROJ_DIR" import "$PROJ_DIR/lib/greet.sh"
  assert_equal "$(hello you)" 'hello you'
}

@test "compile --shims=warn: reports each unmarked shim and writes it; --shims=fail refuses before writing anything, and accepts a marked module" {
  greet_module | tracked_file lib/greet.sh >/dev/null

  run compile
  assert_success
  assert_output --partial "unmarked shims"
  assert_output --partial "lib/greet.sh"

  rm -rf "$PROJ_DIR/.ops"
  run compile --shims=fail
  assert_failure
  assert_output --partial "would be unmarked shims"
  assert_output --partial "lib/greet.sh"
  assert [ ! -e "$PROJ_DIR/.ops/__compiled__/lib/greet.sh" ]

  printf '#!/bin/sh\n# shim: an experiment the engine has no kind for yet\nhello() { :; }\n' | tracked_file lib/greet.sh >/dev/null
  run compile --shims=fail
  assert_success
  run grep -c '^# shim: an experiment' "$PROJ_DIR/.ops/__compiled__/lib/greet.sh"
  assert_output "1"
}

@test "compile: --shims is required, and says so" {
  run env PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/compile"
  assert_failure
  assert_output --partial "--shims=warn|fail is required"
}

@test "compile --check: a module added without recompiling is a drift failure, and a copy whose source is gone is left behind; compile removes it" {
  greet_module | tracked_file lib/greet.sh >/dev/null
  compile >/dev/null

  greet_module | tracked_file lib/later.sh >/dev/null
  run compile --check
  assert_failure
  assert_output --partial "not compiled: .ops/__compiled__/lib/later.sh"

  compile >/dev/null
  rm "$PROJ_DIR/lib/greet.sh"
  git -C "$PROJ_DIR" rm -q --cached lib/greet.sh
  run compile --check
  assert_failure
  assert_output --partial "left behind"
  assert_output --partial ".ops/__compiled__/lib/greet.sh"

  run compile
  assert_success
  assert_output --partial "removed .ops/__compiled__/lib/greet.sh"
  assert [ ! -e "$PROJ_DIR/.ops/__compiled__/lib/greet.sh" ]
}

@test "compile --check: the tree's own compiled copies are current" {
  cd "$SHELLOPS_DIR" || exit 1
  run env PROJ="$SHELLOPS_DIR" "$SHELLOPS_DIR/cli/compile" --check --shims=warn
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
